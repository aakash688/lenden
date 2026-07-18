import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';
import '../../../core/config/supabase_config.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../../../shared/models/chat_message_model.dart';
import '../../../shared/models/chat_model.dart';
import '../../../shared/models/user_model.dart';

/// Repository for chat operations
class ChatRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  ChatRepository(this._supabase);

  Future<Map<String, dynamic>?> _invokeSendFcmNotification(Map<String, dynamic> body) async {
    try {
      // Supabase Edge Functions with `verify_jwt=true` require a valid user access token.
      // `supabase.functions.invoke()` has been returning 401 Invalid JWT in this app,
      // so we call the function endpoint directly with explicit headers.
      var accessToken = _supabase.auth.currentSession?.accessToken;
      if (accessToken == null || accessToken.isEmpty) {
        try {
          await _supabase.auth.refreshSession();
          accessToken = _supabase.auth.currentSession?.accessToken;
        } catch (_) {
          // ignore
        }
      }

      if (accessToken == null || accessToken.isEmpty) {
        print('⚠️ Skipping push notification: no access token available');
        return null;
      }

      final effectiveBody = <String, dynamic>{
        // Pass JWT explicitly because the edge function gateway has been rejecting
        // Authorization headers as "Invalid JWT" in this project.
        'jwt': accessToken,
        ...body,
      };

      final uri = Uri.parse('${SupabaseConfig.supabaseUrl}/functions/v1/send-fcm-notification');
      final res = await http.post(
        uri,
        headers: <String, String>{
          // Still include Authorization for compatibility; function will also read `jwt` from body.
          'Authorization': 'Bearer $accessToken',
          'apikey': SupabaseConfig.supabaseAnonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode(effectiveBody),
      );

      if (res.statusCode < 200 || res.statusCode >= 300) {
        print('❌ Edge Function HTTP error (${res.statusCode}): ${res.body}');
        return null;
      }

      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } catch (e) {
      print('❌ Edge Function HTTP invoke failed: $e');
      return null;
    }
  }

  /// Update an existing transaction chat message (no new message).
  ///
  /// We use this to reflect business status changes (e.g. quote approved/rejected)
  /// by updating the existing message metadata instead of posting a new message.
  Future<void> updateTransactionMessageMetadata({
    required String referenceId,
    required String referenceType,
    required Map<String, dynamic> patch,
  }) async {
    try {
      final row = await _supabase
          .from('chat_messages')
          .select('id, chat_id, metadata')
          .eq('reference_id', referenceId)
          .eq('reference_type', referenceType)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (row == null) {
        print('⚠️ No transaction message found to update for $referenceType:$referenceId');
        return;
      }

      final messageId = row['id'] as String?;
      final chatId = row['chat_id'] as String?;
      final existing = row['metadata'];

      if (messageId == null) {
        print('⚠️ Transaction message row missing id for $referenceType:$referenceId');
        return;
      }

      final Map<String, dynamic> existingMap =
          existing is Map<String, dynamic> ? Map<String, dynamic>.from(existing) : <String, dynamic>{};
      final merged = <String, dynamic>{...existingMap, ...patch};

      await _supabase.from('chat_messages').update({'metadata': merged}).eq('id', messageId);

      // Optional: update chat preview text to reflect the status change without a new message.
      if (chatId != null) {
        try {
          final summary = patch['status'] is String
              ? '${referenceType.toUpperCase()} ${patch['status']}'
              : '$referenceType updated';
          await updateChatLastActivity(chatId, summary, MessageType.statusUpdate.value);
        } catch (e) {
          print('⚠️ Warning: Failed to update chat activity after metadata update: $e');
        }
      }

      print('✅ Updated transaction message metadata for $referenceType:$referenceId');
    } catch (e) {
      print('❌ Error updating transaction message metadata: $e');
    }
  }

  /// Get messages for a chat with pagination
  Future<List<ChatMessageModel>> getMessages(
    String chatId, {
    int limit = 50,
    DateTime? before,
  }) async {
    try {
      if (chatId.isEmpty) {
        print('⚠️ Warning: Empty chat ID');
        return [];
      }

      print('📨 Fetching messages for chat: $chatId');

      final PostgrestTransformBuilder query;
      
      if (before != null) {
        query = _supabase
            .from('chat_messages')
            .select()
            .eq('chat_id', chatId)
            .lt('created_at', before.toIso8601String())
            .order('created_at', ascending: false)
            .limit(limit);
      } else {
        query = _supabase
            .from('chat_messages')
            .select()
            .eq('chat_id', chatId)
            .order('created_at', ascending: false)
            .limit(limit);
      }

      final response = await query;

      if (response == null) {
        print('⚠️ Warning: No messages found for chat: $chatId');
        return [];
      }

      final messages = (response as List)
          .map((json) {
            try {
              return ChatMessageModel.fromJson(json);
            } catch (e) {
              print('⚠️ Warning: Failed to parse message: $e');
              return null;
            }
          })
          .whereType<ChatMessageModel>()
          .toList();

      print('✅ Fetched ${messages.length} messages');
      return messages;
    } catch (e) {
      print('❌ Error fetching messages: $e');
      // Return empty list instead of throwing to prevent crashes
      return [];
    }
  }

  /// Send a text message
  Future<ChatMessageModel> sendTextMessage(
    String chatId,
    String senderId,
    String content,
    {
      String? messageIdOverride,
      Map<String, dynamic>? metadata,
    }
  ) async {
    try {
      if (chatId.isEmpty || senderId.isEmpty || content.isEmpty) {
        throw Exception('Invalid parameters: chatId, senderId, and content are required');
      }

      print('💬 Sending text message to chat: $chatId');

      final messageId = messageIdOverride ?? _uuid.v4();
      final now = DateTime.now().toUtc().toIso8601String();

      // Get recipient ID (the other user in the chat)
      final chat = await _supabase
          .from('chats')
          .select('user_id, contact_id')
          .eq('id', chatId)
          .single();
      
      final userId = chat['user_id'] as String?;
      final contactId = chat['contact_id'] as String?;
      final recipientId = (userId == senderId) ? contactId : userId;
      
      print('📝 Chat participants: user_id=$userId, contact_id=$contactId');
      print('📝 Sender: $senderId, Recipient: $recipientId');

      final messageData = {
        'id': messageId,
        'chat_id': chatId,
        'sender_id': senderId,
        'message_type': MessageType.text.value,
        'content': content,
        'is_read': false,
        'message_status': 'sent',
        'created_at': now,
        if (metadata != null) 'metadata': metadata,
      };

      await _supabase.from('chat_messages').insert(messageData);

      // Update chat last activity.
      //
      // NOTE: We intentionally do NOT maintain a shared `chats.unread_count` here.
      // Unread counts are derived per-user from `chat_messages.is_read` to avoid
      // incorrect badges showing for the sender (since `chats.unread_count` is shared).
      try {
        await updateChatLastActivity(
          chatId,
          content,
          MessageType.text.value,
        );
      } catch (e) {
        print('⚠️ Warning: Failed to update chat activity: $e');
        // Don't fail the message send if activity update fails
      }

      // Send push notification to recipient
      if (recipientId != null) {
        try {
          await _sendTextMessageNotification(
            recipientId,
            chatId,
            messageId,
            content,
            senderId,
          );
        } catch (e) {
          print('⚠️ Warning: Failed to send notification: $e');
          // Don't fail the message send if notification fails
        }
      }

      print('✅ Message sent');
      return ChatMessageModel.fromJson(messageData);
    } catch (e) {
      print('❌ Error sending message: $e');
      throw Exception('Failed to send message: $e');
    }
  }

  /// System reminder line (collections, PO follow-ups). Shown as [MessageType.system] in UI.
  Future<ChatMessageModel> sendSystemReminder({
    required String chatId,
    required String senderId,
    required String body,
    required String kind,
    Map<String, dynamic>? extraMetadata,
  }) async {
    final messageId = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    final metadata = <String, dynamic>{
      'kind': kind,
      'system': true,
      if (extraMetadata != null) ...extraMetadata,
    };
    final messageData = {
      'id': messageId,
      'chat_id': chatId,
      'sender_id': senderId,
      'message_type': MessageType.system.value,
      'content': body,
      'is_read': false,
      'message_status': 'sent',
      'created_at': now,
      'metadata': metadata,
    };
    await _supabase.from('chat_messages').insert(messageData);
    try {
      await updateChatLastActivity(chatId, body, MessageType.system.value);
    } catch (e) {
      print('⚠️ Warning: Failed to update chat activity: $e');
    }
    return ChatMessageModel.fromJson(messageData);
  }

  /// Existing chat between two users, if any.
  Future<String?> findChatIdForUsers(String userId, String otherUserId) async {
    final a = await _supabase
        .from('chats')
        .select('id')
        .eq('user_id', userId)
        .eq('contact_id', otherUserId)
        .maybeSingle();
    if (a != null) return a['id'] as String;
    final b = await _supabase
        .from('chats')
        .select('id')
        .eq('user_id', otherUserId)
        .eq('contact_id', userId)
        .maybeSingle();
    return b?['id'] as String?;
  }

  /// Send an image message (photo only)
  Future<ChatMessageModel> sendImageMessage(
    String chatId,
    String senderId, {
    required Map<String, dynamic> mediaMetadata,
    String? caption,
  }) async {
    try {
      if (chatId.isEmpty || senderId.isEmpty) {
        throw Exception('Invalid parameters: chatId and senderId are required');
      }

      print('🖼️ Sending image message to chat: $chatId');

      final messageId = _uuid.v4();
      // Use UTC to keep dates consistent with text messages and server ordering
      final now = DateTime.now().toUtc().toIso8601String();

      // Get recipient ID (the other user in the chat)
      final chat = await _supabase
          .from('chats')
          .select('user_id, contact_id')
          .eq('id', chatId)
          .single();

      final userId = chat['user_id'] as String?;
      final contactId = chat['contact_id'] as String?;
      final recipientId = (userId == senderId) ? contactId : userId;

      final metadata = <String, dynamic>{
        ...mediaMetadata,
        if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
      };

      final messageData = {
        'id': messageId,
        'chat_id': chatId,
        'sender_id': senderId,
        'message_type': MessageType.image.value,
        // keep content minimal; UI will use metadata
        'content': caption?.trim().isEmpty == false ? caption!.trim() : null,
        'metadata': metadata,
        'is_read': false,
        'message_status': 'sent',
        'created_at': now,
      };

      await _supabase.from('chat_messages').insert(messageData);

      // Update chat preview
      try {
        await updateChatLastActivity(
          chatId,
          '📷 Photo',
          MessageType.image.value,
        );
      } catch (e) {
        print('⚠️ Warning: Failed to update chat activity: $e');
      }

      // Send push notification to recipient
      if (recipientId != null) {
        try {
          await _sendTextMessageNotification(
            recipientId,
            chatId,
            messageId,
            '📷 Photo',
            senderId,
          );
        } catch (e) {
          print('⚠️ Warning: Failed to send notification: $e');
        }
      }

      print('✅ Image message sent');
      return ChatMessageModel.fromJson(messageData);
    } catch (e) {
      print('❌ Error sending image message: $e');
      throw Exception('Failed to send image message: $e');
    }
  }

  /// Create a transaction message (RFQ, Quote, PO, etc.)
  Future<ChatMessageModel> createTransactionMessage({
    required String chatId,
    required String senderId,
    required MessageType type,
    String? referenceId,
    String? referenceType,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      print('📋 Creating ${type.value} message in chat: $chatId');

      final messageId = _uuid.v4();
      // Use UTC to keep dates consistent across devices/timezones
      final now = DateTime.now().toUtc().toIso8601String();

      final messageData = {
        'id': messageId,
        'chat_id': chatId,
        'sender_id': senderId,
        'message_type': type.value,
        'reference_id': referenceId,
        'reference_type': referenceType,
        'metadata': metadata,
        'is_read': false,
        'created_at': now,
      };

      await _supabase.from('chat_messages').insert(messageData);

      // Update chat last activity.
      //
      // NOTE: Unread counts are derived per-user from `chat_messages.is_read`.
      try {
        await updateChatLastActivity(
          chatId,
          _getActivitySummary(type, metadata),
          type.value,
        );
      } catch (e) {
        print('⚠️ Warning: Failed to update chat activity: $e');
        // Don't fail the message creation if activity update fails
      }

      // Send push notification for transaction events (RFQ/Quote/PO/DC/Invoice/Payment).
      try {
        final chat = await _supabase
            .from('chats')
            .select('user_id, contact_id')
            .eq('id', chatId)
            .single();

        final userId = chat['user_id'] as String?;
        final contactId = chat['contact_id'] as String?;
        final recipientId = (userId == senderId) ? contactId : userId;

        if (recipientId != null) {
          await _sendTransactionNotification(
            recipientId: recipientId,
            chatId: chatId,
            messageId: messageId,
            senderId: senderId,
            type: type.value,
            body: _getActivitySummary(type, metadata),
            referenceId: referenceId,
            referenceType: referenceType ?? type.value,
          );
        }
      } catch (e) {
        print('⚠️ Warning: Failed to send transaction notification: $e');
      }

      print('✅ Transaction message created');
      return ChatMessageModel.fromJson(messageData);
    } catch (e) {
      print('❌ Error creating transaction message: $e');
      throw Exception('Failed to create transaction message: $e');
    }
  }

  /// Mark a message as read
  Future<void> markAsRead(String messageId) async {
    try {
      await _supabase
          .from('chat_messages')
          .update({'is_read': true})
          .eq('id', messageId);
    } catch (e) {
      print('❌ Error marking message as read: $e');
    }
  }

  /// Mark all messages in a chat as read
  /// This only affects messages sent TO the current user (from other users)
  /// It does NOT affect messages sent BY the current user
  Future<void> markChatAsRead(String chatId, String userId) async {
    try {
      final now = DateTime.now().toIso8601String();
      
      // Get chat to find the other user (recipient)
      final chat = await _supabase
          .from('chats')
          .select('user_id, contact_id')
          .eq('id', chatId)
          .single();
      
      final chatUserId = chat['user_id'] as String?;
      final contactId = chat['contact_id'] as String?;
      
      // Determine which user is viewing (current user)
      // We need to mark messages FROM the other user as read
      final otherUserId = (chatUserId == userId) ? contactId : chatUserId;
      
      if (otherUserId == null) {
        print('⚠️ Could not determine other user in chat');
        return;
      }
      
      // Update all unread messages FROM the other user (TO current user)
      await _supabase
          .from('chat_messages')
          .update({
            'is_read': true,
            'read_at': now,
            'message_status': 'read',
          })
          .eq('chat_id', chatId)
          .eq('sender_id', otherUserId) // Messages FROM other user
          .or('is_read.is.null,is_read.eq.false');

      // IMPORTANT:
      // We do NOT update `chats.unread_count` here because it is shared between
      // both users. Unread badges are derived per-user from `chat_messages.is_read`.

      print('✅ Marked messages as read in chat: $chatId for user: $userId');
    } catch (e) {
      print('❌ Error marking chat as read: $e');
    }
  }

  /// Update chat last activity
  Future<void> updateChatLastActivity(
    String chatId,
    String lastMessage,
    String activityType,
  ) async {
    try {
      await _supabase.from('chats').update({
        'last_message': lastMessage,
        'last_message_at': DateTime.now().toIso8601String(),
        'last_activity_type': activityType,
      }).eq('id', chatId);
    } catch (e) {
      print('❌ Error updating chat activity: $e');
    }
  }

  /// Create or get existing chat between two users
  Future<Map<String, dynamic>> createChat(String userId1, String userId2) async {
    try {
      print('💬 Creating chat between $userId1 and $userId2');

      // Check if chat already exists
      final existingChat = await _supabase
          .from('chats')
          .select()
          .eq('user_id', userId1)
          .eq('contact_id', userId2)
          .maybeSingle();

      if (existingChat != null) {
        print('✅ Chat already exists');
        return existingChat;
      }

      // Check reverse direction
      final reverseChat = await _supabase
          .from('chats')
          .select()
          .eq('user_id', userId2)
          .eq('contact_id', userId1)
          .maybeSingle();

      if (reverseChat != null) {
        print('✅ Chat found in reverse');
        return reverseChat;
      }

      // Create new chat
      final uuid = const Uuid();
      final newChatId = uuid.v4();
      
      await _supabase.from('chats').insert({
        'id': newChatId,
        'user_id': userId1,
        'contact_id': userId2,
        'created_at': DateTime.now().toIso8601String(),
        'last_message_at': DateTime.now().toIso8601String(),
      });

      final newChat = await _supabase
          .from('chats')
          .select()
          .eq('id', newChatId)
          .single();

      print('✅ New chat created');
      return newChat;
    } catch (e) {
      print('❌ Error creating chat: $e');
      throw Exception('Failed to create chat: $e');
    }
  }

  /// Get activity summary for different message types
  String _getActivitySummary(MessageType type, Map<String, dynamic>? metadata) {
    switch (type) {
      case MessageType.rfq:
        return 'RFQ #${metadata?['number'] ?? 'New'}';
      case MessageType.quote:
        return 'Quote for ₹${metadata?['total'] ?? '0'}';
      case MessageType.po:
        return 'PO #${metadata?['number'] ?? 'New'}';
      case MessageType.dc:
        return 'Delivery Challan #${metadata?['number'] ?? 'New'}';
      case MessageType.invoice:
        return 'Invoice for ₹${metadata?['total'] ?? '0'}';
      case MessageType.payment:
        return 'Payment received: ₹${metadata?['amount'] ?? '0'}';
      case MessageType.statusUpdate:
        return metadata?['message'] ?? 'Status updated';
      case MessageType.system:
        return metadata?['message'] ?? 'System message';
      default:
        return 'New message';
    }
  }

  /// Get all chats for a user (checks both user_id and contact_id)
  Future<List<ChatModel>> getUserChats(String userId) async {
    try {
      print('📋 Fetching chats for user: $userId');

      // Fetch chats where user is either user_id OR contact_id
      // This ensures both parties can see the chat
      final response = await _supabase
          .from('chats')
          .select('*')
          .or('user_id.eq.$userId,contact_id.eq.$userId')
          .order('last_message_at', ascending: false);

      // ----------------------------------------------------------------------
      // ✅ Root-cause fix (Unread badge correctness)
      //
      // `chats.unread_count` is a single shared column for the whole chat row.
      // That makes it impossible to represent per-user unread badges correctly
      // (sender can see unread counts; opening chat can clear both).
      //
      // So we derive unread counts PER CURRENT USER from `chat_messages.is_read`
      // where sender_id != current user and is_read = false/null.
      // ----------------------------------------------------------------------
      final chatIds = (response as List)
          .map((e) => e['id'] as String?)
          .whereType<String>()
          .toList();

      final unreadCountByChatId = <String, int>{};
      if (chatIds.isNotEmpty) {
        try {
          final unreadRows = await _supabase
              .from('chat_messages')
              .select('chat_id')
              .inFilter('chat_id', chatIds)
              .neq('sender_id', userId)
              .or('is_read.is.null,is_read.eq.false');

          for (final row in unreadRows as List) {
            final cid = row['chat_id'] as String?;
            if (cid == null) continue;
            unreadCountByChatId[cid] = (unreadCountByChatId[cid] ?? 0) + 1;
          }
        } catch (e) {
          // If this fails, we fall back to the DB field below (older schema behavior).
          print('⚠️ Warning: Failed to compute per-user unread counts: $e');
        }
      }

      final chats = <ChatModel>[];
      
      for (final json in response as List) {
        // WhatsApp-like behavior: don't show chats that have never had a message.
        // (These can exist because we create the chat row before the first message.)
        final lastMessageAtRaw = json['last_message_at'];
        final lastMessageRaw = json['last_message'];
        final hasAnyConversation =
            lastMessageAtRaw != null || (lastMessageRaw is String && lastMessageRaw.trim().isNotEmpty);
        if (!hasAnyConversation) {
          continue;
        }

        final chatUserId = json['user_id'] as String?;
        final contactId = json['contact_id'] as String?;
        
        // Determine which is the contact (the other user)
        final otherUserId = (chatUserId == userId) ? contactId : chatUserId;
        
        // Fetch contact info separately if needed
        String? contactName;
        String? contactPhotoUrl;
        bool? isOnline;
        DateTime? lastSeen;
        
        if (otherUserId != null) {
          try {
            final contactResponse = await _supabase
                .from('users')
                .select('business_name, owner_name, phone, profile_photo_url, is_online, last_seen')
                .eq('id', otherUserId)
                .maybeSingle();
            
            if (contactResponse != null) {
              // Use displayName logic: business_name > owner_name > phone
              contactName = contactResponse['business_name'] as String? ??
                  contactResponse['owner_name'] as String? ??
                  contactResponse['phone'] as String? ??
                  'Unknown';
              contactPhotoUrl = contactResponse['profile_photo_url'] as String?;
              isOnline = contactResponse['is_online'] as bool? ?? false;
              lastSeen = contactResponse['last_seen'] != null
                  ? DateTime.parse(contactResponse['last_seen'] as String)
                  : null;
            }
          } catch (e) {
            print('⚠️ Warning: Failed to fetch contact info: $e');
          }
        }
        
        chats.add(ChatModel(
          id: json['id'] as String,
          user1Id: chatUserId ?? '',
          user2Id: contactId ?? '',
          lastMessage: json['last_message'] as String?,
          lastMessageAt: json['last_message_at'] != null
              ? DateTime.parse(json['last_message_at'] as String)
              : null,
          createdAt: DateTime.parse(json['created_at'] as String),
          contactName: contactName,
          contactPhotoUrl: contactPhotoUrl,
          // Prefer per-user derived unread count. Fall back to DB field if needed.
          unreadCount: unreadCountByChatId[json['id'] as String?] ??
              (json['unread_count'] as int? ?? 0),
          isOnline: isOnline,
          lastSeen: lastSeen,
        ));
      }

      print('✅ Fetched ${chats.length} chats');
      return chats;
    } catch (e) {
      print('❌ Error fetching chats: $e');
      throw Exception('Failed to fetch chats: $e');
    }
  }

  /// Get chat details including contact ID
  Future<Map<String, dynamic>> getChatDetails(String chatId, String currentUserId) async {
    try {
      final response = await _supabase
          .from('chats')
          .select('*')
          .eq('id', chatId)
          .single();

      final contactId = response['contact_id'] as String?;
      final userId = response['user_id'] as String?;
      
      // Determine which is the contact (the other user)
      // User can be either user_id or contact_id, so check both
      final otherUserId = (userId == currentUserId) 
          ? contactId 
          : (contactId == currentUserId ? userId : contactId);
      
      // Fetch contact info
      String? contactName;
      String? contactPhotoUrl;
      bool isVendor = false;
      bool? isOnline;
      DateTime? lastSeen;
      
      if (otherUserId != null) {
        try {
          final contactResponse = await _supabase
              .from('users')
              .select('business_name, owner_name, phone, profile_photo_url, role, is_online, last_seen')
              .eq('id', otherUserId)
              .maybeSingle();
          
          if (contactResponse != null) {
            // Use displayName logic: business_name > owner_name > phone
            contactName = contactResponse['business_name'] as String? ??
                contactResponse['owner_name'] as String? ??
                contactResponse['phone'] as String? ??
                'Unknown';
            contactPhotoUrl = contactResponse['profile_photo_url'] as String?;
            isVendor = contactResponse['role'] == 'vendor';
            isOnline = contactResponse['is_online'] as bool? ?? false;
            lastSeen = contactResponse['last_seen'] != null
                ? DateTime.parse(contactResponse['last_seen'] as String)
                : null;
          }
        } catch (e) {
          print('⚠️ Warning: Failed to fetch contact info: $e');
        }
      }
      
      return {
        'contactId': otherUserId,
        'contactName': contactName ?? 'Unknown',
        'contactPhotoUrl': contactPhotoUrl,
        'isVendor': isVendor,
        'isOnline': isOnline ?? false,
        'lastSeen': lastSeen,
      };
    } catch (e) {
      print('❌ Error fetching chat details: $e');
      throw Exception('Failed to fetch chat details: $e');
    }
  }

  /// Clear all messages from a chat (keeps the chat)
  Future<void> clearChat(String chatId) async {
    try {
      print('🗑️ Clearing messages from chat: $chatId');
      
      await _supabase
          .from('chat_messages')
          .delete()
          .eq('chat_id', chatId);

      // Update chat last activity
      await _supabase
          .from('chats')
          .update({
            'last_message': null,
            'last_message_at': null,
            'unread_count': 0,
          })
          .eq('id', chatId);

      print('✅ Chat cleared successfully');
    } catch (e) {
      print('❌ Error clearing chat: $e');
      throw Exception('Failed to clear chat: $e');
    }
  }

  /// Delete a chat completely (removes chat and all messages)
  Future<void> deleteChat(String chatId) async {
    try {
      print('🗑️ Deleting chat: $chatId');
      
      // Delete chat (messages will be deleted automatically due to CASCADE)
      await _supabase
          .from('chats')
          .delete()
          .eq('id', chatId);

      print('✅ Chat deleted successfully');
    } catch (e) {
      print('❌ Error deleting chat: $e');
      throw Exception('Failed to delete chat: $e');
    }
  }

  /// Mark message as delivered (when recipient receives it via real-time)
  /// This should be called by the RECIPIENT when they receive a message
  Future<void> markMessageAsDelivered(String messageId, {String? currentUserId}) async {
    try {
      // Check current status and sender first
      final currentMessage = await _supabase
          .from('chat_messages')
          .select('message_status, sender_id')
          .eq('id', messageId)
          .maybeSingle();
      
      if (currentMessage == null) {
        print('⚠️ Message not found: $messageId');
        return;
      }
      
      final currentStatus = currentMessage['message_status'] as String? ?? 'sent';
      final senderId = currentMessage['sender_id'] as String?;
      final uid = currentUserId ?? _supabase.auth.currentUser?.id;
      
      // Only mark as delivered if:
      // 1. Status is still 'sent'
      // 2. This message is NOT from the current user (we're the recipient)
      if (currentStatus == 'sent' && senderId != null && uid != null && senderId != uid) {
        await _supabase
            .from('chat_messages')
            .update({
              'message_status': 'delivered',
              'delivered_at': DateTime.now().toIso8601String(),
            })
            .eq('id', messageId);
        print('✅ Message marked as delivered: $messageId');
      }
    } catch (e) {
      print('⚠️ Warning: Failed to mark message as delivered: $e');
    }
  }

  /// Mark message as read (when recipient opens the chat)
  /// This should be called by the RECIPIENT when they view a message
  Future<void> markMessageAsRead(String messageId, {String? currentUserId}) async {
    try {
      // Check current status and sender first
      final currentMessage = await _supabase
          .from('chat_messages')
          .select('message_status, sender_id')
          .eq('id', messageId)
          .maybeSingle();
      
      if (currentMessage == null) {
        print('⚠️ Message not found: $messageId');
        return;
      }
      
      final currentStatus = currentMessage['message_status'] as String? ?? 'sent';
      final senderId = currentMessage['sender_id'] as String?;
      final uid = currentUserId ?? _supabase.auth.currentUser?.id;
      
      // Only mark as read if:
      // 1. Status is not already 'read'
      // 2. This message is NOT from the current user (we're the recipient)
      if (currentStatus != 'read' && senderId != null && uid != null && senderId != uid) {
        await _supabase
            .from('chat_messages')
            .update({
              'message_status': 'read',
              'read_at': DateTime.now().toIso8601String(),
              'is_read': true,
            })
            .eq('id', messageId);
        print('✅ Message marked as read: $messageId');
      }
    } catch (e) {
      print('⚠️ Warning: Failed to mark message as read: $e');
    }
  }

  /// Send push notification for text message
  Future<void> _sendTextMessageNotification(
    String recipientId,
    String chatId,
    String messageId,
    String content,
    String senderId,
  ) async {
    try {
      print('📤 Attempting to send push notification...');
      print('   Recipient ID: $recipientId');
      
      // Get sender info for notification
      final senderResponse = await _supabase
          .from('users')
          .select('business_name, owner_name, phone')
          .eq('id', senderId)
          .maybeSingle();

      final senderName = senderResponse?['business_name'] as String? ??
          senderResponse?['owner_name'] as String? ??
          senderResponse?['phone'] as String? ??
          'Someone';

      print('   Sender name: $senderName');

      // Get recipient's FCM token
      final recipientResponse = await _supabase
          .from('users')
          .select('fcm_token')
          .eq('id', recipientId)
          .maybeSingle();

      final fcmToken = recipientResponse?['fcm_token'] as String?;

      if (fcmToken == null || fcmToken.isEmpty) {
        print('⚠️ Recipient has no FCM token, skipping push notification');
        print('   Recipient response: $recipientResponse');
        return;
      }

      print('✅ FCM token found: ${fcmToken.substring(0, 20)}...');

      // Send via Supabase Edge Function (it will save to DB and send FCM)
      print('📡 Calling Edge Function: send-fcm-notification...');
      final notificationBody = content.length > 50 ? '${content.substring(0, 50)}...' : content;
      
      try {
        final responseData = await _invokeSendFcmNotification({
            'token': fcmToken,
            'title': senderName,
            'body': notificationBody,
          'userId': recipientId, // Required: recipient user ID
            'referenceId': chatId,
            'referenceType': 'chat',
            'data': {
              'type': 'chat',
              'chatId': chatId,
              'senderId': senderId,
              'messageId': messageId,
              'messageType': 'text',
            },
        });
        
        print('✅ Edge Function response: $responseData');
        
        if (responseData == null) {
          print('⚠️ Push call failed (no response)');
        } else {
          if (responseData['notificationSaved'] == true) {
          print('✅ Notification saved to database');
        } else {
          print('⚠️ Notification may not have been saved to database');
        }
          if (responseData['success'] == true) {
        print('✅ FCM notification sent successfully');
          } else {
            print('⚠️ FCM notification was not sent');
          }
        }
      } catch (e) {
        print('❌ FCM Edge Function error: $e');
        print('   Stack trace: ${StackTrace.current}');
      }

      print('📬 Text message notification processed for user: $recipientId');
    } catch (e) {
      print('❌ Error sending text message notification: $e');
    }
  }

  Future<void> _sendTransactionNotification({
    required String recipientId,
    required String chatId,
    required String messageId,
    required String senderId,
    required String type, // rfq/quote/po/dc/invoice/payment
    required String body,
    String? referenceId,
    String? referenceType,
  }) async {
    try {
      // Get sender info for notification title
      final senderResponse = await _supabase
          .from('users')
          .select('business_name, owner_name, phone')
          .eq('id', senderId)
          .maybeSingle();

      final senderName = senderResponse?['business_name'] as String? ??
          senderResponse?['owner_name'] as String? ??
          senderResponse?['phone'] as String? ??
          'Someone';

      // Get recipient's FCM token
      final recipientResponse = await _supabase
          .from('users')
          .select('fcm_token')
          .eq('id', recipientId)
          .maybeSingle();

      final fcmToken = recipientResponse?['fcm_token'] as String?;
      if (fcmToken == null || fcmToken.isEmpty) {
        print('⚠️ Recipient has no FCM token, skipping transaction notification');
        return;
      }

      final title = senderName;
      final shortBody = body.length > 80 ? '${body.substring(0, 80)}...' : body;

      await _invokeSendFcmNotification({
          'token': fcmToken,
          'title': title,
          'body': shortBody,
          'userId': recipientId,
          'referenceId': referenceId ?? chatId,
          'referenceType': referenceType ?? type,
          'data': {
            'type': type,
            'chatId': chatId,
            'senderId': senderId,
            'messageId': messageId,
          },
      });

      print('✅ Transaction notification sent: $type -> $recipientId');
    } catch (e) {
      print('❌ Error sending transaction notification: $e');
    }
  }

  /// Find user by phone number
  Future<UserModel?> findUserByPhone(String phoneNumber) async {
    try {
      print('🔍 Searching for user with phone: $phoneNumber');
      
      // Generate all possible variations of the phone number
      final variations = _generatePhoneVariations(phoneNumber);
      print('📊 Checking ${variations.length} phone variations: $variations');
      
      // Try to find user with any of the variations
      final response = await _supabase
          .from('users')
          .select()
          .inFilter('phone', variations)
          .limit(1);  // Changed from maybeSingle() to limit(1)
      
      if ((response as List).isEmpty) {
        print('❌ User not found with phone: $phoneNumber');
        return null;
      }
      
      final userData = (response as List).first;
      print('✅ User found: ${userData['owner_name'] ?? userData['business_name']}');
      return UserModel.fromJson(userData);
    } catch (e) {
      print('❌ Error finding user by phone: $e');
      return null;
    }
  }
  
  /// Generate all possible variations of a phone number for matching
  List<String> _generatePhoneVariations(String phone) {
    final variations = <String>[];
    
    // Remove all non-digit characters except +
    final digitsOnly = phone.replaceAll(RegExp(r'[^\d+]'), '');
    
    // Remove + to get pure digits
    final pureDigits = digitsOnly.replaceAll('+', '');
    
    // For Indian numbers (starts with 91 or is 10 digits)
    if (pureDigits.startsWith('91') && pureDigits.length >= 12) {
      // Remove the 91 prefix to get the 10-digit number
      final tenDigit = pureDigits.substring(2);
      
      variations.add('+91$tenDigit');   // +919923057390
      variations.add('91$tenDigit');     // 919923057390
      variations.add(tenDigit);          // 9923057390
    } else if (pureDigits.length == 10) {
      // It's a 10-digit number
      variations.add('+91$pureDigits');  // +919923057390
      variations.add('91$pureDigits');   // 919923057390
      variations.add(pureDigits);        // 9923057390
    } else {
      // For other formats, add as-is and with +91
      variations.add(pureDigits);
      variations.add('+$pureDigits');
      if (!pureDigits.startsWith('91')) {
        variations.add('+91$pureDigits');
        variations.add('91$pureDigits');
      }
    }
    
    return variations;
  }

  /// Create or get existing chat with user
  Future<ChatModel> getOrCreateChat(String currentUserId, String contactUserId) async {
    try {
      print('💬 Getting/creating chat between $currentUserId and $contactUserId');

      // Prevent self-chat (usually indicates contact matching bug / own number)
      if (currentUserId == contactUserId) {
        throw Exception('SELF_CHAT');
      }

      // Ensure Supabase Auth session exists (RLS requires JWT)
      final authedUserId = _supabase.auth.currentUser?.id;
      if (authedUserId == null) {
        throw Exception('SESSION_EXPIRED');
      }
      
      // ✅ DEBUG: Check JWT metadata  
      final metadata = _supabase.auth.currentUser?.userMetadata;
      final appUserId = metadata?['app_user_id'];
      print('🔍 JWT Debug: auth.uid=$authedUserId, app_user_id=$appUserId, currentUserId=$currentUserId');
      if (appUserId == null) {
        print('⚠️ CRITICAL: app_user_id is NULL in JWT! RLS will BLOCK this INSERT!');
      }

      // ✅ CRITICAL: Use the APP user ID (from parameter) for RLS, not auth.uid
      // RLS policies use current_app_user_id() which reads from JWT metadata,
      // so we must use the app user ID for all operations
      
      // Check if chat already exists (check both directions)
      final existingChat = await _supabase
          .from('chats')
          .select()
          .or('and(user_id.eq.$currentUserId,contact_id.eq.$contactUserId),and(user_id.eq.$contactUserId,contact_id.eq.$currentUserId)')
          .maybeSingle();
      
      if (existingChat != null) {
        print('✅ Existing chat found: ${existingChat['id']}');
        // Map database fields to model fields
        final mappedChat = {
          'id': existingChat['id'],
          'user1_id': existingChat['user_id'],
          'user2_id': existingChat['contact_id'],
          'last_message': existingChat['last_message'],
          'last_message_at': existingChat['last_message_at'],
          'created_at': existingChat['created_at'],
          'contact_name': existingChat['contact_name'],
          'contact_photo_url': existingChat['contact_photo_url'],
          'contact_phone': existingChat['contact_phone'],
          'unread_count': existingChat['unread_count'] ?? 0,
          'is_online': existingChat['is_online'],
          'last_seen': existingChat['last_seen'],
        };
        return ChatModel.fromJson(mappedChat);
      }
      
      // Create new chat
      print('📝 Creating new chat...');
      final newChat = await _supabase
          .from('chats')
          .insert({
            'user_id': currentUserId,
            'contact_id': contactUserId,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select()
          .single();
      
      print('✅ New chat created: ${newChat['id']}');
      // Map database fields to model fields
      final mappedNewChat = {
        'id': newChat['id'],
        'user1_id': newChat['user_id'],
        'user2_id': newChat['contact_id'],
        'last_message': newChat['last_message'],
        'last_message_at': newChat['last_message_at'],
        'created_at': newChat['created_at'],
        'contact_name': newChat['contact_name'],
        'contact_photo_url': newChat['contact_photo_url'],
        'contact_phone': newChat['contact_phone'],
        'unread_count': newChat['unread_count'] ?? 0,
        'is_online': newChat['is_online'],
        'last_seen': newChat['last_seen'],
      };
      return ChatModel.fromJson(mappedNewChat);
    } catch (e) {
      print('❌ Error getting/creating chat: $e');
      throw Exception('Failed to create chat: $e');
    }
  }
}

