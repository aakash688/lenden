import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';
import '../../../core/config/supabase_config.dart';
import 'package:http/http.dart' as http;
import '../../../../core/config/firebase_config.dart';

/// Service for Firebase Cloud Messaging (Push Notifications)
class FCMService {
  FirebaseMessaging? _messaging;
  final SupabaseClient _supabase;

  FCMService(this._supabase) {
    // Only initialize messaging if Firebase is available
    if (FirebaseConfig.isAvailable) {
      try {
        _messaging = FirebaseMessaging.instance;
      } catch (e) {
        print('⚠️ Could not initialize FirebaseMessaging: $e');
      }
    }
  }

  /// Initialize FCM and request permissions
  Future<void> initialize() async {
    // Check if Firebase is available (not on Windows)
    if (!FirebaseConfig.isAvailable || _messaging == null) {
      print('⚠️ FCM not available on this platform (Windows). Real-time features use Supabase.');
      return;
    }
    
    try {
      print('🔔 Initializing FCM Service...');

      // Request notification permissions
      final settings = await _messaging!.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        print('✅ User granted notification permission');
      } else if (settings.authorizationStatus == AuthorizationStatus.provisional) {
        print('⚠️ User granted provisional notification permission');
      } else {
        print('❌ User declined notification permission');
        return;
      }

      // Get FCM token
      final token = await _messaging!.getToken();
      if (token != null) {
        print('✅ FCM Token: $token');
        await _saveFCMToken(token);
      }

      // Listen for token refresh
      _messaging!.onTokenRefresh.listen((newToken) {
        print('🔄 FCM Token refreshed: $newToken');
        _saveFCMToken(newToken);
      });

      // Handle foreground messages
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

      // Handle background message tap
      FirebaseMessaging.onMessageOpenedApp.listen(_handleBackgroundMessageTap);

      // Check if app was opened from a terminated state by tapping notification
      final initialMessage = await _messaging!.getInitialMessage();
      if (initialMessage != null) {
        print('📬 App opened from notification: ${initialMessage.notification?.title}');
        _handleNotificationTap(initialMessage);
      }

      print('✅ FCM Service initialized');
    } catch (e) {
      print('❌ Error initializing FCM: $e');
    }
  }

  /// Save FCM token to user's profile
  Future<void> _saveFCMToken(String token) async {
    try {
      // IMPORTANT: our `users` table uses the application user id (app_user_id),
      // not the Supabase auth uid.
      final appUserId = _supabase.auth.currentUser?.userMetadata?['app_user_id'] as String?;
      final userId = appUserId;
      if (userId == null) return;

      await _supabase.from('users').update({
        'fcm_token': token,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      print('✅ FCM token saved to database');
    } catch (e) {
      print('⚠️ Error saving FCM token: $e');
    }
  }

  /// Handle foreground messages (when app is open)
  void _handleForegroundMessage(RemoteMessage message) {
    print('📨 Foreground message received:');
    print('   Title: ${message.notification?.title}');
    print('   Body: ${message.notification?.body}');
    print('   Data: ${message.data}');

    // Show in-app notification or update UI
    // You can use a package like overlay_support to show notifications
  }

  /// Handle background message tap (when app is in background)
  void _handleBackgroundMessageTap(RemoteMessage message) {
    print('👆 Background notification tapped');
    _handleNotificationTap(message);
  }

  /// Handle notification tap and navigate appropriately
  void _handleNotificationTap(RemoteMessage message) {
    final data = message.data;
    final type = data['type'] as String?;
    final referenceId = data['reference_id'] as String?;

    print('🔗 Notification tap - Type: $type, RefID: $referenceId');

    // Navigation logic based on notification type
    // This would need to be integrated with your navigation system
    // For now, just log the action

    switch (type) {
      case 'rfq':
        print('→ Navigate to RFQ detail: $referenceId');
        break;
      case 'quote':
        print('→ Navigate to Quote detail: $referenceId');
        break;
      case 'po':
        print('→ Navigate to PO detail: $referenceId');
        break;
      case 'dc':
        print('→ Navigate to DC detail: $referenceId');
        break;
      case 'invoice':
        print('→ Navigate to Invoice detail: $referenceId');
        break;
      case 'payment':
        print('→ Navigate to Payment detail: $referenceId');
        break;
      case 'chat':
        print('→ Navigate to Chat: $referenceId');
        break;
      default:
        print('→ Unknown notification type: $type');
    }
  }

  /// Send notification to a specific user
  Future<void> sendNotification({
    required String userId,
    required String title,
    required String body,
    required String type,
    String? referenceId,
    Map<String, dynamic>? additionalData,
  }) async {
    try {
      print('📤 Sending notification to user: $userId');

      // Get user's FCM token
      final userResponse = await _supabase
          .from('users')
          .select('fcm_token')
          .eq('id', userId)
          .maybeSingle();

      final fcmToken = userResponse?['fcm_token'] as String?;

      if (fcmToken == null || fcmToken.isEmpty) {
        print('⚠️ User has no FCM token. Will save in-app notification only.');
      }

      // Centralized notification handling:
      // - Edge Function saves to DB (UPSERT with dedupe) using service role
      // - If token exists, it also sends the push notification via FCM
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
        print('⚠️ Cannot send push: no access token available');
        return;
      }

      final uri = Uri.parse('${SupabaseConfig.supabaseUrl}/functions/v1/send-fcm-notification');
      final res = await http.post(
        uri,
        headers: <String, String>{
          'Authorization': 'Bearer $accessToken',
          'apikey': SupabaseConfig.supabaseAnonKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'jwt': accessToken,
          // token is optional; Edge Function will skip push if missing
          'token': fcmToken,
          'title': title,
          'body': body,
          'userId': userId,
          'referenceId': referenceId,
          'referenceType': type,
          'data': {...?additionalData, 'type': type, 'reference_id': referenceId},
        }),
      );

      if (res.statusCode < 200 || res.statusCode >= 300) {
        print('❌ Edge Function HTTP error (${res.statusCode}): ${res.body}');
      } else {
        print('✅ Edge Function response: ${res.body}');
      }

    } catch (e) {
      print('❌ Error sending notification: $e');
    }
  }

  /// Mark notification as read
  Future<void> markAsRead(String notificationId) async {
    try {
      await _supabase.from('notifications').update({
        'is_read': true,
        'read_at': DateTime.now().toIso8601String(),
      }).eq('id', notificationId);

      print('✅ Notification marked as read');
    } catch (e) {
      print('❌ Error marking notification as read: $e');
    }
  }

  /// Mark all notifications as read for a user
  Future<void> markAllAsRead(String userId) async {
    try {
      await _supabase.from('notifications').update({
        'is_read': true,
        'read_at': DateTime.now().toIso8601String(),
      }).eq('user_id', userId).eq('is_read', false);

      print('✅ All notifications marked as read');
    } catch (e) {
      print('❌ Error marking all notifications as read: $e');
    }
  }

  /// Get notification badge count
  Future<int> getUnreadCount(String userId) async {
    try {
      final response = await _supabase
          .from('notifications')
          .select('id')
          .eq('user_id', userId)
          .eq('is_read', false);

      return (response as List).length;
    } catch (e) {
      print('❌ Error getting unread count: $e');
      return 0;
    }
  }
}

/// Background message handler (must be top-level function)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  print('📨 Background message received:');
  print('   Title: ${message.notification?.title}');
  print('   Body: ${message.notification?.body}');
  // Handle background message processing
}
