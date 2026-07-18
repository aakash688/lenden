import '../../../shared/models/chat_message_model.dart';
import './enhanced_chat_repository.dart';
import './offline_chat_repository.dart';
import '../../../core/sync/connection_monitor.dart';
import 'package:uuid/uuid.dart';

/// Hybrid repository that combines online and offline capabilities
/// Implements offline-first strategy for better UX and performance
class HybridChatRepository {
  final EnhancedChatRepository _online;
  final OfflineChatRepository _offline;
  final ConnectionMonitor _connection;

  HybridChatRepository({
    required EnhancedChatRepository online,
    required OfflineChatRepository offline,
    required ConnectionMonitor connection,
  })  : _online = online,
        _offline = offline,
        _connection = connection;

  /// Get messages - offline first, then sync in background
  /// This provides instant load from local DB
  Future<List<ChatMessageModel>> getMessages(
    String chatId, {
    int limit = 50,
    DateTime? before,
  }) async {
    try {
      print('🔄 HYBRID REPO: Loading messages for chat: $chatId');
      print('📡 Connection status: ${_connection.isOnline ? "ONLINE" : "OFFLINE"}');
      print('📦 Loading messages from local DB first...');
      
      // 1. Load from local DB immediately (instant!)
      final localMessages = await _offline.getMessages(chatId);
      
      print('✅ Loaded ${localMessages.length} messages from local DB');

      // 2. If online, sync in background (don't wait)
      if (_connection.isOnline) {
        print('🌐 Online detected - starting background sync');
        _syncMessagesInBackground(chatId, before: before, limit: limit);
      } else {
        print('📴 Offline - using ${localMessages.length} cached messages only');
      }

      return localMessages;
    } catch (e) {
      print('❌ Error loading messages from local: $e');
      
      // Fallback to online if local fails
      if (_connection.isOnline) {
        print('⚠️ Falling back to online repository');
        return await _online.getMessages(chatId, limit: limit, before: before);
      }
      
      print('⚠️ Offline and local failed - returning empty');
      return [];
    }
  }

  /// Sync messages in background without blocking UI
  Future<void> _syncMessagesInBackground(
    String chatId, {
    DateTime? before,
    int limit = 50,
  }) async {
    try {
      print('🔄 Background sync started for chat: $chatId');
      
      // Fetch latest from server
      final serverMessages = await _online.getMessages(
        chatId,
        limit: limit,
        before: before,
      );
      
      print('📥 Fetched ${serverMessages.length} messages from server');
      
      // Save messages to local DB for offline access
      await _offline.saveMessagesToLocal(serverMessages);
      
      print('✅ Background sync completed - messages cached locally');
    } catch (e) {
      print('⚠️ Background sync failed: $e');
      // Don't throw - this is background operation
    }
  }

  /// Send message - works offline with queue
  Future<ChatMessageModel> sendTextMessage(
    String chatId,
    String userId,
    String content,
  ) async {
    try {
      print('💬 HYBRID REPO: Sending message...');
      print('📡 Connection status: ${_connection.isOnline ? "ONLINE" : "OFFLINE"}');
      
      // Use UUIDs everywhere (matches server schema and avoids sync failures)
      final messageId = const Uuid().v4();
      final now = DateTime.now().toUtc(); // Use UTC to match server

      // Always persist locally first so the message survives app restarts.
      // IMPORTANT: Do NOT store local-only flags like `synced/queued` in server metadata.
      // Server metadata should only include stable identifiers (client_local_id) for dedupe.
      final localMessage = ChatMessageModel(
        id: messageId,
        chatId: chatId,
        senderId: userId,
        type: MessageType.text,
        content: content,
        createdAt: now,
        messageStatus: _connection.isOnline ? 'sending' : 'queued',
        metadata: {
          'client_local_id': messageId,
        },
      );

      await _offline.saveMessageToLocal(localMessage, synced: false);
      
      // 2. If online, try to send to server immediately
      if (_connection.isOnline) {
        try {
          print('🌐 Sending to server...');
          final sentMessage = await _online.sendTextMessage(
            chatId,
            userId,
            content,
            messageIdOverride: messageId,
            metadata: {
              'client_local_id': messageId,
            },
          );
          print('✅ Message sent to server successfully');
          
          // Save server message to local DB (already synced)
          await _offline.saveMessageToLocal(sentMessage, synced: true);
          await _offline.markAsSynced(messageId);
          
          return sentMessage;
        } catch (e) {
          print('⚠️ Failed to send to server, saving locally: $e');

          // Keep locally as queued/pending (will be retried by syncPendingMessages)
          final queuedMessage = ChatMessageModel(
            id: localMessage.id,
            chatId: localMessage.chatId,
            senderId: localMessage.senderId,
            type: localMessage.type,
            content: localMessage.content,
            createdAt: localMessage.createdAt,
            messageStatus: 'queued',
            metadata: {
              ...(localMessage.metadata ?? const <String, dynamic>{}),
              // Keep error locally (won't be sent to server)
              'local_last_error': '$e',
            },
          );

          await _offline.saveMessageToLocal(queuedMessage, synced: false);
          return queuedMessage;
        }
      } else {
        print('📴 Offline mode: Message queued locally for later sync');
        return localMessage;
      }
    } catch (e) {
      print('❌ Error in sendTextMessage: $e');
      rethrow;
    }
  }

