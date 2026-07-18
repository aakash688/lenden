import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

/// ImageKit configuration for image upload
class ImageKitConfig {
  static const String publicKey = 'public_g1u5mGURASvKKyrjvqMrjA2magk=';
  static const String privateKey = 'private_oEWaoc4gXT/+m3/X/pvTNCQ1Dos=';
  static const String urlEndpoint = 'https://ik.imagekit.io/lenden/';
  static const String uploadEndpoint = 'https://upload.imagekit.io/api/v1/files/upload';

  /// Get authentication headers for ImageKit
  static Map<String, String> _getAuthHeaders() {
    final credentials = base64Encode(utf8.encode('$privateKey:'));
    return {
      'Authorization': 'Basic $credentials',
    };
  }

  /// Upload image to ImageKit
  static Future<String> uploadImage({
    required File imageFile,
    required String fileName,
    String folder = '/catalog',
  }) async {
    try {
      print('📸 Uploading to ImageKit: $fileName');
      
      // Read image as bytes
      final bytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(bytes);

      // Prepare request
      final request = http.MultipartRequest('POST', Uri.parse(uploadEndpoint));
      
      // Add auth headers
      request.headers.addAll(_getAuthHeaders());

      request.fields['file'] = base64Image;
      request.fields['fileName'] = fileName;
      request.fields['folder'] = folder;

      // Send request
      final response = await request.send();
      final responseData = await response.stream.bytesToString();
      final jsonData = json.decode(responseData);

      if (response.statusCode == 200) {
        print('✅ Image uploaded to ImageKit: ${jsonData['url']}');
        return jsonData['url'] as String;
      } else {
        print('❌ ImageKit upload failed: ${jsonData['message']}');
        throw Exception(jsonData['message'] ?? 'Upload failed');
      }
    } catch (e) {
      print('❌ ImageKit upload error: $e');
      throw Exception('Failed to upload image: $e');
    }
  }

  /// Upload multiple images
  static Future<List<String>> uploadMultipleImages({
    required List<XFile> imageFiles,
    String folder = '/catalog',
  }) async {
    final urls = <String>[];

    for (var i = 0; i < imageFiles.length; i++) {
      final file = File(imageFiles[i].path);
      final fileName = 'item_${DateTime.now().millisecondsSinceEpoch}_$i.jpg';

      try {
        final url = await uploadImage(
          imageFile: file,
          fileName: fileName,
          folder: folder,
        );
        urls.add(url);
      } catch (e) {
        // Log error - in production, use proper logging service
        // ignore: avoid_print
        print('Failed to upload image $i: $e');
        // Continue with other images
      }
    }

    return urls;
  }

  /// Pick and upload image
  static Future<String?> pickAndUploadImage({
    ImageSource source = ImageSource.gallery,
    String folder = '/catalog',
  }) async {
    try {
      final picker = ImagePicker();
      final xFile = await picker.pickImage(source: source);

      if (xFile == null) return null;

      final file = File(xFile.path);
      final fileName = 'item_${DateTime.now().millisecondsSinceEpoch}.jpg';

      return await uploadImage(
        imageFile: file,
        fileName: fileName,
        folder: folder,
      );
    } catch (e) {
      throw Exception('Failed to pick and upload image: $e');
    }
  }

  /// Pick and upload multiple images
  static Future<List<String>> pickAndUploadMultipleImages({
    String folder = '/catalog',
    int maxImages = 5,
  }) async {
    try {
      final picker = ImagePicker();
      final xFiles = await picker.pickMultiImage();

      if (xFiles.isEmpty) return [];

      // Limit to maxImages
      final limitedFiles = xFiles.take(maxImages).toList();

      return await uploadMultipleImages(
        imageFiles: limitedFiles,
        folder: folder,
      );
    } catch (e) {
      throw Exception('Failed to pick and upload images: $e');
    }
  }

  /// Get optimized image URL with transformations
  static String getOptimizedUrl(
    String originalUrl, {
    int? width,
    int? height,
    int quality = 80,
  }) {
    // ImageKit automatic optimization
    final params = <String>[];

    if (width != null) params.add('w-$width');
    if (height != null) params.add('h-$height');
    params.add('q-$quality');

    if (params.isEmpty) return originalUrl;

    // ImageKit URL transformation format
    // Example: https://ik.imagekit.io/your_id/tr:w-300,h-300,q-80/image.jpg
    final transformation = 'tr:${params.join(',')}';

    // Insert transformation into URL
    return originalUrl.replaceFirst(
      urlEndpoint,
      '$urlEndpoint$transformation/',
    );
  }

  /// Get thumbnail URL
  static String getThumbnailUrl(String originalUrl) {
    return getOptimizedUrl(originalUrl, width: 150, height: 150);
  }
}
