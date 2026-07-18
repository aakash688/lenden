import 'package:shared_preferences/shared_preferences.dart';

/// Service for local storage using SharedPreferences
/// Used to persist user authentication state
class LocalStorageService {
  static const String _keyUserEmail = 'user_email';
  static const String _keyUserId = 'user_id';
  static const String _keyIsAuthenticated = 'is_authenticated';

  /// Get SharedPreferences instance
  static Future<SharedPreferences> get _prefs async =>
      await SharedPreferences.getInstance();

  /// Save user email
  static Future<void> saveUserEmail(String email) async {
    final prefs = await _prefs;
    await prefs.setString(_keyUserEmail, email);
    print('💾 Saved user email to local storage: $email');
  }

  /// Get saved user email
  static Future<String?> getUserEmail() async {
    final prefs = await _prefs;
    final email = prefs.getString(_keyUserEmail);
    if (email != null) {
      print('📖 Retrieved user email from local storage: $email');
    }
    return email;
  }

  /// Save user ID
  static Future<void> saveUserId(String userId) async {
    final prefs = await _prefs;
    await prefs.setString(_keyUserId, userId);
    print('💾 Saved user ID to local storage: $userId');
  }

  /// Get saved user ID
  static Future<String?> getUserId() async {
    final prefs = await _prefs;
    final userId = prefs.getString(_keyUserId);
    if (userId != null) {
      print('📖 Retrieved user ID from local storage: $userId');
    }
    return userId;
  }

  /// Save authentication state
  static Future<void> saveAuthState(bool isAuthenticated) async {
    final prefs = await _prefs;
    await prefs.setBool(_keyIsAuthenticated, isAuthenticated);
    print('💾 Saved auth state to local storage: $isAuthenticated');
  }

  /// Get saved authentication state
  static Future<bool> getAuthState() async {
    final prefs = await _prefs;
    return prefs.getBool(_keyIsAuthenticated) ?? false;
  }

  /// Clear all stored data (on logout)
  static Future<void> clearAll() async {
    final prefs = await _prefs;
    await prefs.remove(_keyUserEmail);
    await prefs.remove(_keyUserId);
    await prefs.remove(_keyIsAuthenticated);
    print('🗑️ Cleared all local storage data');
  }
}
