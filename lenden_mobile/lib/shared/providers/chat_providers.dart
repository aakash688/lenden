import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/database/app_database.dart';
import '../../core/sync/connection_monitor.dart';
import '../../core/config/supabase_config.dart';
import '../../features/chat/data/chat_repository.dart';
import '../../features/chat/data/enhanced_chat_repository.dart';
import '../../features/chat/data/offline_chat_repository.dart';
import '../../features/chat/data/hybrid_chat_repository.dart';

/// Provider for the app database (local storage)
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase();
});

/// Provider for connection monitor
final connectionMonitorProvider = Provider<ConnectionMonitor>((ref) {
  final monitor = ConnectionMonitor();
  monitor.initialize();
  return monitor;
});

/// Provider for connection status stream
final connectionStatusProvider = StreamProvider<bool>((ref) {
  final monitor = ref.watch(connectionMonitorProvider);
  return monitor.onConnectivityChanged;
});

/// Provider for enhanced chat repository (online with deletion features)
final enhancedChatRepositoryProvider = Provider<EnhancedChatRepository>((ref) {
  return EnhancedChatRepository(supabase);
});

/// Provider for offline chat repository
final offlineChatRepositoryProvider = Provider<OfflineChatRepository>((ref) {
  return OfflineChatRepository(
    onlineRepo: ChatRepository(supabase),
    localDb: ref.watch(appDatabaseProvider),
    connectionMonitor: ref.watch(connectionMonitorProvider),
  );
});

/// Provider for hybrid chat repository (combines online + offline)
final hybridChatRepositoryProvider = Provider<HybridChatRepository>((ref) {
  return HybridChatRepository(
    online: ref.watch(enhancedChatRepositoryProvider),
    offline: ref.watch(offlineChatRepositoryProvider),
    connection: ref.watch(connectionMonitorProvider),
  );
});

/// Provider for pending message count
final pendingMessageCountProvider = FutureProvider<int>((ref) async {
  final hybrid = ref.watch(hybridChatRepositoryProvider);
  return await hybrid.getPendingMessageCount();
});

/// Provider that auto-syncs when connection is restored
final autoSyncProvider = Provider<void>((ref) {
  final connectionStatus = ref.watch(connectionStatusProvider);
  final hybrid = ref.read(hybridChatRepositoryProvider);
  
  connectionStatus.whenData((isOnline) {
    if (isOnline) {
      print('🔄 Connection restored - syncing pending messages...');
      hybrid.syncPendingMessages().then((count) {
        print('✅ Auto-sync complete: $count messages synced');
      });
    }
  });
});
