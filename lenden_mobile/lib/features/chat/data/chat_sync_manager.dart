import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/database/app_database.dart';
import '../../../shared/models/message_model.dart';
import '../../../shared/models/chat_model.dart';

/// Chat sync manager - implements hybrid storage strategy
/// Manages sync between local Drift database and Supabase
class ChatSyncManager {
  final SupabaseClient _supabase;
  final AppDatabase _localDb;

  ChatSyncManager(this._supabase, this._localDb);

  // ============================================================================
  // MESSAGE OPERATIONS
  // ============================================================================

  /// Fetch messages with smart loading (local first, then server)
  Future<List<MessageModel>> getMessages(String chatId, {int limit = 50}) async {
    // 1. First check local database (instant)
    final localMessages = await _localDb.getMessagesForChat(chatId);

    if (localMessages.isNotEmpty) {
      // Return local messages immediately
      return localMessages.map(_localMessageToModel).toList();
    }

    // 2. Fetch from Supabase (new device or first time)
    return await _fetchMessagesFromServer(chatId, limit);
  }

  /// Fetch messages from server and cache locally
  Future<List<MessageModel>> _fetchMessagesFromServer(String chatId, int limit) async {
    final response = await _supabase
        .from('messages')
        .select()
        .eq('chat_id', chatId)
        .gte('created_at', DateTime.now().subtract(const Duration(days: 90)).toIso8601String())
        .order('created_at', ascending: false)
        .limit(limit);

    final messages = (response as List)
        .map((json) => MessageModel.fromJson(json as Map<String, dynamic>))
        .toList();

    // 3. Save to local database for future
    for (final message in messages) {
      final localMsg = _modelToLocalMessage(message, isSynced: true);
      await _localDb.into(_localDb.localMessages).insertOnConflictUpdate(localMsg);
    }

    return messages;
  }

  /// Send message with offline support
  Future<MessageModel> sendMessage({
    required String chatId,
    required String senderId,
    required String content,
    MessageType messageType = MessageType.text,
    Map<String, dynamic>? metadata,
  }) async {
    final message = MessageModel(
      id: _generateId(),
      chatId: chatId,
      senderId: senderId,
      content: content,
      messageType: messageType,
      metadata: metadata,
      createdAt: DateTime.now(),
    );

    // 1. Save to local DB immediately (works offline)
    final localMsg = _modelToLocalMessage(message, isSynced: false);
    await _localDb.into(_localDb.localMessages).insertOnConflictUpdate(localMsg);

    // 2. Try to send to server
    try {
      await _supabase.from('messages').insert(message.toJson());

      // Mark as synced
      await _localDb.markMessageAsSynced(message.id);

      // Realtime will broadcast automatically to other users
    } catch (e) {
      // If offline, message stays marked as unsynced
      // ignore: avoid_print
      print('Failed to sync message: $e');
      // Will be synced later when online
    }

    return message;
  }

  /// Background sync when back online
  Future<void> syncPendingMessages() async {
    final pending = await _localDb.getUnsyncedMessages();

    for (final localMessage in pending) {
      try {
        final message = _localMessageToModel(localMessage);
        await _supabase.from('messages').insert(message.toJson());
        await _localDb.markMessageAsSynced(message.id);
      } catch (e) {
        // ignore: avoid_print
        print('Failed to sync message ${localMessage.id}: $e');
        // Continue with next message
      }
    }
  }

