import 'dart:io';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../core/config/imagekit_config.dart';

/// Service for uploading media files to ImageKit with compression and local storage
class MediaUploadService {
  MediaUploadService();

  /// Upload image to ImageKit and store locally
  Future<Map<String, dynamic>> uploadImage({
    required File imageFile,
    required String chatId,
    required String senderId,
  }) async {
    try {
      print('📤 Uploading image...');

      // 1. Compress image before upload
      final compressedFile = await _compressImage(imageFile);
      if (compressedFile == null) {
        throw Exception('Failed to compress image');
      }

      // 2. Upload to ImageKit
      final fileName = 'chat_${chatId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final imagekitUrl = await ImageKitConfig.uploadImage(
        imageFile: compressedFile,
        fileName: fileName,
        folder: '/chat_media',
      );

      // 3. Store locally
      final localPath = await _saveLocally(compressedFile, fileName);

      // 4. Get file info
      final fileSize = await compressedFile.length();

      // 5. Create metadata
      final metadata = {
        'imagekit_url': imagekitUrl,
        'file_id': _extractFileId(imagekitUrl),
        'file_type': 'image',
        'file_size': fileSize,
        'downloaded_by': {
          senderId: {
            'downloaded_at': DateTime.now().toIso8601String(),
            'local_path': localPath,
          },
        },
        'cloud_deleted': false,
      };

      print('✅ Image uploaded successfully');
      return metadata;
    } catch (e) {
      print('❌ Error uploading image: $e');
      rethrow;
    }
  }

  /// Compress image before upload
  Future<File?> _compressImage(File file) async {
    try {
      final dir = await getTemporaryDirectory();
      final targetPath = '${dir.path}/compressed_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        quality: 85,
        minWidth: 1920,
        minHeight: 1080,
      );

      if (result == null) return null;
      return File(result.path);
    } catch (e) {
      print('⚠️ Error compressing image: $e');
      return file; // Return original if compression fails
    }
  }

  /// Save file locally for offline access
  Future<String> _saveLocally(File file, String fileName) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final localDir = Directory('${dir.path}/lenden_media');
      
      // Create directory if it doesn't exist
      if (!await localDir.exists()) {
        await localDir.create(recursive: true);
      }

      final localPath = '${localDir.path}/$fileName';
      await file.copy(localPath);

      print('✅ File saved locally: $localPath');
      return localPath;
    } catch (e) {
      print('❌ Error saving file locally: $e');
      rethrow;
    }
  }

  /// Extract file ID from ImageKit URL
  String _extractFileId(String url) {
    // ImageKit URL format: https://ik.imagekit.io/lenden/chat_media/filename.jpg
    final uri = Uri.parse(url);
    final pathSegments = uri.pathSegments;
    return pathSegments.isNotEmpty ? pathSegments.last : '';
  }

  /// Validate file size (max 10MB for images, 25MB for documents)
  bool validateFileSize(File file, String fileType) {
    final fileSize = file.lengthSync();
    // Photo sharing only
    const maxSize = 10 * 1024 * 1024;
    return fileSize <= maxSize;
  }

  /// Get supported file extensions
  static const List<String> supportedImageExtensions = ['jpg', 'jpeg', 'png', 'gif', 'webp'];
}
