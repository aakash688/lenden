import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../core/services/local_storage_service.dart';
import '../../../../shared/models/user_model.dart';
import '../../data/auth_repository.dart';
import '../../data/google_auth_service.dart';
import '../../../chat/data/online_status_service.dart';
import '../../../notifications/data/enhanced_notification_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Auth repository provider
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(supabase);
});

/// Google Auth Service provider
final googleAuthServiceProvider = Provider<GoogleAuthService>((ref) {
  return GoogleAuthService(supabase);
});

/// Current user provider
final currentUserProvider = StreamProvider<UserModel?>((ref) async* {
  final authRepo = ref.watch(authRepositoryProvider);

  // Listen to auth state changes
  await for (final authState in authRepo.authStateChanges) {
    if (authState.session == null) {
      yield null;
    } else {
      final user = await authRepo.getCurrentUser();
      yield user;
    }
  }
});

/// Auth state provider
final authStateProvider = StateNotifierProvider<AuthStateNotifier, AuthState>((ref) {
  final authRepo = ref.watch(authRepositoryProvider);
  final googleAuthService = ref.watch(googleAuthServiceProvider);
  return AuthStateNotifier(authRepo, googleAuthService);
});

/// Auth state class
class AuthState {
  final bool isLoading;
  final bool isAuthenticated;
  final UserModel? user;
  final String? error;

  AuthState({
    this.isLoading = false,
    this.isAuthenticated = false,
    this.user,
    this.error,
  });

  AuthState copyWith({
    bool? isLoading,
    bool? isAuthenticated,
    UserModel? user,
    String? error,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      user: user ?? this.user,
      error: error,
    );
  }
}

/// Auth state notifier
class AuthStateNotifier extends StateNotifier<AuthState> {
  final AuthRepository _authRepo;
  final GoogleAuthService _googleAuthService;
  OnlineStatusService? _onlineStatusService;
  EnhancedNotificationService? _notificationService;
  RealtimeChannel? _userUpdatesChannel;

  AuthStateNotifier(this._authRepo, this._googleAuthService) : super(AuthState()) {
    _onlineStatusService = OnlineStatusService(supabase);
    _notificationService = EnhancedNotificationService(supabase);
    _checkAuthStatus();
  }

  /// Check initial auth status
  Future<void> _checkAuthStatus() async {
    print('\n🔍 Checking initial auth status...');
    
    // Set loading state
    state = state.copyWith(isLoading: true);
    
    try {
      // Add a small delay to prevent race conditions
      await Future.delayed(const Duration(milliseconds: 100));
      
      // First, try to get user from Supabase Auth session
      var user = await _authRepo.getCurrentUser();
      
      // IMPORTANT:
      // Do NOT "restore" authenticated state from local storage without a valid Supabase session.
      // If we do, DB requests run as `anon` and RLS blocks critical tables (e.g. chats/chat_messages),
      // causing exactly the 42501 Unauthorized errors you reported.
      if (user == null) {
        print('⚠️ No Supabase session found - treating as logged out');
        await LocalStorageService.clearAll();
      }
      
      if (user != null) {
        print('✅ User loaded from session: ${user.displayName} (${user.role.value})');
        print('   Setting authenticated state...');
        
        // ✅ CRITICAL: Ensure app_user_id is in JWT metadata (for RLS to work)
        final authUser = _authRepo.currentAuthUser;
        final appUserId = authUser?.userMetadata?['app_user_id'] as String?;
        if (appUserId == null || appUserId != user.id) {
          print('⚠️ app_user_id missing or mismatched in JWT, updating...');
          try {
            await supabase.auth.updateUser(
              UserAttributes(
                data: {'app_user_id': user.id},
              ),
            );
            await supabase.auth.refreshSession();
            print('✅ JWT metadata updated + session refreshed with app_user_id: ${user.id}');
          } catch (e) {
            print('❌ Failed to update JWT metadata: $e');
          }
        } else {
          print('✅ app_user_id already in JWT: $appUserId');
        }
        
        // Save to local storage for persistence
        if (user.email != null) {
          await LocalStorageService.saveUserEmail(user.email!);
        }
        await LocalStorageService.saveUserId(user.id);
        await LocalStorageService.saveAuthState(true);
        
        state = state.copyWith(
          isAuthenticated: true,
          user: user,
          isLoading: false,
        );
        print('✅ Auth state updated - isAuthenticated: true');
        
        // Set user online and initialize notifications
        await _initializeUserServices();
        
        return;
      }
      
      // No user found
      print('⚠️ No authenticated user found - showing login screen');
      await LocalStorageService.clearAll();
      state = state.copyWith(
        isAuthenticated: false,
        isLoading: false,
      );
      
    } catch (e) {
      print('❌ Error checking auth status: $e');
      state = state.copyWith(
        isAuthenticated: false,
        isLoading: false,
        error: e.toString(),
      );
    }
  }
  