  /// Listen to realtime updates for a chat
  RealtimeChannel subscribeToChat(String chatId, Function(MessageModel) onMessage) {
    return _supabase
        .channel('chat:$chatId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'chat_id',
            value: chatId,
          ),
          callback: (payload) async {
            final message = MessageModel.fromJson(payload.newRecord);

            // Save to local DB
            final localMsg = _modelToLocalMessage(message, isSynced: true);
            await _localDb.into(_localDb.localMessages).insertOnConflictUpdate(localMsg);

            // Notify listener
            onMessage(message);
          },
        )
        .subscribe();
  }

  /// Mark messages as read
  Future<void> markAsRead(String chatId) async {
    // TODO: Implement bulk mark as read
    // await _localDb.markMessagesAsRead(chatId);
    // await _localDb.resetUnreadCount(chatId);

    // Update read status on server
    try {
      await _supabase
          .from('messages')
          .update({'read_at': DateTime.now().toIso8601String()})
          .eq('chat_id', chatId)
          .isFilter('read_at', null);
    } catch (e) {
      // ignore: avoid_print
      print('Failed to update read status on server: $e');
    }
  }

  // ============================================================================
  // CHAT OPERATIONS
  // ============================================================================

  /// Get all chats
  Future<List<ChatModel>> getChats(String currentUserId) async {
    // 1. Check local database first
    // Get all chats for the current user
    // Note: We need userId to filter chats
    // For now, return empty list - this method needs userId parameter
    final localChats = <LocalChat>[];

    if (localChats.isNotEmpty) {
      return localChats.map(_localChatToModel).toList();
    }

    // 2. Fetch from server
    return await _fetchChatsFromServer(currentUserId);
  }

  /// Fetch chats from server
  Future<List<ChatModel>> _fetchChatsFromServer(String currentUserId) async {
    final response = await _supabase
        .from('chats')
        .select('*, users!chats_user1_id_fkey(business_name, owner_name, profile_photo_url, phone), users!chats_user2_id_fkey(business_name, owner_name, profile_photo_url, phone)')
        .or('user1_id.eq.$currentUserId,user2_id.eq.$currentUserId')
        .order('last_message_at', ascending: false);

    final chats = <ChatModel>[];

    for (final json in response as List) {
      final chatData = json as Map<String, dynamic>;
      
      // Determine which user is the contact
      final isUser1 = chatData['user1_id'] == currentUserId;
      final contactData = isUser1 ? chatData['users!chats_user2_id_fkey'] : chatData['users!chats_user1_id_fkey'];

      final chat = ChatModel(
        id: chatData['id'] as String,
        user1Id: chatData['user1_id'] as String,
        user2Id: chatData['user2_id'] as String,
        lastMessage: chatData['last_message'] as String?,
        lastMessageAt: chatData['last_message_at'] != null
            ? DateTime.parse(chatData['last_message_at'] as String)
            : null,
        createdAt: DateTime.parse(chatData['created_at'] as String),
        contactName: contactData?['business_name'] as String? ?? contactData?['owner_name'] as String?,
        contactPhotoUrl: contactData?['profile_photo_url'] as String?,
        contactPhone: contactData?['phone'] as String?,
      );

      chats.add(chat);

      // Cache chat locally
      final localChat = _modelToLocalChat(chat);
      await _localDb.into(_localDb.localChats).insertOnConflictUpdate(localChat);
    }

    return chats;
  }

  /// Create or get chat
  Future<ChatModel> createOrGetChat(String currentUserId, String contactId) async {
    // Check if chat exists locally
    // Note: LocalChats uses userId/contactId, not user1Id/user2Id
    final existingChats = await _localDb.getChatsForUser(currentUserId);
    final existing = existingChats.where((c) =>
        (c.userId == currentUserId && c.contactId == contactId) ||
        (c.userId == contactId && c.contactId == currentUserId)).firstOrNull;

    if (existing != null) {
      return _localChatToModel(existing);
    }

    // Check server
    final response = await _supabase
        .from('chats')
        .select()
        .or('user1_id.eq.$currentUserId,user1_id.eq.$contactId')
        .or('user2_id.eq.$contactId,user2_id.eq.$currentUserId')
        .maybeSingle();

    if (response != null) {
      final chat = ChatModel.fromJson(response);
      final localChat = _modelToLocalChat(chat);
      await _localDb.into(_localDb.localChats).insertOnConflictUpdate(localChat);
      return chat;
    }

    // Create new chat
    final newChatData = {
      'user1_id': currentUserId,
      'user2_id': contactId,
    };

    final newChatResponse = await _supabase
        .from('chats')
        .insert(newChatData)
        .select()
        .single();

    final newChat = ChatModel.fromJson(newChatResponse);
    final localChat = _modelToLocalChat(newChat);
    await _localDb.into(_localDb.localChats).insertOnConflictUpdate(localChat);

    return newChat;
  }

  // ============================================================================
  // HELPER METHODS
  // ============================================================================

  /// Convert MessageModel to LocalMessage (data class, not companion)
  LocalMessage _modelToLocalMessage(MessageModel message, {required bool isSynced}) {
    return LocalMessage(
      id: message.id,
      chatId: message.chatId,
      senderId: message.senderId,
      content: message.content,
      messageType: message.messageType.value,
      metadata: message.metadata != null ? jsonEncode(message.metadata) : null,
      createdAt: message.createdAt,
      readAt: message.readAt,
      isSynced: isSynced,
      referenceId: null,
      referenceType: null,
      isRead: false,
      deliveredAt: null,
      messageStatus: 'sent',
    );
  }

  /// Convert LocalMessage to MessageModel
  MessageModel _localMessageToModel(LocalMessage local) {
    return MessageModel(
      id: local.id,
      chatId: local.chatId,
      senderId: local.senderId,
      content: local.content ?? '',
      messageType: MessageType.fromString(local.messageType),
      metadata: local.metadata != null ? jsonDecode(local.metadata!) as Map<String, dynamic> : null,
      readAt: local.readAt,
      createdAt: local.createdAt,
    );
  }

  /// Convert ChatModel to LocalChat (data class, not companion)
  LocalChat _modelToLocalChat(ChatModel chat) {
    return LocalChat(
      id: chat.id,
      userId: chat.user1Id,
      contactId: chat.user2Id,
      lastMessage: chat.lastMessage,
      lastMessageAt: chat.lastMessageAt,
      unreadCount: chat.unreadCount,
      createdAt: DateTime.now(),
      lastActivityType: null,
      isSynced: true,
    );
  }

  /// Convert LocalChat to ChatModel
  ChatModel _localChatToModel(LocalChat local) {
    return ChatModel(
      id: local.id,
      user1Id: local.userId,
      user2Id: local.contactId,
      lastMessage: local.lastMessage,
      lastMessageAt: local.lastMessageAt,
      createdAt: local.createdAt,
      contactName: null,
      contactPhotoUrl: null,
      unreadCount: local.unreadCount,
    );
  }

  /// Generate unique ID
  String _generateId() {
    return '${DateTime.now().millisecondsSinceEpoch}-${1000 + (DateTime.now().microsecondsSinceEpoch % 9000)}';
  }

  // ============================================================================
  // MAINTENANCE
  // ============================================================================

  /// Clean up old messages from local database
  Future<void> cleanupOldMessages() async {
    await _localDb.deleteOldMessages();
    // ignore: avoid_print
    print('Deleted old messages from local database');
  }

  /// Force sync all chats and recent messages
  Future<void> fullSync(String currentUserId) async {
    // Sync chats
    await _fetchChatsFromServer(currentUserId);

    // Sync unsynced messages
    await syncPendingMessages();
  }
}