  /// Send image message - works offline with queue
  Future<ChatMessageModel> sendImageMessage(
    String chatId,
    String userId, {
    required Map<String, dynamic> mediaMetadata,
    String? caption,
  }) async {
    try {
      // For now, images require online connection
      // TODO: Queue images for upload when back online
      if (!_connection.isOnline) {
        throw Exception('Image upload requires internet connection');
      }

      final sent = await _online.sendImageMessage(
        chatId,
        userId,
        mediaMetadata: mediaMetadata,
        caption: caption,
      );

      // CRITICAL: cache immediately so the image doesn't disappear until navigation.
      // Without this, realtime removes the optimistic bubble but provider reload reads
      // local DB (still missing the server image) => temporary "disappear".
      await _offline.saveMessageToLocal(sent, synced: true);

      return sent;
    } catch (e) {
      print('❌ Error sending image: $e');
      rethrow;
    }
  }

  /// Sync pending messages when connection restored
  Future<int> syncPendingMessages() async {
    if (!_connection.isOnline) {
      print('📴 Cannot sync - offline');
      return 0;
    }

    try {
      print('🔄 Syncing pending messages...');
      
      // Get unsynced messages from offline repository
      final pendingMessages = await _offline.getPendingMessages();
      
      if (pendingMessages.isEmpty) {
        print('✅ No pending messages to sync');
        return 0;
      }

      print('📤 Syncing ${pendingMessages.length} pending messages...');
      
      int successCount = 0;
      
      for (final msg in pendingMessages) {
        try {
          final overrideId = _isUuid(msg.id) ? msg.id : null;

          // Send to server
          final serverMessage = await _online.sendTextMessage(
            msg.chatId,
            msg.senderId,
            msg.content ?? '',
            messageIdOverride: overrideId,
            metadata: {
              // Only send stable identifier for dedupe; never send local flags to server.
              'client_local_id': msg.id,
            },
          );
          
          if (overrideId != null) {
            // Mark local message as synced (same ID on server)
            await _offline.markAsSynced(msg.id);
          } else {
            // Legacy/local-only IDs (non-UUID). Replace local record with server record.
            await _offline.deleteMessageById(msg.id);
          }
          
          // Update local message with server details
          await _offline.saveMessageToLocal(serverMessage, synced: true);
          
          successCount++;
          print('✅ Synced message: ${msg.id} → Server ID: ${serverMessage.id}');
        } catch (e) {
          print('⚠️ Failed to sync message ${msg.id}: $e');
        }
      }
      
      print('✅ Sync complete: $successCount/${pendingMessages.length} succeeded');
      return successCount;
    } catch (e) {
      print('❌ Error syncing pending messages: $e');
      return 0;
    }
  }

  bool _isUuid(String value) {
    final v = value.trim();
    final uuidRegex = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    return uuidRegex.hasMatch(v);
  }

  /// Get pending message count
  Future<int> getPendingMessageCount() async {
    try {
      final pending = await _offline.getPendingMessages();
      return pending.length;
    } catch (e) {
      print('⚠️ Error getting pending count: $e');
      return 0;
    }
  }

  /// Check if there are pending messages
  Future<bool> hasPendingMessages() async {
    final count = await getPendingMessageCount();
    return count > 0;
  }

  /// Delete message for current user
  Future<void> deleteMessageForMe(String messageId, String userId) async {
    // Always use online repo for deletions (needs server sync)
    if (!_connection.isOnline) {
      throw Exception('Deletion requires internet connection');
    }
    
    print('🗑️ Deleting message for user: $messageId');
    await _online.deleteMessageForMe(messageId, userId);
    print('✅ Message deleted on server');
    
    // Remove from local DB as well
    try {
      await _offline.deleteMessageById(messageId);
    } catch (e) {
      print('⚠️ Warning: Failed to delete from local DB: $e');
    }
  }

  /// Delete multiple messages for current user
  Future<void> deleteMultipleForMe(List<String> messageIds, String userId) async {
    if (!_connection.isOnline) {
      throw Exception('Deletion requires internet connection');
    }
    
    print('🗑️ Bulk deleting ${messageIds.length} messages');
    await _online.deleteMultipleForMe(messageIds, userId);
    print('✅ Messages deleted on server');
    
    // Remove from local DB as well
    try {
      for (final messageId in messageIds) {
        await _offline.deleteMessageById(messageId);
      }
      print('✅ ${messageIds.length} messages deleted from local DB');
    } catch (e) {
      print('⚠️ Warning: Failed to delete from local DB: $e');
    }
  }

  /// Delete message for everyone
  Future<void> deleteMessageForEveryone(String messageId, String userId) async {
    if (!_connection.isOnline) {
      throw Exception('Deletion requires internet connection');
    }
    
    print('🗑️ Deleting message for everyone: $messageId');
    await _online.deleteMessageForEveryone(messageId, userId);
    print('✅ Message deleted for everyone on server');
    
    // Remove from local DB as well
    try {
      await _offline.deleteMessageById(messageId);
    } catch (e) {
      print('⚠️ Warning: Failed to delete from local DB: $e');
    }
  }

  /// Clear chat for current user
  Future<void> clearChatForMe(String chatId, String userId) async {
    if (!_connection.isOnline) {
      throw Exception('Clear chat requires internet connection');
    }
    
    print('🧹 Clearing chat for user: $chatId');
    await _online.clearChatForMe(chatId, userId);
    print('✅ Chat cleared on server');
    
    // Clear from local DB as well
    try {
      await _offline.deleteMessagesByChat(chatId);
    } catch (e) {
      print('⚠️ Warning: Failed to clear from local DB: $e');
    }
  }

  /// Check if can delete for everyone
  Future<bool> canDeleteForEveryone(String messageId, String userId) async {
    if (!_connection.isOnline) {
      return false;
    }
    
    return await _online.canDeleteForEveryone(messageId, userId);
  }

  /// Get connection status
  bool get isOnline => _connection.isOnline;
}
