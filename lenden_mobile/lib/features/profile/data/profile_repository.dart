import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../shared/models/user_model.dart';
import '../../../core/config/imagekit_config.dart';

/// Repository for profile management operations
class ProfileRepository {
  final SupabaseClient _supabase;

  ProfileRepository(this._supabase);

  /// Update user profile
  Future<UserModel> updateProfile(String userId, Map<String, dynamic> updates) async {
    try {
      print('📝 Updating profile for user: $userId');
      print('   Updates: $updates');

      // Add updated_at timestamp
      updates['updated_at'] = DateTime.now().toIso8601String();

      // Update in database
      final response = await _supabase
          .from('users')
          .update(updates)
          .eq('id', userId)
          .select()
          .single();

      print('✅ Profile updated successfully');
      return UserModel.fromJson(response);
    } catch (e) {
      print('❌ Error updating profile: $e');
      throw Exception('Failed to update profile: $e');
    }
  }

  /// Upload profile photo
  Future<String> uploadProfilePhoto(File photo) async {
    try {
      print('📸 Uploading profile photo...');
      
      final fileName = 'profile_${DateTime.now().millisecondsSinceEpoch}.jpg';
      
      // Try ImageKit first
      try {
        final url = await ImageKitConfig.uploadImage(
          imageFile: photo,
          fileName: fileName,
          folder: '/profiles',
        );
        
        print('✅ Profile photo uploaded to ImageKit: $url');
        return url;
      } catch (e) {
        print('⚠️ ImageKit failed, falling back to Supabase Storage: $e');
        
        // Fallback to Supabase storage
        final bytes = await photo.readAsBytes();
        
        await _supabase.storage
            .from('profile-photos')
            .uploadBinary(fileName, bytes);
        
        final url = _supabase.storage
            .from('profile-photos')
            .getPublicUrl(fileName);
        
        print('✅ Photo uploaded to Supabase: $url');
        return url;
      }
    } catch (e) {
      print('❌ Error uploading photo: $e');
      throw Exception('Failed to upload photo: $e');
    }
  }

  /// Delete profile photo
  Future<void> deleteProfilePhoto(String photoUrl) async {
    try {
      print('🗑️ Deleting profile photo: $photoUrl');
      
      // Extract file name from URL
      final uri = Uri.parse(photoUrl);
      final fileName = uri.pathSegments.last;
      
      await _supabase.storage
          .from('profile-photos')
          .remove([fileName]);
      
      print('✅ Photo deleted');
    } catch (e) {
      print('❌ Error deleting photo: $e');
      // Don't throw - deletion failure shouldn't break the flow
    }
  }

  /// Get user profile by ID
  Future<UserModel> getProfile(String userId) async {
    try {
      final response = await _supabase
          .from('users')
          .select()
          .eq('id', userId)
          .single();
      
      return UserModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching profile: $e');
      throw Exception('Failed to fetch profile: $e');
    }
  }

  /// Submit vendor upgrade request
  Future<void> submitVendorRequest(String userId, Map<String, dynamic> vendorData) async {
    try {
      print('📝 Submitting vendor request for user: $userId');
      print('   Vendor data: $vendorData');

      final now = DateTime.now().toIso8601String();

      // Update user with vendor request data
      await _supabase
          .from('users')
          .update({
            'vendor_request_data': vendorData,
            'vendor_status': 'pending',
            'vendor_request_submitted_at': now,
            'updated_at': now,
          })
          .eq('id', userId);

      print('✅ Vendor request submitted successfully');
    } catch (e) {
      print('❌ Error submitting vendor request: $e');
      throw Exception('Failed to submit vendor request: $e');
    }
  }

  /// Cancel/Withdraw vendor request
  Future<void> cancelVendorRequest(String userId) async {
    try {
      print('🚫 Cancelling vendor request for user: $userId');

      await _supabase
          .from('users')
          .update({
            'vendor_request_data': null,
            'vendor_status': null,
            'vendor_request_submitted_at': null,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', userId);

      print('✅ Vendor request cancelled');
    } catch (e) {
      print('❌ Error cancelling vendor request: $e');
      throw Exception('Failed to cancel vendor request: $e');
    }
  }
}
