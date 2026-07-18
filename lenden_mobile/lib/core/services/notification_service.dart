import 'package:firebase_messaging/firebase_messaging.dart';
import '../config/firebase_config.dart';

/// Background message handler
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  print('📩 Background message: ${message.messageId}');
  print('Title: ${message.notification?.title}');
  print('Body: ${message.notification?.body}');
}

/// Notification service for handling Firebase Cloud Messaging
class NotificationService {
  static FirebaseMessaging? _messaging;
  
  /// Get FirebaseMessaging instance (lazy initialization)
  static FirebaseMessaging? get _messagingInstance {
    if (!FirebaseConfig.isAvailable) {
      return null;
    }
    _messaging ??= FirebaseMessaging.instance;
    return _messaging;
  }

  /// Initialize notification service
  static Future<void> initialize() async {
    try {
      print('🔔 Initializing Notification Service...');
      
      // Check if Firebase is available (not on Windows)
      if (!FirebaseConfig.isAvailable || _messagingInstance == null) {
        print('⚠️ FCM not available on this platform (Windows). Real-time features use Supabase.');
        return;
      }
      
      try {
        // Request permission
        await _requestPermission();

        // Get device token
        final token = await _messagingInstance!.getToken();
        print('📱 Device FCM Token: $token');

        // Handle foreground messages
        FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

        // Handle background message taps
        FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageTap);

        // Check if app was opened from terminated state
        final initialMessage = await _messagingInstance!.getInitialMessage();
        if (initialMessage != null) {
          _handleMessageTap(initialMessage);
        }

        // Set background message handler
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
        
        print('✅ Notification Service initialized successfully');
      } catch (e) {
        // Firebase might not be available (e.g., on Windows)
        print('⚠️ FCM not available on this platform (this is OK): $e');
        print('💡 Real-time notifications will work via Supabase Realtime.');
      }
    } catch (e) {
      print('⚠️ Error initializing Notification Service (non-critical): $e');
      print('💡 App will continue without push notifications. Real-time features use Supabase.');
    }
  }

  /// Request notification permission
  static Future<void> _requestPermission() async {
    if (_messagingInstance == null) {
      print('⚠️ FirebaseMessaging not available');
      return;
    }
    
    try {
      final settings = await _messagingInstance!.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      print('📋 Notification permission: ${settings.authorizationStatus}');
    } catch (e) {
      print('⚠️ Error requesting notification permission: $e');
      rethrow;
    }
  }

  /// Handle foreground message
  static void _handleForegroundMessage(RemoteMessage message) {
    print('📨 Foreground message received');
    print('Title: ${message.notification?.title}');
    print('Body: ${message.notification?.body}');
    print('Data: ${message.data}');

    // TODO: Show in-app notification or update UI
    // Can be implemented with a local notification package or custom UI
  }

  /// Handle message tap (when user taps notification)
  static void _handleMessageTap(RemoteMessage message) {
    print('👆 Notification tapped');
    print('Data: ${message.data}');

    // TODO: Navigate to specific screen based on message data
    // Example: Navigate to chat screen if it's a chat notification
    // Example: Navigate to order detail if it's an order notification
  }

  /// Get current device token
  static Future<String?> getDeviceToken() async {
    final messaging = _messagingInstance;
    if (messaging == null) {
      print('⚠️ FirebaseMessaging not available');
      return null;
    }
    return await messaging.getToken();
  }

  /// Subscribe to a topic
  static Future<void> subscribeToTopic(String topic) async {
    final messaging = _messagingInstance;
    if (messaging == null) {
      print('⚠️ FirebaseMessaging not available');
      return;
    }
    await messaging.subscribeToTopic(topic);
    print('✅ Subscribed to topic: $topic');
  }

  /// Unsubscribe from a topic
  static Future<void> unsubscribeFromTopic(String topic) async {
    final messaging = _messagingInstance;
    if (messaging == null) {
      print('⚠️ FirebaseMessaging not available');
      return;
    }
    await messaging.unsubscribeFromTopic(topic);
    print('✅ Unsubscribed from topic: $topic');
  }
}
