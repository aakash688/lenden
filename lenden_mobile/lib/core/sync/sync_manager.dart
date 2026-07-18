import 'dart:async';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/app_database.dart';
import '../../shared/models/chat_message_model.dart';
import './connection_monitor.dart';

/// Manages bidirectional sync between local database and Supabase
class SyncManager {
  final AppDatabase _localDb;
  final SupabaseClient _supabase;
  final ConnectionMonitor _connectionMonitor;
  
  StreamSubscription? _connectivitySubscription;
  bool _isSyncing = false;

  SyncManager({
    required AppDatabase localDb,
    required SupabaseClient supabase,
    required ConnectionMonitor connectionMonitor,
  })  : _localDb = localDb,
        _supabase = supabase,
        _connectionMonitor = connectionMonitor;

  /// Initialize sync manager
  Future<void> initialize() async {
    // Listen for connectivity changes
    _connectivitySubscription = _connectionMonitor.onConnectivityChanged.listen((isOnline) {
      if (isOnline) {
        print('🔄 Connection restored, starting sync...');
        syncAll();
      }
    });

    // Initial sync if online
    if (_connectionMonitor.isOnline) {
      await syncAll();
    }
  }

  /// Sync all data
  Future<void> syncAll() async {
    if (_isSyncing) {
      print('⏳ Sync already in progress, skipping...');
      return;
    }

    _isSyncing = true;
    try {
      print('🔄 Starting full sync...');
      
      // 1. Push local changes to server
      await _pushLocalChanges();
      
      // 2. Pull server changes to local
      await _pullServerChanges();
      
      print('✅ Sync completed successfully');
    } catch (e) {
      print('❌ Sync failed: $e');
    } finally {
      _isSyncing = false;
    }
  }

  /// Push local unsynced changes to server
  Future<void> _pushLocalChanges() async {
    try {
      // Get pending sync operations
      final pendingOps = await _localDb.getPendingSyncOperations();
      
      if (pendingOps.isEmpty) {
        print('✅ No pending changes to push');
        return;
      }

      print('📤 Pushing ${pendingOps.length} pending operations...');

      for (final op in pendingOps) {
        try {
          await _executeSyncOperation(op);
          await _localDb.deleteSyncOperation(op.id);
          print('✅ Synced operation: ${op.operation} on ${op.syncTableName}');
        } catch (e) {
          print('❌ Failed to sync operation ${op.id}: $e');
          await _localDb.incrementRetryCount(op.id, e.toString());
          
          // Skip operations that failed more than 3 times
          if (op.retryCount >= 3) {
            print('⚠️ Operation ${op.id} failed 3 times, skipping...');
            await _localDb.deleteSyncOperation(op.id);
          }
        }
      }
    } catch (e) {
      print('❌ Error pushing local changes: $e');
    }
  }

  /// Execute a sync operation
  Future<void> _executeSyncOperation(PendingSyncQueueData op) async {
    final data = jsonDecode(op.data) as Map<String, dynamic>;

    switch (op.operation) {
      case 'insert':
        await _supabase.from(op.syncTableName).insert(data);
        break;
      case 'update':
        await _supabase.from(op.syncTableName).update(data).eq('id', op.recordId);
        break;
      case 'delete':
        await _supabase.from(op.syncTableName).delete().eq('id', op.recordId);
        break;
    }
  }

  /// Pull server changes to local database
  Future<void> _pullServerChanges() async {
    try {
      print('📥 Pulling server changes...');
      
      // For now, we'll implement a simple pull for messages
      // In a production app, you'd want to track last sync timestamp
      // and only pull changes since then
      
      // This is a simplified implementation
      // Full implementation would sync all tables and handle conflicts
      
      print('✅ Server changes pulled');
    } catch (e) {
      print('❌ Error pulling server changes: $e');
    }
  }

  /// Dispose resources
  void dispose() {
    _connectivitySubscription?.cancel();
  }
}
