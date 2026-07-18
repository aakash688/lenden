import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../main.dart'; // For navigatorKey
import '../../chat/data/chat_repository.dart';

/// Enhanced Notification Service with full FCM + Local Notifications support
class EnhancedNotificationService {
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  /// If the user is currently viewing a specific chat, we suppress notifications
  /// for that same chat to avoid spamming (WhatsApp-style behavior).
  static String? _activeChatId;

  /// In-memory aggregation for chat notifications so we update a single
  /// notification per chat instead of creating unlimited notifications.
  static final Map<String, List<String>> _chatLines = {};
  static final Map<String, int> _chatCounts = {};
  
  final FirebaseMessaging _messaging;
  final SupabaseClient _supabase;
  String? _currentUserId; // Store the current user ID

  EnhancedNotificationService(this._supabase) : _messaging = FirebaseMessaging.instance;

  /// Call when user opens a chat screen.
  static void setActiveChatId(String? chatId) {
    _activeChatId = chatId;
    if (chatId != null) {
      // Clear any accumulated notification lines for this chat so next time
      // notifications start fresh.
      _chatLines.remove(chatId);
      _chatCounts.remove(chatId);
    }
  }

  /// Initialize all notification components (with explicit userId)
  Future<void> initialize({String? userId}) async {
    try {
      print('🔔 Initializing Enhanced Notification Service...');
      
      // Store userId if provided
      if (userId != null) {
        _currentUserId = userId;
        print('📝 User ID set: $userId');
      }

      // 1. Request notification permissions
      await _requestPermissions();

      // 2. Configure local notifications
      await _configureLocalNotifications();

      // 3. Get and save FCM token
      final token = await _messaging.getToken();
      if (token != null) {
        print('✅ FCM Token: $token');
        await _saveFCMToken(token, userId: userId);
      }

      // 4. Listen for token refresh
      _messaging.onTokenRefresh.listen((token) => _saveFCMToken(token, userId: userId));

      // 5. Handle foreground messages
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

      // 6. Handle background message tap
      FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

      // 7. Check if app was opened from terminated state
      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) {
        print('📬 App opened from notification');
        _handleNotificationTap(initialMessage);
      }

      print('✅ Enhanced Notification Service initialized');
    } catch (e) {
      print('❌ Error initializing notification service: $e');
    }
  }

  /// Request notification permissions
  Future<void> _requestPermissions() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      print('✅ Notification permission granted');
    } else {
      print('⚠️ Notification permission denied');
    }
  }

  /// Configure local notifications with channels
  Future<void> _configureLocalNotifications() async {
    // Android initialization
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');

    // iOS initialization
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    // Combined initialization
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    // Create Android notification channels
    await _createNotificationChannels();

    print('✅ Local notifications configured');
  }

  /// Create notification channels for different message types
  Future<void> _createNotificationChannels() async {
    if (!Platform.isAndroid) return;

    // Messages channel (high importance)
    // Note: Using default system sound (no custom sound resource needed)
    const messagesChannel = AndroidNotificationChannel(
      'lenden_messages',
      'Messages',
      description: 'New message notifications',
      importance: Importance.high,
      enableVibration: true,
      enableLights: true,
      ledColor: Color(0xFF00FF00),
    );

    // Transactions channel (high importance)
    const transactionsChannel = AndroidNotificationChannel(
      'lenden_transactions',
      'Transactions',
      description: 'RFQ, Quote, PO, Invoice notifications',
      importance: Importance.high,
      enableVibration: true,
    );

    // General channel (default importance)
    const generalChannel = AndroidNotificationChannel(
      'lenden_general',
      'General',
      description: 'General app notifications',
      importance: Importance.defaultImportance,
    );

    const inventoryChannel = AndroidNotificationChannel(
      'lenden_inventory',
      'Inventory',
      description: 'Low stock and out of stock alerts',
      importance: Importance.high,
      enableVibration: true,
    );

    final plugin = _localNotifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    if (plugin != null) {
      await plugin.createNotificationChannel(messagesChannel);
      await plugin.createNotificationChannel(transactionsChannel);
      await plugin.createNotificationChannel(generalChannel);
      await plugin.createNotificationChannel(inventoryChannel);
      print('✅ Notification channels created');
    }
  }

  /// Local alert when inventory crosses your threshold or goes out of stock.
  /// Call from repositories after stock changes (e.g. [StockRepository]).
  static Future<void> showInventoryStockAlert({
    required String title,
    required String body,
  }) async {
    try {
      if (Platform.isAndroid) {
        final plugin = _localNotifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await plugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            'lenden_inventory',
            'Inventory',
            description: 'Low stock and out of stock alerts',
            importance: Importance.high,
            enableVibration: true,
          ),
        );
      }

      final android = AndroidNotificationDetails(
        'lenden_inventory',
        'Inventory',
        channelDescription: 'Low stock and out of stock alerts',
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
          summaryText: 'LenDen',
        ),
      );

      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      final details = NotificationDetails(
        android: android,
        iOS: iosDetails,
      );

      await _localNotifications.show(
        title.hashCode & 0x7fffffff,
        title,
        body,
        details,
      );
    } catch (e) {
      print('⚠️ Error showing inventory notification: $e');
    }
  }

  /// Save FCM token to database (with explicit userId)
  Future<void> _saveFCMToken(String token, {String? userId}) async {
    try {
      // Use provided userId, stored userId, or try Supabase auth
      final uid = userId ?? _currentUserId ?? _supabase.auth.currentUser?.id;
      
      if (uid == null) {
        print('⚠️ Cannot save FCM token: No user ID');
        return;
      }

      print('🔄 Saving FCM token to database for user $uid...');
      
      await _supabase.from('users').update({
        'fcm_token': token,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', uid);

      print('✅ FCM token saved to database: ${token.substring(0, 20)}...');
    } catch (e) {
      print('⚠️ Error saving FCM token: $e');
    }
  }

  /// Handle foreground messages (app is open)
  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    print('📨 Foreground message received: ${message.notification?.title}');

    // Suppress notifications for the currently open chat (professional behavior).
    final data = message.data;
    final type = data['type'] as String?;
    final chatId = data['chatId'] as String?;
    if ((type == 'chat' ||
            type == 'message' ||
            ['rfq', 'quote', 'po', 'dc', 'invoice', 'payment', 'status_update']
                .contains(type)) &&
        chatId != null &&
        _activeChatId != null &&
        chatId == _activeChatId) {
      print('🔕 Suppressing notification (chat currently open): $chatId');
      return;
    }

    // If the receiver app is open, mark message as DELIVERED as soon as we receive
    // the push (even if user isn't inside the chat). This enables ✓✓ quickly.
    final messageId = data['messageId'] as String?;
    final senderId = data['senderId'] as String?;
    if (messageId != null &&
        senderId != null &&
        _currentUserId != null &&
        senderId != _currentUserId &&
        (type == 'chat' || type == 'message')) {
      try {
        final chatRepo = ChatRepository(_supabase);
        await chatRepo.markMessageAsDelivered(
          messageId,
          currentUserId: _currentUserId,
        );
        print('✅ Marked delivered from FCM foreground: $messageId');
      } catch (e) {
        print('⚠️ Failed to mark delivered from FCM: $e');
      }
    }

    // Show local notification even when app is open
    await _showLocalNotification(
      title: message.notification?.title ?? 'New Notification',
      body: message.notification?.body ?? '',
      payload: message.data,
    );
  }

  /// Show local notification
  Future<void> _showLocalNotification({
    required String title,
    required String body,
    required Map<String, dynamic> payload,
  }) async {
    final type = payload['type'] as String? ?? 'general';
    final chatId = payload['chatId'] as String?;
    
    // Determine channel based on type
    String channelId;
    if (type == 'chat' || type == 'message') {
      channelId = 'lenden_messages';
    } else if (['rfq', 'quote', 'po', 'dc', 'invoice', 'payment'].contains(type)) {
      channelId = 'lenden_transactions';
    } else {
      channelId = 'lenden_general';
    }

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelId == 'lenden_messages' ? 'Messages' : 
        channelId == 'lenden_transactions' ? 'Transactions' : 'General',
      channelDescription: 'Notifications',
      importance: Importance.high,
      priority: Priority.high,
      // Use default system sound instead of custom resource
      playSound: true,
      enableVibration: true,
      // If this is a chat notification, update a single notification per chat.
      // Otherwise fall back to a single big text.
      styleInformation: (channelId == 'lenden_messages' && chatId != null)
          ? InboxStyleInformation(
              _accumulateChatLines(chatId, body),
              contentTitle: title,
              summaryText: _chatCounts[chatId] != null && _chatCounts[chatId]! > 1
                  ? '${_chatCounts[chatId]} new messages'
                  : 'LenDen',
            )
          : BigTextStyleInformation(
              body,
              contentTitle: title,
              summaryText: 'LenDen',
            ),
      // Update same notification instead of creating unlimited ones
      groupKey: (channelId == 'lenden_messages' && chatId != null)
          ? 'chat_$chatId'
          : null,
      onlyAlertOnce: (channelId == 'lenden_messages' && chatId != null)
          ? ((_chatCounts[chatId] ?? 0) > 1)
          : false,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'notification.wav',
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final notificationId = (channelId == 'lenden_messages' && chatId != null)
        // Stable ID so subsequent messages update the same notification
        ? (chatId.hashCode & 0x7fffffff)
        : (DateTime.now().millisecondsSinceEpoch ~/ 1000);

    await _localNotifications.show(
      notificationId,
      title,
      body,
      details,
      payload: _encodePayload(payload),
    );

    print('✅ Local notification shown: $title');
  }

  /// Keep last few message lines per chat and increment count.
  static List<String> _accumulateChatLines(String chatId, String newLine) {
    final lines = _chatLines.putIfAbsent(chatId, () => <String>[]);
    lines.add(newLine);
    // Keep last 5 lines
    while (lines.length > 5) {
      lines.removeAt(0);
    }
    _chatCounts[chatId] = (_chatCounts[chatId] ?? 0) + 1;
    return List<String>.from(lines);
  }

  /// Handle notification tap (FCM remote message)
  void _handleNotificationTap(RemoteMessage message) async {
    final data = message.data;
    final type = data['type'] as String?;
    final chatId = data['chatId'] as String?;
    final senderId = data['senderId'] as String?;

    print('👆 Notification tapped - Type: $type, ChatId: $chatId');

    // Handle vendor approval notifications
    if (type == 'vendor_approved') {
      print('🏪 Vendor approval notification tapped - navigating to vendor setup');
      await _navigateToVendorSetup();
      return;
    }

    // Handle role change notifications
    if (type == 'role_change' || type == 'status_change') {
      print('👤 Role/Status change notification tapped - navigating to home');
      await _navigateToHome();
      return;
    }

    final openChatTypes = <String>{
      'chat',
      'message',
      'rfq',
      'quote',
      'po',
      'dc',
      'invoice',
      'payment',
      'status_update',
    };

    if (chatId != null && type != null && openChatTypes.contains(type)) {
      await _navigateToChat(chatId, senderId);
    } else {
      print('⚠️ Unknown notification type or missing chatId');
    }
  }

  /// Handle local notification tap
  void _onNotificationTap(NotificationResponse response) async {
    final payload = _decodePayload(response.payload);
    if (payload != null) {
      final type = payload['type'] as String?;
      final chatId = payload['chatId'] as String?;
      final senderId = payload['senderId'] as String?;

      print('👆 Local notification tapped - Type: $type, ChatId: $chatId');

      // Handle vendor approval notifications
      if (type == 'vendor_approved') {
        print('🏪 Vendor approval notification tapped - navigating to vendor setup');
        await _navigateToVendorSetup();
        return;
      }

      // Handle role change notifications
      if (type == 'role_change' || type == 'status_change') {
        print('👤 Role/Status change notification tapped - navigating to home');
        await _navigateToHome();
        return;
      }

      final openChatTypes = <String>{
        'chat',
        'message',
        'rfq',
        'quote',
        'po',
        'dc',
        'invoice',
        'payment',
        'status_update',
      };

      if (chatId != null && type != null && openChatTypes.contains(type)) {
        await _navigateToChat(chatId, senderId);
      }
    }
  }

  /// Navigate to chat screen
  Future<void> _navigateToChat(String chatId, String? senderId) async {
    try {
      print('🔗 Navigating to chat: $chatId');

      // Get current user ID
      final currentUserId = _currentUserId ?? _supabase.auth.currentUser?.id;
      if (currentUserId == null) {
        print('⚠️ Cannot navigate: No current user ID');
        return;
      }

      // Get chat info to find contact
      final chatResponse = await _supabase
          .from('chats')
          .select('user_id, contact_id')
          .eq('id', chatId)
          .single();

      final chatUserId = chatResponse['user_id'] as String;
      final contactId = chatResponse['contact_id'] as String;

      // Determine which user is the contact (the one we're chatting with)
      final otherUserId = chatUserId == currentUserId ? contactId : chatUserId;

      // Get contact info
      final contactResponse = await _supabase
          .from('users')
          .select('business_name, owner_name, phone, profile_photo_url, role')
          .eq('id', otherUserId)
          .single();

      final contactName = contactResponse['business_name'] as String? ??
          contactResponse['owner_name'] as String? ??
          contactResponse['phone'] as String? ??
          'Unknown';
      final contactPhotoUrl = contactResponse['profile_photo_url'] as String?;

      print('✅ Contact info: $contactName (ID: $otherUserId)');

      // Navigate using global navigator key
      // Wait a bit to ensure app is fully initialized (especially for terminated state)
      await Future.delayed(const Duration(milliseconds: 500));
      
      // Use currentState instead of currentContext to avoid deactivated widget errors
      final navigator = navigatorKey.currentState;
      if (navigator != null) {
        navigator.pushNamed(
          '/chat-detail',
          arguments: {
            'chatId': chatId,
            'contactName': contactName,
            'contactPhotoUrl': contactPhotoUrl,
          },
        );
        print('✅ Navigated to chat screen');
      } else {
        print('⚠️ Navigator state not available yet - will retry');
        // Retry after a longer delay
        Future.delayed(const Duration(seconds: 1), () {
          final retryNavigator = navigatorKey.currentState;
          if (retryNavigator != null) {
            retryNavigator.pushNamed(
              '/chat-detail',
              arguments: {
                'chatId': chatId,
                'contactName': contactName,
                'contactPhotoUrl': contactPhotoUrl,
              },
            );
            print('✅ Navigated to chat screen (retry)');
          } else {
            print('⚠️ Navigator still not available after retry');
          }
        });
      }
    } catch (e) {
      print('❌ Error navigating to chat: $e');
    }
  }

  /// Navigate to vendor profile setup screen
  Future<void> _navigateToVendorSetup() async {
    try {
      print('🔗 Navigating to vendor profile setup');

      // Wait a bit to ensure app is fully initialized
      await Future.delayed(const Duration(milliseconds: 500));
      
      final navigator = navigatorKey.currentState;
      if (navigator != null) {
        // Navigate to home (which will trigger ProfileGuard to show vendor setup)
        navigator.pushNamedAndRemoveUntil('/', (route) => false);
        print('✅ Navigated to vendor setup (via ProfileGuard)');
      } else {
        print('⚠️ Navigator state not available for vendor setup');
      }
    } catch (e) {
      print('❌ Error navigating to vendor setup: $e');
    }
  }

  /// Navigate to home screen
  Future<void> _navigateToHome() async {
    try {
      print('🔗 Navigating to home');

      // Wait a bit to ensure app is fully initialized
      await Future.delayed(const Duration(milliseconds: 500));
      
      final navigator = navigatorKey.currentState;
      if (navigator != null) {
        // Navigate to home and clear stack
        navigator.pushNamedAndRemoveUntil('/', (route) => false);
        print('✅ Navigated to home');
      } else {
        print('⚠️ Navigator state not available for home');
      }
    } catch (e) {
      print('❌ Error navigating to home: $e');
    }
  }

  /// Encode payload to string
  String _encodePayload(Map<String, dynamic> payload) {
    return payload.entries.map((e) => '${e.key}:${e.value}').join('|');
  }

  /// Decode payload from string
  Map<String, dynamic>? _decodePayload(String? payload) {
    if (payload == null) return null;
    try {
      final map = <String, dynamic>{};
      for (final entry in payload.split('|')) {
        final parts = entry.split(':');
        if (parts.length == 2) {
          map[parts[0]] = parts[1];
        }
      }
      return map;
    } catch (e) {
      return null;
    }
  }
}

