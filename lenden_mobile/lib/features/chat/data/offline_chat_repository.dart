import 'dart:convert';
import 'package:drift/drift.dart' as drift;
import '../../../core/database/app_database.dart';
import '../../../core/sync/connection_monitor.dart';
import '../../../shared/models/chat_message_model.dart';
import './chat_repository.dart';

/// Chat repository with offline support
/// Wraps the original ChatRepository and adds local caching
class OfflineChatRepository {
  final ChatRepository _onlineRepo;
  final AppDatabase _localDb;
  final ConnectionMonitor _connectionMonitor;

  OfflineChatRepository({
    required ChatRepository onlineRepo,
    required AppDatabase localDb,
    required ConnectionMonitor connectionMonitor,
  })  : _onlineRepo = onlineRepo,
        _localDb = localDb,
        _connectionMonitor = connectionMonitor;

  /// Get messages for a chat (offline-first)
  /// 1. Load from local DB immediately
  /// 2. If online, fetch from server and update local
  Future<List<ChatMessageModel>> getMessages(String chatId) async {
    try {
      // Always load from local first for instant display
      final localMessages = await _localDb.getMessagesForChat(chatId);
      final messages = localMessages.map(_localMessageToModel).toList();
      
      print('📦 Loaded ${messages.length} messages from local DB');

      // If online, sync with server in background
      if (_connectionMonitor.isOnline) {
        _syncMessagesInBackground(chatId);
      }

      return messages;
    } catch (e) {
      print('❌ Error getting messages: $e');
      
      // Fallback to online repo if local fails
      if (_connectionMonitor.isOnline) {
        return await _onlineRepo.getMessages(chatId);
      }
      
      return [];
    }
  }

  /// Sync messages in background
  Future<void> _syncMessagesInBackground(String chatId) async {
    try {
      final serverMessages = await _onlineRepo.getMessages(chatId);
      
      // Save to local DB
      for (final msg in serverMessages) {
        await _localDb.upsertMessage(_modelToLocalMessage(msg));
      }
      
      print('✅ Synced ${serverMessages.length} messages from server');
    } catch (e) {
      print('⚠️ Background sync failed: $e');
    }
  }

  /// Send text message (offline-capable)
  Future<void> sendTextMessage(String chatId, String senderId, String content) async {
    try {
      // Create message locally first
      final messageId = DateTime.now().millisecondsSinceEpoch.toString();
      final now = DateTime.now();
      
      final localMessage = LocalMessagesCompanion.insert(
        id: messageId,
        chatId: chatId,
        senderId: senderId,
        messageType: 'text',
        content: drift.Value(content),
        createdAt: now,
        messageStatus: const drift.Value('sent'),
        // Always start as unsynced; we'll mark synced only after server confirms.
        isSynced: const drift.Value(false),
      );

      // Save to local DB immediately
      await _localDb.into(_localDb.localMessages).insert(localMessage);
      print('✅ Message saved locally');

      // If online, send to server immediately
      if (_connectionMonitor.isOnline) {
        try {
          await _onlineRepo.sendTextMessage(chatId, senderId, content);
          await _localDb.markMessageAsSynced(messageId);
          print('✅ Message sent to server');
        } catch (e) {
          print('⚠️ Failed to send to server, will retry: $e');
          // Add to sync queue for retry
          await _localDb.addToSyncQueue(
            operation: 'insert',
            tableName: 'chat_messages',
            recordId: messageId,
            data: jsonEncode({
              'id': messageId,
              'chat_id': chatId,
              'sender_id': senderId,
              'message_type': 'text',
              'content': content,
              'created_at': now.toIso8601String(),
              'message_status': 'sent',
            }),
          );
        }
      } else {
        // Offline: Add to sync queue
        print('📴 Offline: Message queued for sending');
        await _localDb.addToSyncQueue(
          operation: 'insert',
          tableName: 'chat_messages',
          recordId: messageId,
          data: jsonEncode({
            'id': messageId,
            'chat_id': chatId,
            'sender_id': senderId,
            'message_type': 'text',
            'content': content,
            'created_at': now.toIso8601String(),
            'message_status': 'sent',
          }),
        );
      }
    } catch (e) {
      print('❌ Error sending message: $e');
      rethrow;
    }
  }

