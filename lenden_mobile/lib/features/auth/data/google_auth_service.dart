import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../shared/models/user_model.dart';

/// Service for Google Sign-In authentication
class GoogleAuthService {
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
  );
  final SupabaseClient _supabase;

  GoogleAuthService(this._supabase);

  /// Sign in with Google
  Future<Map<String, dynamic>> signInWithGoogle() async {
    try {
      print('🔐 Starting Google Sign-In...');

      // Trigger Google Sign-In flow
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      
      if (googleUser == null) {
        throw Exception('Google Sign-In cancelled by user');
      }

      print('✅ Google user selected: ${googleUser.email}');

      // Obtain auth details from request
      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      if (googleAuth.idToken == null || googleAuth.idToken!.isEmpty) {
        throw Exception('Google Sign-In failed: missing idToken');
      }

      print('✅ Google authentication successful');
      print('   Email: ${googleUser.email}');
      print('   Display Name: ${googleUser.displayName}');
      print('   ID: ${googleUser.id}');

      // ✅ Supabase auth is REQUIRED (RLS depends on it)
      await _supabase.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: googleAuth.idToken!,
        accessToken: googleAuth.accessToken,
      );

      final authUser = _supabase.auth.currentUser;
      if (authUser == null) {
        throw Exception('Supabase session not created');
      }

      // If we already have app_user_id in JWT metadata, use it (but still refresh session).
      final existingAppUserId = authUser.userMetadata?['app_user_id'] as String?;
      if (existingAppUserId != null && existingAppUserId.isNotEmpty) {
        print('✅ app_user_id found in JWT: $existingAppUserId');
        final byId = await _getUserById(existingAppUserId);
        if (byId != null) {
          // ✅ CRITICAL: Refresh session to ensure JWT is current
          print('🔄 Refreshing session to ensure JWT is current...');
          await _supabase.auth.refreshSession();
          final refreshedUser = _supabase.auth.currentUser;
          print('✅ Session refreshed with app_user_id: ${refreshedUser?.userMetadata?['app_user_id']}');
          
          return {
            'success': true,
            'user': byId.toJson(),
            'isNewUser': false,
          };
        }
        print('⚠️ app_user_id in JWT but user not found, falling through to normal flow');
      } else {
        print('⚠️ app_user_id NOT in JWT, will add it');
      }

      // Otherwise, find/create public.users row by firebase_uid (google id)
      final existingByFirebase = await _getUserByFirebaseUid(googleUser.id);
      final isNewUser = existingByFirebase == null;
      final user = existingByFirebase ??
          await _createUser(
            email: googleUser.email,
            displayName: googleUser.displayName,
            photoUrl: googleUser.photoUrl,
            googleId: googleUser.id,
          );

      // Persist mapping into auth JWT metadata (so RLS can work with app user ids)
      await _supabase.auth.updateUser(
        UserAttributes(
          data: {
            'app_user_id': user.id,
          },
        ),
      );

      // ✅ CRITICAL: Refresh session to get updated JWT with app_user_id
      await _supabase.auth.refreshSession();
      final refreshedUser = _supabase.auth.currentUser;
      print('✅ Session refreshed with app_user_id: ${refreshedUser?.userMetadata?['app_user_id']}');

      print('✅ Supabase session ready + app_user_id mapped: ${user.id}');
      return {
        'success': true,
        'user': user.toJson(),
        'isNewUser': isNewUser,
      };
    } catch (e, stackTrace) {
      print('❌ Google Sign-In error: $e');
      print('Stack trace: $stackTrace');
      throw Exception('Google Sign-In failed: $e');
    }
  }

  /// Sign out
  Future<void> signOut() async {
    try {
      await Future.wait([
        _googleSignIn.signOut(),
        _supabase.auth.signOut(),
      ]);
      print('✅ User signed out from all services');
    } catch (e) {
      print('❌ Sign out error: $e');
      throw Exception('Sign out failed: $e');
    }
  }

  Future<UserModel?> _getUserById(String id) async {
    try {
      final response = await _supabase.from('users').select().eq('id', id).maybeSingle();
      if (response == null) return null;
      return UserModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching user by id: $e');
      return null;
    }
  }

  Future<UserModel?> _getUserByFirebaseUid(String firebaseUid) async {
    try {
      final response =
          await _supabase.from('users').select().eq('firebase_uid', firebaseUid).maybeSingle();
      if (response == null) return null;
      return UserModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching user by firebase_uid: $e');
      return null;
    }
  }

  /// Create new user in Supabase
  Future<UserModel> _createUser({
    required String email,
    String? displayName,
    String? photoUrl,
    required String googleId,
  }) async {
    try {
      final now = DateTime.now().toIso8601String();
      
      final userData = {
        'email': email,
        'owner_name': displayName ?? email.split('@')[0],
        'profile_photo_url': photoUrl,
        'role': 'buyer', // Default role
        'status': 'pending_setup', // Requires profile completion
        'phone': '', // To be filled in profile setup
        'firebase_uid': googleId, // Using Google ID instead of Firebase UID
        'created_at': now,
        'updated_at': now,
      };

      final response = await _supabase
          .from('users')
          .insert(userData)
          .select()
          .single();

      return UserModel.fromJson(response);
    } catch (e) {
      print('❌ Error creating user: $e');
      throw Exception('Failed to create user: $e');
    }
  }

  /// Check if user is signed in
  bool get isSignedIn => _googleSignIn.currentUser != null;

  /// Get current Google user
  GoogleSignInAccount? get currentUser => _googleSignIn.currentUser;
}