  /// Initialize user services after login
  Future<void> _initializeUserServices() async {
    final userId = state.user?.id;
    
    if (userId == null) {
      print('⚠️ Cannot initialize services: No user in state');
      return;
    }
    
    print('🔄 Initializing services for user: $userId');
    
    // Set user online
    try {
      print('🔄 Setting user online...');
      await _onlineStatusService?.setOnline(userId: userId);
      print('✅ Online status service initialized');
    } catch (e) {
      print('❌ Error setting user online: $e');
      print('Stack trace: ${StackTrace.current}');
    }
    
    // Initialize notifications and save FCM token
    try {
      print('🔄 Initializing notifications...');
      await _notificationService?.initialize(userId: userId);
      print('✅ Notification service fully initialized');
    } catch (e) {
      print('❌ Error initializing notifications: $e');
      print('Stack trace: ${StackTrace.current}');
    }

    // Subscribe to user row changes so role upgrades reflect instantly.
    _subscribeToUserUpdates(userId);
  }

  void _subscribeToUserUpdates(String userId) {
    try {
      _userUpdatesChannel?.unsubscribe();
      _userUpdatesChannel = supabase
          .channel('user_updates_$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'users',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'id',
              value: userId,
            ),
            callback: (payload) async {
              print('🔄 User row updated, refreshing local auth user state...');
              try {
                final fresh = await supabase
                    .from('users')
                    .select()
                    .eq('id', userId)
                    .maybeSingle();
                if (fresh != null) {
                  state = state.copyWith(user: UserModel.fromJson(fresh));
                  print('✅ Auth user state refreshed from realtime update');
                }
              } catch (e) {
                print('⚠️ Failed to refresh user after realtime update: $e');
              }
            },
          )
          .subscribe();
    } catch (e) {
      print('⚠️ Failed to subscribe to user updates: $e');
    }
  }
  
  /// Set user directly
  void setUser(UserModel user) {
    print('✅ Setting user: ${user.displayName}');
    state = state.copyWith(
      isAuthenticated: true,
      user: user,
    );
  }

  /// Update profile
  Future<bool> updateProfile(Map<String, dynamic> updates) async {
    if (state.user == null) return false;

    state = state.copyWith(isLoading: true, error: null);

    try {
      final updatedUser = await _authRepo.updateProfile(state.user!.id, updates);
      state = state.copyWith(
        isLoading: false,
        user: updatedUser,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Sign in with Google
  Future<Map<String, dynamic>> signInWithGoogle() async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final result = await _googleAuthService.signInWithGoogle();
      
      if (result['success'] == true) {
        final userData = result['user'] as Map<String, dynamic>;
        final user = UserModel.fromJson(userData);

        // Save to local storage for persistence
        if (user.email != null) {
          await LocalStorageService.saveUserEmail(user.email!);
        }
        await LocalStorageService.saveUserId(user.id);
        await LocalStorageService.saveAuthState(true);
        print('💾 Saved user credentials to local storage');

        state = state.copyWith(
          isLoading: false,
          isAuthenticated: true,
          user: user,
        );

        print('✅ Google Sign-In successful: ${user.displayName}');
        
        // Initialize user services after successful login
        await _initializeUserServices();
        
        return result;
      }

      throw Exception('Sign-in failed');
    } catch (e) {
      print('❌ Google Sign-In error: $e');
      state = state.copyWith(isLoading: false, error: e.toString());
      rethrow;
    }
  }

  /// Sign out
  Future<void> signOut() async {
    print('🔓 Signing out...');
    
    // Set user offline before signing out
    try {
      final userId = state.user?.id;
      await _onlineStatusService?.setOffline(userId: userId);
      print('✅ User set offline');
    } catch (e) {
      print('⚠️ Error setting offline: $e');
    }
    
    // Set loading state immediately
    state = state.copyWith(isLoading: true);
    
    try {
      // Sign out from all services
      await Future.wait([
        _authRepo.signOut(),
        _googleAuthService.signOut(),
      ]);

      // Stop user updates subscription
      _userUpdatesChannel?.unsubscribe();
      _userUpdatesChannel = null;
      
      print('✅ Sign out successful - clearing auth state');
      
      // Clear local storage
      await LocalStorageService.clearAll();
      print('💾 Cleared local storage');
      
      // Clear state completely (this will trigger ProfileGuard to show login screen)
      state = AuthState(
        isAuthenticated: false,
        user: null,
        isLoading: false,
      );
      
      print('✅ Auth state cleared - user should see login screen');
    } catch (e) {
      print('❌ Sign out error: $e');
      // Still clear state even if sign out fails
      state = AuthState(
        isAuthenticated: false,
        user: null,
        isLoading: false,
      );
    }
  }

  /// Refresh user data from database
  Future<void> refreshUser() async {
    if (state.user == null) return;

    try {
      print('🔄 Refreshing user data...');
      final user = await _authRepo.getCurrentUser();
      
      if (user != null) {
        state = state.copyWith(user: user);
        print('✅ User data refreshed: ${user.displayName}');
      }
    } catch (e) {
      print('❌ Error refreshing user: $e');
      // Don't throw - just log the error
    }
  }
}
