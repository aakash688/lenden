import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'core/config/supabase_config.dart';
import 'core/config/firebase_config.dart';
import 'features/notifications/data/enhanced_notification_service.dart';
import 'features/auth/domain/home_screen.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/chat/data/online_status_service.dart';
import 'shared/guards/profile_guard.dart';
import 'features/chat/presentation/screens/chat_screen.dart';
import 'features/chat/presentation/screens/browse_catalog_screen.dart';
import 'features/catalog/presentation/screens/low_stock_screen.dart';
import 'features/dashboard/presentation/screens/dashboard_screen.dart';
import 'features/orders/presentation/screens/create_rfq_screen.dart';
import 'features/orders/presentation/screens/simple_rfq_screen.dart';
import 'features/notifications/presentation/screens/notifications_screen.dart';
import 'features/catalog/presentation/screens/bulk_item_upload_screen.dart';
import 'features/reports/presentation/screens/reports_screen.dart';

// Global services
// NOTE: Notifications are initialized after auth inside `AuthStateNotifier`.
// Initializing here (before session exists) can save FCM token against the wrong user id.

// Global navigator key for navigation from anywhere (e.g., notification taps)
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  print('🚀 Starting LenDen App...');
  
  // Initialize Firebase
  await FirebaseConfig.initialize();
  print('✅ Firebase initialized');
  
  // Register background message handler BEFORE initializing anything else
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  print('✅ Background message handler registered');
  
  // Initialize Supabase
  await SupabaseConfig.initialize();
  print('✅ Supabase initialized');
  
  // Initialize Online Status Service
  try {
    // Create service (will be set online after user logs in)
    OnlineStatusService(supabase);
    print('✅ Online Status Service created');
  } catch (e) {
    print('⚠️ Online status service initialization failed: $e');
  }
  
  print('🎉 All services initialized - launching app');
  
  runApp(
    const ProviderScope(
      child: LenDenApp(),
    ),
  );
}

class LenDenApp extends ConsumerWidget {
  const LenDenApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      navigatorKey: navigatorKey, // Add global navigator key
      title: 'LenDen',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.green,
          primary: Colors.green,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          filled: true,
          fillColor: Colors.grey[50],
        ),
      ),
      home: const AuthGate(),
      routes: {
        '/chat-detail': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;
          if (args == null) {
            // Fallback if no arguments provided
            return const Scaffold(
              body: Center(
                child: Text('Invalid chat parameters'),
              ),
            );
          }
          return ChatScreen(
            chatId: args['chatId'] as String,
            contactName: args['contactName'] as String? ?? 'Unknown',
            contactPhotoUrl: args['contactPhotoUrl'] as String?,
          );
        },
        '/browse-catalog': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;
          if (args == null) {
            // Fallback if no arguments provided
            return const Scaffold(
              body: Center(
                child: Text('Invalid catalog parameters'),
              ),
            );
          }
          return BrowseCatalogScreen(
            vendorId: args['vendorId'] as String,
            chatId: args['chatId'] as String,
            vendorName: args['vendorName'] as String? ?? 'Vendor',
          );
        },
        '/create-rfq': (context) => const CreateRfqScreen(),
        '/simple-rfq': (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map<String, dynamic>?;
          if (args == null) {
            return const Scaffold(
              body: Center(
                child: Text('Invalid RFQ parameters'),
              ),
            );
          }
          return SimpleRfqScreen(
            vendorId: args['vendorId'] as String,
            vendorName: args['vendorName'] as String? ?? 'Vendor',
            chatId: args['chatId'] as String?,
          );
        },
        '/low-stock': (context) => const LowStockScreen(),
        '/dashboard': (context) => const DashboardScreen(),
        '/notifications': (context) => const NotificationsScreen(),
        '/bulk-upload': (context) => const BulkItemUploadScreen(),
        '/reports': (context) => const ReportsScreen(),
      },
    );
  }
}

/// Auth gate to determine initial route based on auth status
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    print(
        '🔄 AuthGate: isAuth=${authState.isAuthenticated}, user=${authState.user?.displayName ?? 'null'}');

    // Use ProfileGuard to handle authentication AND profile completion checks
    return ProfileGuard(
      child: const HomeScreen(),
    );
  }
}
