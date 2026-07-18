import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service for downloading media files from ImageKit and storing locally
class MediaDownloadService {
  final SupabaseClient _supabase;

  MediaDownloadService(this._supabase);

  /// Download media file from ImageKit and save locally
  Future<String> downloadMedia({
    required String messageId,
    required String imagekitUrl,
    required String fileType,
    required String userId,
  }) async {
    try {
      print('📥 Downloading media from ImageKit...');

      // 1. Check if already downloaded locally
      final existingPath = await _checkLocalFile(messageId, fileType);
      if (existingPath != null) {
        print('✅ File already exists locally: $existingPath');
        return existingPath;
      }

      // 2. Download from ImageKit
      final response = await http.get(Uri.parse(imagekitUrl));
      if (response.statusCode != 200) {
        throw Exception('Failed to download from ImageKit: ${response.statusCode}');
      }

      // 3. Save locally
      final localPath = await _saveToLocal(
        messageId,
        fileType,
        response.bodyBytes,
      );

      // 4. Update download status in database
      await _updateDownloadStatus(messageId, userId, localPath);

      print('✅ Media downloaded and saved locally: $localPath');
      return localPath;
    } catch (e) {
      print('❌ Error downloading media: $e');
      rethrow;
    }
  }

  /// Check if file already exists locally
  Future<String?> _checkLocalFile(String messageId, String fileType) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final localDir = Directory('${dir.path}/lenden_media');
      
      if (!await localDir.exists()) {
        return null;
      }

      // Try to find file with message ID
      final files = localDir.listSync();
      for (final file in files) {
        if (file.path.contains(messageId)) {
          return file.path;
        }
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Save downloaded bytes to local storage
  Future<String> _saveToLocal(
    String messageId,
    String fileType,
    List<int> bytes,
  ) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final localDir = Directory('${dir.path}/lenden_media');
      
      // Create directory if it doesn't exist
      if (!await localDir.exists()) {
        await localDir.create(recursive: true);
      }

      // Photo sharing only
      final extension = 'jpg';

      final fileName = '$messageId.$extension';
      final filePath = '${localDir.path}/$fileName';

      // Write file
      final file = File(filePath);
      await file.writeAsBytes(bytes);

      print('✅ File saved to: $filePath');
      return filePath;
    } catch (e) {
      print('❌ Error saving file: $e');
      rethrow;
    }
  }

  /// Update download status in database
  Future<void> _updateDownloadStatus(
    String messageId,
    String userId,
    String localPath,
  ) async {
    try {
      // Get current message
      final message = await _supabase
          .from('chat_messages')
          .select('metadata')
          .eq('id', messageId)
          .single();

      final metadata = message['metadata'] as Map<String, dynamic>?;
      if (metadata == null) return;

      // Update downloaded_by
      final downloadedBy = metadata['downloaded_by'] as Map<String, dynamic>? ?? {};
      downloadedBy[userId] = {
        'downloaded_at': DateTime.now().toIso8601String(),
        'local_path': localPath,
      };

      metadata['downloaded_by'] = downloadedBy;

      // Update in database
      await _supabase
          .from('chat_messages')
          .update({'metadata': metadata})
          .eq('id', messageId);

      print('✅ Download status updated in database');
    } catch (e) {
      print('⚠️ Error updating download status: $e');
    }
  }

  /// Get local file path for a message
  Future<String?> getLocalFilePath(String messageId) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final localDir = Directory('${dir.path}/lenden_media');
      
      if (!await localDir.exists()) {
        return null;
      }

      final files = localDir.listSync();
      for (final file in files) {
        if (file.path.contains(messageId)) {
          return file.path;
        }
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Check if media is downloaded for current user
  Future<bool> isDownloaded(String messageId, String userId) async {
    try {
      final message = await _supabase
          .from('chat_messages')
          .select('metadata')
          .eq('id', messageId)
          .maybeSingle();

      if (message == null) return false;

      final metadata = message['metadata'] as Map<String, dynamic>?;
      if (metadata == null) return false;

      final downloadedBy = metadata['downloaded_by'] as Map<String, dynamic>?;
      if (downloadedBy == null) return false;

      return downloadedBy.containsKey(userId);
    } catch (e) {
      return false;
    }
  }
}
