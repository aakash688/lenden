import 'dart:io' show Platform;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Firebase configuration and initialization
class FirebaseConfig {
  static bool _isInitialized = false;
  static bool _isWindows = false;

  /// Initialize Firebase
  static Future<void> initialize() async {
    try {
      // Check if running on Windows
      _isWindows = !kIsWeb && Platform.isWindows;
      
      if (_isWindows) {
        print('⚠️ Firebase FCM is not fully supported on Windows. Skipping Firebase initialization.');
        print('💡 Note: Real-time chat will still work via Supabase Realtime.');
        _isInitialized = false;
        return;
      }
      
      print('🔥 Initializing Firebase...');
      
      // Try to initialize Firebase with default options
      // If firebase_options.dart exists, it will be used automatically
      try {
        await Firebase.initializeApp();
        _isInitialized = true;
        print('✅ Firebase initialized successfully');
      } catch (e) {
        // If initialization fails (e.g., no firebase_options.dart), log but don't crash
        print('⚠️ Firebase initialization failed (this is OK for Windows): $e');
        print('💡 Real-time features will work via Supabase Realtime.');
        _isInitialized = false;
      }
    } catch (e) {
      print('⚠️ Firebase initialization error (non-critical): $e');
      print('💡 App will continue without Firebase. Real-time features use Supabase.');
      _isInitialized = false;
      // Don't rethrow - allow app to continue without Firebase
    }
  }
  
  /// Check if Firebase is available and initialized
  static bool get isAvailable => _isInitialized && !_isWindows;

  /// Get FCM device token
  static Future<String?> getDeviceToken() async {
    if (!isAvailable) {
      print('⚠️ Firebase not available on this platform');
      return null;
    }
    
    try {
      final fcmToken = await FirebaseMessaging.instance.getToken();
      print('📱 FCM Token: $fcmToken');
      return fcmToken;
    } catch (e) {
      print('❌ Error getting FCM token: $e');
      return null;
    }
  }

  /// Request notification permission
  static Future<void> requestPermission() async {
    if (!isAvailable) {
      print('⚠️ Firebase not available on this platform');
      return;
    }
    
    try {
      final messaging = FirebaseMessaging.instance;
      
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        print('✅ User granted notification permission');
      } else if (settings.authorizationStatus == AuthorizationStatus.provisional) {
        print('⚠️ User granted provisional permission');
      } else {
        print('❌ User declined notification permission');
      }
    } catch (e) {
      print('⚠️ Error requesting notification permission: $e');
    }
  }
}
