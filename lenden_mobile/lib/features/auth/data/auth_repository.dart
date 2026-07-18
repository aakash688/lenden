import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../shared/models/user_model.dart';

/// Repository for authentication operations
class AuthRepository {
  final SupabaseClient _supabase;

  AuthRepository(this._supabase);

  /// Get current user from Supabase Auth
  User? get currentAuthUser => _supabase.auth.currentUser;

  /// Get current user details from database
  Future<UserModel?> getCurrentUser() async {
    final authUser = currentAuthUser;
    if (authUser == null) {
      print('⚠️ No auth session found');
      return null;
    }

    final appUserId = authUser.userMetadata?['app_user_id'] as String?;
    if (appUserId != null && appUserId.isNotEmpty) {
      try {
        final response = await _supabase.from('users').select().eq('id', appUserId).maybeSingle();
        if (response != null) {
          return UserModel.fromJson(response);
        }
      } catch (e) {
        print('❌ Error fetching user by app_user_id: $e');
      }
    }

    // Fallback to email-based lookup (legacy)
    final email = authUser.email;
    if (email == null) {
      print('⚠️ No email found in auth user');
      return null;
    }
    return await getUserByEmail(email);
  }

  /// Get user by email from database (for restoring from local storage)
  Future<UserModel?> getUserByEmail(String email) async {
    try {
      final response = await _supabase
          .from('users')
          .select()
          .eq('email', email)
          .maybeSingle();

      if (response == null) {
        print('❌ User not found in database for email: $email');
        return null;
      }

      print('✅ User found in database: ${response['owner_name'] ?? email}');
      return UserModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching user by email: $e');
      return null;
    }
  }

  /// Update user profile
  Future<UserModel> updateProfile(String userId, Map<String, dynamic> updates) async {
    final response = await _supabase
        .from('users')
        .update(updates)
        .eq('id', userId)
        .select()
        .single();

    return UserModel.fromJson(response);
  }

  /// Sign out
  Future<void> signOut() async {
    await _supabase.auth.signOut();
    print('✅ User signed out');
  }

  /// Check if user is authenticated
  bool get isAuthenticated => currentAuthUser != null;

  /// Listen to auth state changes
  Stream<AuthState> get authStateChanges => _supabase.auth.onAuthStateChange;
}
