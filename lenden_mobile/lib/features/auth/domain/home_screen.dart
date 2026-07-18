import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../presentation/providers/auth_provider.dart';
import '../../../shared/models/user_model.dart';
import '../../chat/presentation/screens/chat_list_screen.dart';
import '../../chat/data/online_status_service.dart';
import '../../../core/config/supabase_config.dart';
import '../../orders/presentation/screens/orders_screen.dart';
import '../../invoices/presentation/screens/invoice_list_screen.dart';
import '../../payments/presentation/screens/payment_list_screen.dart';
import '../../profile/presentation/screens/profile_screen.dart';
import '../../catalog/presentation/screens/catalog_list_screen.dart';
import '../../collection/presentation/screens/collection_screen.dart';
import '../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../chat/domain/services/collection_reminder_service.dart';

/// Home screen - main app entry point after authentication
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  late OnlineStatusService _onlineStatusService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _onlineStatusService = OnlineStatusService(SupabaseConfig.client);
    
    // Set user as online when app opens
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final currentUser = ref.read(authStateProvider).user;
      if (currentUser != null) {
        _onlineStatusService.setOnline(userId: currentUser.id);
        if (currentUser.isVendor) {
          try {
            await CollectionReminderService.maybeSendUnscheduledReminders(
              vendorId: currentUser.id,
            );
          } catch (_) {
            // Table may not exist until migration; ignore.
          }
        }
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser != null) {
      _onlineStatusService.setOffline(userId: currentUser.id);
    }
    _onlineStatusService.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) return; // Don't do anything if not logged in
    
    switch (state) {
      case AppLifecycleState.resumed:
        // App came to foreground - set online
        _onlineStatusService.setOnline(userId: currentUser.id);
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        // App went to background - set offline
        _onlineStatusService.setOffline(userId: currentUser.id);
        break;
      case AppLifecycleState.hidden:
        break;
    }
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }
  
  // Get screens based on user role
  List<Widget> _getScreensForRole(UserRole role) {
    if (role == UserRole.vendor) {
      // Vendors see: Dashboard, Chats, Catalog, Orders, Invoices, Payments, Profile (7 tabs)
      return [
        const DashboardScreen(),
        const ChatListScreen(),
        const CatalogListScreen(),  // Catalog for vendors to manage products
        const OrdersScreen(),       // Orders for vendors to see quotes/RFQs
        const InvoiceListScreen(),
        const PaymentListScreen(),
        const ProfileScreen(),
      ];
    } else {
      // Buyers see: Chats, Orders, Invoices, Payments, Profile (5 tabs)
      return [
        const ChatListScreen(),
        const OrdersScreen(),       // Orders for buyers
        const InvoiceListScreen(),
        const PaymentListScreen(),
        const ProfileScreen(),
      ];
    }
  }
  
  // Get navigation items based on user role
  List<BottomNavigationBarItem> _getNavigationItems(UserRole role) {
    if (role == UserRole.vendor) {
      return const [
        BottomNavigationBarItem(
          icon: Icon(Icons.dashboard),
          label: 'Dashboard',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.chat),
          label: 'Chats',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.inventory),
          label: 'Catalog',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.shopping_cart),
          label: 'Orders',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.receipt),
          label: 'Invoices',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.payment),
          label: 'Payments',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.person),
          label: 'Profile',
        ),
      ];
    } else {
      return const [
        BottomNavigationBarItem(
          icon: Icon(Icons.chat),
          label: 'Chats',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.shopping_cart),
          label: 'Orders',  // Orders for buyers
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.receipt),
          label: 'Invoices',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.payment),
          label: 'Payments',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.person),
          label: 'Profile',
        ),
      ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    
    // If user is null, ProfileGuard should redirect to login
    // This check is just a safety fallback
    if (authState.user == null) {
      // Trigger a rebuild to let ProfileGuard handle the redirect
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // ProfileGuard will handle the navigation
      });
      
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    // CALL FEATURES REMOVED - Voice and video calls have been removed from the app

    final userRole = authState.user!.role;
    final screens = _getScreensForRole(userRole);
    final navItems = _getNavigationItems(userRole);

    return Scaffold(
      drawer: userRole == UserRole.vendor
          ? Drawer(
              child: SafeArea(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    const DrawerHeader(
                      decoration: BoxDecoration(color: Colors.green),
                      child: Text(
                        'LenDen',
                        style: TextStyle(color: Colors.white, fontSize: 22),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.savings_outlined),
                      title: const Text('Collection'),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const CollectionScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: IndexedStack(
        index: _selectedIndex,
        children: screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        selectedItemColor: Colors.green,
        unselectedItemColor: Colors.grey,
        items: navItems,
      ),
    );
  }
}
