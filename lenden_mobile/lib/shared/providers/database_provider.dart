import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/database/app_database.dart';
// import '../../core/config/supabase_config.dart';
// import '../../features/chat/data/chat_sync_manager.dart';

/// Local database provider
final localDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase();
});

// TODO: Fix chat_sync_manager.dart type mismatches
// /// Chat sync manager provider
// final chatSyncManagerProvider = Provider<ChatSyncManager>((ref) {
//   final localDb = ref.watch(localDatabaseProvider);
//   return ChatSyncManager(supabase, localDb);
// });

/// Initialize database and perform startup tasks
final databaseInitProvider = FutureProvider<void>((ref) async {
  final localDb = ref.watch(localDatabaseProvider);

  // Run cleanup tasks
  await localDb.deleteOldMessages();
  
  // ignore: avoid_print
  print('Database initialized successfully');
});
