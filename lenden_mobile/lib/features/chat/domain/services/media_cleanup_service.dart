import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/imagekit_config.dart';

/// Service for cleaning up media files from ImageKit after all recipients download
class MediaCleanupService {
  final SupabaseClient _supabase;

  MediaCleanupService(this._supabase);

  /// Check and cleanup media if all participants have downloaded
  Future<void> checkAndCleanup(String messageId, String chatId) async {
    try {
      print('🧹 Checking if cleanup needed for message: $messageId');

      // 1. Get message metadata
      final message = await _supabase
          .from('chat_messages')
          .select('metadata')
          .eq('id', messageId)
          .maybeSingle();

      if (message == null) return;

      final metadata = message['metadata'] as Map<String, dynamic>?;
      if (metadata == null || metadata['cloud_deleted'] == true) {
        print('⚠️ No metadata or already deleted from cloud');
        return;
      }

      // 2. Get chat participants
      final chat = await _supabase
          .from('chats')
          .select('user_id, contact_id')
          .eq('id', chatId)
          .single();

      final userId = chat['user_id'] as String;
      final contactId = chat['contact_id'] as String;
      final participants = [userId, contactId];

      // 3. Check if all participants have downloaded
      final downloadedBy = metadata['downloaded_by'] as Map<String, dynamic>? ?? {};
      
      bool allDownloaded = true;
      for (final participantId in participants) {
        if (!downloadedBy.containsKey(participantId)) {
          allDownloaded = false;
          break;
        }
      }

      // 4. If all downloaded, delete from ImageKit
      if (allDownloaded) {
        await _deleteFromImageKit(messageId, metadata);
        print('✅ Cleanup completed for message: $messageId');
      } else {
        print('⏳ Not all participants have downloaded yet');
      }
    } catch (e) {
      print('❌ Error in cleanup check: $e');
    }
  }

  /// Delete file from ImageKit
  Future<void> _deleteFromImageKit(
    String messageId,
    Map<String, dynamic> metadata,
  ) async {
    try {
      final fileId = metadata['file_id'] as String?;
      if (fileId == null) {
        print('⚠️ No file ID found in metadata');
        return;
      }

      print('🗑️ Deleting file from ImageKit: $fileId');

      // ImageKit Delete API
      final credentials = base64Encode(
        utf8.encode('${ImageKitConfig.privateKey}:'),
      );

      final response = await http.delete(
        Uri.parse('https://api.imagekit.io/v1/files/$fileId'),
        headers: {
          'Authorization': 'Basic $credentials',
        },
      );

      if (response.statusCode == 204 || response.statusCode == 200) {
        print('✅ File deleted from ImageKit');

        // Update metadata in database
        metadata['cloud_deleted'] = true;
        metadata['deleted_at'] = DateTime.now().toIso8601String();

        await _supabase
            .from('chat_messages')
            .update({'metadata': metadata})
            .eq('id', messageId);

        print('✅ Metadata updated with deletion status');
      } else {
        print('⚠️ ImageKit delete failed: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      print('❌ Error deleting from ImageKit: $e');
    }
  }

  /// Manually trigger cleanup for a message (admin function)
  Future<void> forceCleanup(String messageId) async {
    try {
      final message = await _supabase
          .from('chat_messages')
          .select('metadata, chat_id')
          .eq('id', messageId)
          .maybeSingle();

      if (message == null) return;

      final metadata = message['metadata'] as Map<String, dynamic>?;
      if (metadata == null) return;

      await _deleteFromImageKit(messageId, metadata);
    } catch (e) {
      print('❌ Error in force cleanup: $e');
    }
  }

  /// Cleanup old media (>30 days) that was never downloaded
  Future<void> cleanupOrphanedMedia() async {
    try {
      print('🧹 Cleaning up orphaned media...');

      final thirtyDaysAgo = DateTime.now().subtract(const Duration(days: 30));

      // Get image messages older than 30 days
      final messages = await _supabase
          .from('chat_messages')
          .select('id, metadata, chat_id, message_type, created_at')
          .eq('message_type', 'image')
          .lt('created_at', thirtyDaysAgo.toIso8601String());

      int cleanedCount = 0;

      for (final message in messages as List) {
        final metadata = message['metadata'] as Map<String, dynamic>?;
        if (metadata == null || metadata['cloud_deleted'] == true) continue;

        final downloadedBy = metadata['downloaded_by'] as Map<String, dynamic>? ?? {};
        
        // If no one downloaded it in 30 days, delete it
        if (downloadedBy.isEmpty) {
          await _deleteFromImageKit(message['id'] as String, metadata);
          cleanedCount++;
        }
      }

      print('✅ Cleaned up $cleanedCount orphaned media files');
    } catch (e) {
      print('❌ Error cleaning up orphaned media: $e');
    }
  }

  /// Get storage statistics
  Future<Map<String, dynamic>> getStorageStats() async {
    try {
      // Count total media messages
      final totalMedia = await _supabase
          .from('chat_messages')
          .select('id')
          .eq('message_type', 'image');

      // Count deleted from cloud
      final deletedMedia = await _supabase
          .from('chat_messages')
          .select('id')
          .eq('message_type', 'image')
          .contains('metadata', {'cloud_deleted': true});

      return {
        'total_media': (totalMedia as List).length,
        'cloud_deleted': (deletedMedia as List).length,
        'still_in_cloud': (totalMedia as List).length - (deletedMedia as List).length,
      };
    } catch (e) {
      print('❌ Error getting storage stats: $e');
      return {};
    }
  }
}
