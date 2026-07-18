import 'package:supabase_flutter/supabase_flutter.dart';
import './chat_repository.dart';
import '../../../shared/models/chat_message_model.dart';

/// Enhanced chat repository with per-user deletion support
/// Extends the base ChatRepository with new deletion methods
class EnhancedChatRepository extends ChatRepository {
  final SupabaseClient _supabase;
  
  EnhancedChatRepository(this._supabase) : super(_supabase);

  /// Delete message for current user only (soft delete)
  /// The message remains in the database but is hidden from this user
  Future<void> deleteMessageForMe(String messageId, String userId) async {
    try {
      print('🗑️ Deleting message for user: $messageId');
      
      await _supabase.rpc('delete_message_for_user', params: {
        'message_id': messageId,
        'user_id': userId,
      });
      
      print('✅ Message deleted for user');
    } catch (e) {
      print('❌ Error deleting message for user: $e');
      throw Exception('Failed to delete message: $e');
    }
  }

  /// Delete multiple messages for current user (bulk operation)
  Future<void> deleteMultipleForMe(
    List<String> messageIds,
    String userId,
  ) async {
    try {
      print('🗑️ Bulk deleting ${messageIds.length} messages for user');
      
      await _supabase.rpc('delete_messages_bulk', params: {
        'message_ids': messageIds,
        'user_id': userId,
      });
      
      print('✅ Messages bulk deleted for user');
    } catch (e) {
      print('❌ Error bulk deleting messages: $e');
      throw Exception('Failed to delete messages: $e');
    }
  }

  /// Delete message for everyone (only sender, within 5 minutes)
  /// This permanently removes the message from the database
  Future<void> deleteMessageForEveryone(
    String messageId,
    String senderId,
  ) async {
    try {
      print('🗑️ Deleting message for everyone: $messageId');
      
      await _supabase.rpc('delete_message_for_everyone', params: {
        'message_id': messageId,
        'sender_id': senderId,
      });
      
      print('✅ Message deleted for everyone');
    } catch (e) {
      print('❌ Error deleting message for everyone: $e');
      
      // Parse error message
      final errorStr = e.toString().toLowerCase();
      if (errorStr.contains('only sender')) {
        throw Exception('You can only delete your own messages');
      } else if (errorStr.contains('5 minutes')) {
        throw Exception('You can only delete messages within 5 minutes');
      } else {
        throw Exception('Failed to delete message: $e');
      }
    }
  }

  /// Check if user can delete message for everyone
  /// Returns true if:
  /// - User is the sender
  /// - Message was sent less than 5 minutes ago
  Future<bool> canDeleteForEveryone(String messageId, String userId) async {
    try {
      final response = await _supabase
          .from('chat_messages')
          .select('sender_id, created_at')
          .eq('id', messageId)
          .maybeSingle();

      if (response == null) return false;

      final senderId = response['sender_id'] as String?;
      final createdAtStr = response['created_at'] as String?;

      if (senderId != userId) return false;
      if (createdAtStr == null) return false;

      final createdAt = DateTime.parse(createdAtStr);
      final now = DateTime.now();
      final difference = now.difference(createdAt);

      return difference.inMinutes < 5;
    } catch (e) {
      print('⚠️ Error checking delete permission: $e');
      return false;
    }
  }

  /// Toggle star on a message
  Future<void> toggleStarMessage(String messageId, String userId) async {
    try {
      await _supabase.rpc('toggle_star_message', params: {
        'message_id': messageId,
        'user_id': userId,
      });
      
      print('⭐ Message star toggled');
    } catch (e) {
      print('❌ Error toggling star: $e');
      throw Exception('Failed to star message: $e');
    }
  }

  /// Get starred messages for a user
  Future<List<ChatMessageModel>> getStarredMessages(String userId) async {
    try {
      final response = await _supabase
          .from('user_starred_messages')
          .select()
          .limit(100);

      final messages = (response as List)
          .map((json) {
            try {
              return ChatMessageModel.fromJson(json);
            } catch (e) {
              print('⚠️ Warning: Failed to parse starred message: $e');
              return null;
            }
          })
          .whereType<ChatMessageModel>()
          .toList();

      print('✅ Fetched ${messages.length} starred messages');
      return messages;
    } catch (e) {
      print('❌ Error fetching starred messages: $e');
      return [];
    }
  }

  /// Clear chat for current user only
  /// Unlike the original clearChat, this only hides messages for current user
  Future<void> clearChatForMe(String chatId, String userId) async {
    try {
      print('🗑️ Clearing chat for user: $chatId');
      
      // Get message IDs that aren't already deleted by this user
      // Note: RLS policy automatically filters out already-deleted messages
      final response = await _supabase
          .from('chat_messages')
          .select('id')
          .eq('chat_id', chatId);
      
      final messageIds = (response as List)
          .map((json) => json['id'] as String)
          .toList();
      
      if (messageIds.isEmpty) {
        print('✅ No messages to clear');
        return;
      }
      
      // Bulk delete all messages for this user
      await deleteMultipleForMe(messageIds, userId);
      
      print('✅ Chat cleared for user (${messageIds.length} messages)');
    } catch (e) {
      print('❌ Error clearing chat for user: $e');
      throw Exception('Failed to clear chat: $e');
    }
  }

  /// Get messages excluding deleted ones for current user
  /// This overrides the parent method to filter by deleted_by
  @override
  /// Get messages with pagination support and validation
  /// OPTIMIZED: Validates inputs, supports pagination, filters deleted messages
  Future<List<ChatMessageModel>> getMessages(
    String chatId, {
    int limit = 50,
    DateTime? before,
    DateTime? after,
  }) async {
    try {
      // Input validation
      if (chatId.isEmpty) {
        print('⚠️ Warning: Empty chat ID');
        return [];
      }
      
      // Limit validation (prevent excessive API calls)
      if (limit < 1 || limit > 100) {
        print('⚠️ Warning: Invalid limit $limit, using 50');
        limit = 50;
      }

      print('📨 Fetching messages for chat: $chatId (limit: $limit)');

      // Get current user ID
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) {
        print('⚠️ Warning: No current user');
        return [];
      }

      // Build query with pagination
      // Note: RLS policy automatically filters out messages in deleted_by array
      dynamic query = _supabase
          .from('chat_messages')
          .select()
          .eq('chat_id', chatId);
      
      // Add pagination filters BEFORE ordering and limit
      if (before != null) {
        query = query.lt('created_at', before.toIso8601String());
      }
      
      if (after != null) {
        query = query.gt('created_at', after.toIso8601String());
      }
      
      // Apply ordering and limit last
      query = query.order('created_at', ascending: false).limit(limit);

      final response = await query;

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

      print('✅ Fetched ${messages.length} messages (filtered deleted)');
      return messages;
    } catch (e) {
      print('❌ Error fetching messages: $e');
      return [];
    }
  }
}
