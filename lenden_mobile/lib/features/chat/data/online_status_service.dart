import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service to manage user online/offline status
class OnlineStatusService {
  final SupabaseClient _supabase;
  Timer? _heartbeatTimer;
  String? _currentUserId; // Store the current user ID

  OnlineStatusService(this._supabase);

  /// Set user as online (with explicit userId)
  Future<void> setOnline({String? userId}) async {
    try {
      // Use provided userId or try to get from Supabase auth
      final uid = userId ?? _supabase.auth.currentUser?.id;
      
      if (uid == null) {
        print('⚠️ Cannot set online: No user ID provided');
        return;
      }

      _currentUserId = uid; // Store for heartbeat
      
      print('🔄 Updating database: setting user $uid as online...');
      
      await _supabase.from('users').update({
        'is_online': true,
        'last_seen': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', uid);

      print('✅ User set as online in database');
      
      // Start heartbeat to keep user online
      print('🔄 Starting heartbeat...');
      _startHeartbeat();
      print('✅ Heartbeat timer created');
    } catch (e, stackTrace) {
      print('❌ Error setting user online: $e');
      print('Stack trace: $stackTrace');
    }
  }

  /// Set user as offline
  Future<void> setOffline({String? userId}) async {
    try {
      // Use provided userId or stored userId or try Supabase auth
      final uid = userId ?? _currentUserId ?? _supabase.auth.currentUser?.id;
      
      if (uid == null) {
        print('⚠️ Cannot set offline: No user ID');
        return;
      }

      // Stop heartbeat
      _stopHeartbeat();

      await _supabase.from('users').update({
        'is_online': false,
        'last_seen': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', uid);

      print('✅ User set as offline');
      _currentUserId = null; // Clear stored ID
    } catch (e) {
      print('❌ Error setting user offline: $e');
    }
  }

  /// Update last seen timestamp AND keep user online
  Future<void> updateLastSeen() async {
    try {
      // Use stored userId (set during setOnline)
      final userId = _currentUserId ?? _supabase.auth.currentUser?.id;
      
      if (userId == null) {
        print('⚠️ Heartbeat skipped: No user ID');
        return;
      }

      await _supabase.from('users').update({
        'is_online': true, // Keep user online during heartbeat
        'last_seen': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);
      
      print('💓 Heartbeat: User kept online');
    } catch (e) {
      print('⚠️ Error updating last seen: $e');
    }
  }

  /// Start heartbeat to keep user online (updates every 15 seconds)
  void _startHeartbeat() {
    _stopHeartbeat(); // Stop any existing timer
    
    // More frequent updates (15 seconds instead of 30)
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      updateLastSeen();
    });
    
    print('💓 Heartbeat started (every 15s)');
  }

  /// Stop heartbeat timer
  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  /// Dispose resources
  void dispose() {
    _stopHeartbeat();
  }
}
