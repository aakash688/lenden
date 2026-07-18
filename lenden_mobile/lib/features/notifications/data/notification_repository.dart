import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/notification_service.dart';

/// Repository for managing notification-related data
class NotificationRepository {
  final SupabaseClient _supabase;

  NotificationRepository(this._supabase);

  /// Save device token to database
  Future<void> saveDeviceToken(String userId, String token) async {
    try {
      print('💾 Saving device token for user: $userId');
      
      await _supabase.from('user_devices').upsert({
        'user_id': userId,
        'fcm_token': token,
        'platform': 'android',
        'updated_at': DateTime.now().toIso8601String(),
      });
      
      print('✅ Device token saved to database');
    } catch (e) {
      print('❌ Error saving device token: $e');
      // Don't throw - this is not critical
    }
  }

  /// Register device for push notifications
  Future<void> registerDevice(String userId) async {
    try {
      final token = await NotificationService.getDeviceToken();
      if (token != null) {
        await saveDeviceToken(userId, token);
      } else {
        print('⚠️ No FCM token available');
      }
    } catch (e) {
      print('❌ Error registering device: $e');
    }
  }

  /// Remove device token from database
  Future<void> removeDeviceToken(String userId, String token) async {
    try {
      await _supabase
          .from('user_devices')
          .delete()
          .eq('user_id', userId)
          .eq('fcm_token', token);
      
      print('✅ Device token removed from database');
    } catch (e) {
      print('❌ Error removing device token: $e');
    }
  }
}
