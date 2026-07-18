import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'app_database.g.dart';

// ============================================================================
// TABLE DEFINITIONS
// ============================================================================

/// Local messages table for offline support
class LocalMessages extends Table {
  TextColumn get id => text()();
  TextColumn get chatId => text().named('chat_id')();
  TextColumn get senderId => text().named('sender_id')();
  TextColumn get messageType => text().named('message_type')();
  TextColumn get content => text().nullable()();
  TextColumn get referenceId => text().nullable().named('reference_id')();
  TextColumn get referenceType => text().nullable().named('reference_type')();
  TextColumn get metadata => text().nullable()(); // JSON string
  BoolColumn get isRead => boolean().named('is_read').withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get deliveredAt => dateTime().nullable().named('delivered_at')();
  DateTimeColumn get readAt => dateTime().nullable().named('read_at')();
  TextColumn get messageStatus => text().named('message_status').withDefault(const Constant('sent'))();
  BoolColumn get isSynced => boolean().named('is_synced').withDefault(const Constant(false))();
  
  @override
  Set<Column> get primaryKey => {id};
}

/// Local chats table
class LocalChats extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().named('user_id')();
  TextColumn get contactId => text().named('contact_id')();
  TextColumn get lastMessage => text().nullable().named('last_message')();
  DateTimeColumn get lastMessageAt => dateTime().nullable().named('last_message_at')();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  IntColumn get unreadCount => integer().named('unread_count').withDefault(const Constant(0))();
  TextColumn get lastActivityType => text().nullable().named('last_activity_type')();
  BoolColumn get isSynced => boolean().named('is_synced').withDefault(const Constant(false))();
  
  @override
  Set<Column> get primaryKey => {id};
}

/// Local users/contacts table
class LocalUsers extends Table {
  TextColumn get id => text()();
  TextColumn get phone => text()();
  TextColumn get businessName => text().nullable().named('business_name')();
  TextColumn get ownerName => text().nullable().named('owner_name')();
  TextColumn get role => text()();
  TextColumn get gstNumber => text().nullable().named('gst_number')();
  TextColumn get address => text().nullable()();
  TextColumn get photoUrl => text().nullable().named('photo_url')();
  BoolColumn get isOnline => boolean().nullable().named('is_online')();
  DateTimeColumn get lastSeen => dateTime().nullable().named('last_seen')();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  BoolColumn get isSynced => boolean().named('is_synced').withDefault(const Constant(false))();
  
  @override
  Set<Column> get primaryKey => {id};
}

/// Pending sync queue for offline operations
@TableIndex(name: 'pending_sync_created_at_idx', columns: {#createdAt})
class PendingSyncQueue extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get operation => text()(); // 'insert', 'update', 'delete'
  TextColumn get syncTableName => text().named('table_name')();
  TextColumn get recordId => text().named('record_id')();
  TextColumn get data => text()(); // JSON string
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  IntColumn get retryCount => integer().named('retry_count').withDefault(const Constant(0))();
  TextColumn get error => text().nullable()();
}

// ============================================================================
// DATABASE
// ============================================================================

@DriftDatabase(tables: [
  LocalMessages,
  LocalChats,
  LocalUsers,
  PendingSyncQueue,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  // ============================================================================
  // MESSAGES DAO
  // ============================================================================

  /// Get all messages for a chat
  Future<List<LocalMessage>> getMessagesForChat(String chatId) async {
    return (select(localMessages)
          ..where((m) => m.chatId.equals(chatId))
          ..orderBy([(m) => OrderingTerm.desc(m.createdAt)]))
        .get();
  }

  /// Insert or update message
  Future<void> upsertMessage(LocalMessage message) async {
    await into(localMessages).insertOnConflictUpdate(message);
  }

  /// Mark message as synced
  Future<void> markMessageAsSynced(String messageId) async {
    await (update(localMessages)..where((m) => m.id.equals(messageId)))
        .write(const LocalMessagesCompanion(isSynced: Value(true)));
  }

  /// Get unsynced messages
  Future<List<LocalMessage>> getUnsyncedMessages() async {
    return (select(localMessages)..where((m) => m.isSynced.equals(false))).get();
  }

  /// Delete old messages (older than 90 days)
  Future<void> deleteOldMessages() async {
    final cutoffDate = DateTime.now().subtract(const Duration(days: 90));
    await (delete(localMessages)..where((m) => m.createdAt.isSmallerThanValue(cutoffDate))).go();
  }
  
  /// Delete message by ID
  Future<void> deleteMessageById(String messageId) async {
    await (delete(localMessages)..where((m) => m.id.equals(messageId))).go();
  }
  
  /// Delete all messages in a chat
  Future<void> deleteMessagesByChat(String chatId) async {
    await (delete(localMessages)..where((m) => m.chatId.equals(chatId))).go();
  }

  // ============================================================================
  // CHATS DAO
  // ============================================================================

  /// Get all chats for a user
  Future<List<LocalChat>> getChatsForUser(String userId) async {
    return (select(localChats)
          ..where((c) => c.userId.equals(userId) | c.contactId.equals(userId))
          ..orderBy([(c) => OrderingTerm.desc(c.lastMessageAt)]))
        .get();
  }

  /// Insert or update chat
  Future<void> upsertChat(LocalChat chat) async {
    await into(localChats).insertOnConflictUpdate(chat);
  }

  /// Get chat by ID
  Future<LocalChat?> getChatById(String chatId) async {
    return (select(localChats)..where((c) => c.id.equals(chatId))).getSingleOrNull();
  }

  // ============================================================================
  // USERS DAO
  // ============================================================================

  /// Get user by ID
  Future<LocalUser?> getUserById(String userId) async {
    return (select(localUsers)..where((u) => u.id.equals(userId))).getSingleOrNull();
  }

  /// Insert or update user
  Future<void> upsertUser(LocalUser user) async {
    await into(localUsers).insertOnConflictUpdate(user);
  }

  /// Get all contacts
  Future<List<LocalUser>> getAllContacts() async {
    return select(localUsers).get();
  }

  // ============================================================================
  // SYNC QUEUE DAO
  // ============================================================================

  /// Add operation to sync queue
  Future<void> addToSyncQueue({
    required String operation,
    required String tableName,
    required String recordId,
    required String data,
  }) async {
    await into(pendingSyncQueue).insert(
      PendingSyncQueueCompanion.insert(
        operation: operation,
        syncTableName: tableName,
        recordId: recordId,
        data: data,
        createdAt: DateTime.now(),
      ),
    );
  }

  /// Get pending sync operations
  Future<List<PendingSyncQueueData>> getPendingSyncOperations() async {
    return (select(pendingSyncQueue)..orderBy([(q) => OrderingTerm.asc(q.createdAt)])).get();
  }

  /// Delete sync operation
  Future<void> deleteSyncOperation(int id) async {
    await (delete(pendingSyncQueue)..where((q) => q.id.equals(id))).go();
  }

  /// Increment retry count
  Future<void> incrementRetryCount(int id, String error) async {
    final current = await (select(pendingSyncQueue)..where((q) => q.id.equals(id))).getSingle();
    await (update(pendingSyncQueue)..where((q) => q.id.equals(id))).write(
      PendingSyncQueueCompanion(
        retryCount: Value(current.retryCount + 1),
        error: Value(error),
      ),
    );
  }
}

// ============================================================================
// DATABASE CONNECTION
// ============================================================================

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'lenden_local.db'));
    return NativeDatabase.createInBackground(file);
  });
}