  /// Convert local message to model
  ChatMessageModel _localMessageToModel(LocalMessage local) {
    return ChatMessageModel(
      id: local.id,
      chatId: local.chatId,
      senderId: local.senderId,
      type: MessageType.values.firstWhere(
        (t) => t.value == local.messageType,
        orElse: () => MessageType.text,
      ),
      content: local.content,
      referenceId: local.referenceId,
      referenceType: local.referenceType,
      metadata: local.metadata != null ? jsonDecode(local.metadata!) : null,
      isRead: local.isRead,
      createdAt: local.createdAt,
      deliveredAt: local.deliveredAt,
      readAt: local.readAt,
      messageStatus: local.messageStatus,
    );
  }

  /// Convert model to local message
  LocalMessage _modelToLocalMessage(ChatMessageModel model) {
    return LocalMessage(
      id: model.id,
      chatId: model.chatId,
      senderId: model.senderId,
      messageType: model.type.value,
      content: model.content,
      referenceId: model.referenceId,
      referenceType: model.referenceType,
      metadata: model.metadata != null ? jsonEncode(model.metadata) : null,
      isRead: model.isRead,
      createdAt: model.createdAt,
      deliveredAt: model.deliveredAt,
      readAt: model.readAt,
      messageStatus: model.messageStatus ?? 'sent',
      isSynced: true,
    );
  }

  /// Get pending messages that haven't been synced (returns ChatMessageModel)
  Future<List<ChatMessageModel>> getPendingMessages() async {
    try {
      final localMessages = await _localDb.getUnsyncedMessages();
      return localMessages.map((local) => _localMessageToModel(local)).toList();
    } catch (e) {
      print('❌ Error getting pending messages: $e');
      return [];
    }
  }
  
  /// Mark message as synced
  Future<void> markAsSynced(String messageId) async {
    try {
      await _localDb.markMessageAsSynced(messageId);
      print('✅ Marked message as synced: $messageId');
    } catch (e) {
      print('❌ Error marking message as synced: $e');
    }
  }
  
  /// Save single message to local DB
  Future<void> saveMessageToLocal(ChatMessageModel message, {bool synced = true}) async {
    try {
      final localMsg = _modelToLocalMessage(message);
      // Override synced status
      final updatedMsg = LocalMessage(
        id: localMsg.id,
        chatId: localMsg.chatId,
        senderId: localMsg.senderId,
        messageType: localMsg.messageType,
        content: localMsg.content,
        referenceId: localMsg.referenceId,
        referenceType: localMsg.referenceType,
        metadata: localMsg.metadata,
        isRead: localMsg.isRead,
        createdAt: localMsg.createdAt,
        deliveredAt: localMsg.deliveredAt,
        readAt: localMsg.readAt,
        messageStatus: localMsg.messageStatus,
        isSynced: synced,
      );
      await _localDb.upsertMessage(updatedMsg);
      print('✅ Saved message to local DB: ${message.id}');
    } catch (e) {
      print('❌ Error saving message to local: $e');
    }
  }

  /// Save fetched messages to local DB (for caching)
  Future<void> saveMessagesToLocal(List<ChatMessageModel> messages) async {
    try {
      for (final message in messages) {
        await saveMessageToLocal(message, synced: true);
      }
      print('✅ Saved ${messages.length} messages to local DB');
    } catch (e) {
      print('❌ Error saving messages to local: $e');
    }
  }
  
  /// Delete message from local DB by ID
  Future<void> deleteMessageById(String messageId) async {
    try {
      await _localDb.deleteMessageById(messageId);
      print('✅ Deleted message from local DB: $messageId');
    } catch (e) {
      print('❌ Error deleting message from local DB: $e');
    }
  }
  
  /// Delete all messages in a chat from local DB
  Future<void> deleteMessagesByChat(String chatId) async {
    try {
      await _localDb.deleteMessagesByChat(chatId);
      print('✅ Deleted all messages for chat from local DB: $chatId');
    } catch (e) {
      print('❌ Error deleting messages from local DB: $e');
    }
  }
}