/// Background message handler (top-level function required)
/// This runs in a separate isolate when app is terminated or in background
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  print('📬 Background message received (app terminated/background)');
  print('   Title: ${message.notification?.title}');
  print('   Body: ${message.notification?.body}');
  print('   Data: ${message.data}');
  
  // Initialize Supabase in background isolate
  try {
    // Note: Supabase should already be initialized, but we ensure it's available
    // The background handler runs in a separate isolate, so we need to ensure
    // Supabase is accessible. Since we're using Supabase Flutter, it should
    // handle this automatically, but we'll initialize local notifications.
    
    // Initialize local notifications plugin for background
    final FlutterLocalNotificationsPlugin localNotifications = 
        FlutterLocalNotificationsPlugin();
    
    // Android initialization
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );
    
    await localNotifications.initialize(initSettings);
    
    // Show local notification
    final title = message.notification?.title ?? 'New Message';
    final body = message.notification?.body ?? '';
    final data = message.data;
    final type = data['type'] as String? ?? 'general';
    
    // Determine channel
    String channelId;
    if (type == 'chat' || type == 'message') {
      channelId = 'lenden_messages';
    } else if (['rfq', 'quote', 'po', 'dc', 'invoice', 'payment'].contains(type)) {
      channelId = 'lenden_transactions';
    } else {
      channelId = 'lenden_general';
    }
    
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelId == 'lenden_messages' ? 'Messages' : 
        channelId == 'lenden_transactions' ? 'Transactions' : 'General',
      channelDescription: 'Notifications',
      importance: Importance.high,
      priority: Priority.high,
      // Use default system sound instead of custom resource
      playSound: true,
      enableVibration: true,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
        summaryText: 'LenDen',
      ),
    );
    
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'notification.wav',
    );
    
    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );
    
    // Encode payload for local notification
    String? payload;
    if (data.isNotEmpty) {
      payload = data.entries.map((e) => '${e.key}:${e.value}').join('|');
    }
    
    await localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
      payload: payload,
    );
    
    print('✅ Background notification shown: $title');
  } catch (e) {
    print('❌ Error in background message handler: $e');
    // Even if notification fails, FCM will show a default notification
  }
}
