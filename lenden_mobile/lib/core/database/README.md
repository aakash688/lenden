# Local Database (Drift) - Implementation Guide

This folder contains the local database implementation using Drift for offline-first functionality.

## Overview

The local database implements a **hybrid storage strategy** inspired by WhatsApp:

- **Local Storage (Drift)**: All messages the user has seen, unlimited storage
- **Server Storage (Supabase)**: Recent messages (90 days) for multi-device sync
- **Auto-cleanup**: Old messages removed from server to save space

## Database Schema

### Tables

1. **local_messages**
   - Stores all chat messages
   - Includes sync status (synced/unsynced)
   - Supports offline messaging

2. **local_chats**
   - Stores chat metadata
   - Last message preview
   - Unread count
   - Contact information

3. **local_items**
   - Caches vendor catalog items
   - 7-day cache expiry
   - Reduces network requests

4. **local_contacts**
   - Stores user contacts
   - Enables offline search
   - Fast contact lookup

## Usage

### Initialize Database

Database is automatically initialized in `main.dart`:

```dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseConfig.initialize();
  
  runApp(
    ProviderScope(
      child: LenDenApp(),
    ),
  );
}
```

The database provider will handle initialization and cleanup.

### Generate Code

After modifying the database schema, run:

```bash
cd lenden_mobile
flutter pub run build_runner build --delete-conflicting-outputs
```

This generates `app_database.g.dart` with all the boilerplate code.

### Access Database

```dart
// In any widget with Riverpod
final localDb = ref.watch(localDatabaseProvider);

// Get messages
final messages = await localDb.getMessagesForChat('chat-id');

// Insert message
await localDb.insertMessage(LocalMessagesCompanion(
  id: Value('msg-1'),
  chatId: Value('chat-1'),
  senderId: Value('user-1'),
  content: Value('Hello'),
  messageType: Value('text'),
  createdAt: Value(DateTime.now()),
  isSynced: Value(false),
));

// Get database stats
final stats = await localDb.getDatabaseStats();
print('Messages: ${stats['messages']}');
```

## Hybrid Storage Flow

```
User sends message
      ↓
1. Save to LOCAL DB (instant) ⚡
      ↓
2. Send to SUPABASE
      ↓
3. Mark as synced in LOCAL DB
      ↓
4. Supabase REALTIME broadcasts to other user
      ↓
5. Other user receives → saves to their LOCAL DB
```

## Offline Support

### Sending Messages Offline

1. User types message
2. Saved to local DB with `isSynced = false`
3. Message appears in UI immediately
4. When online, background sync sends to server
5. Mark as `isSynced = true`

### Receiving Messages

1. Realtime update received
2. Saved to local DB
3. UI updates automatically

### Viewing Old Messages

1. First check local DB (instant)
2. If not found, fetch from Supabase (recent 90 days)
3. Save to local for future

## Maintenance

### Automatic Cleanup

On app startup:
- Old messages (90+ days) removed from local DB
- Old cached items (7+ days) removed
- Database size optimized

### Manual Cleanup

```dart
// Clear all data (on logout)
await localDb.clearAllData();

// Clean old messages
await localDb.deleteOldMessages();

// Clean old cache
await localDb.deleteOldCachedItems();
```

## Performance Optimization

### Indexes

Drift automatically creates indexes on primary keys. Additional indexes can be added:

```dart
@TableIndex(name: 'messages_chat_created', columns: {#chatId, #createdAt})
class LocalMessages extends Table {
  // ...
}
```

### Batch Operations

For better performance when syncing many messages:

```dart
await localDb.batch((batch) {
  batch.insertAll(
    localDb.localMessages,
    messages.map(_modelToLocalMessage),
  );
});
```

### Query Optimization

```dart
// Good: Specific query with limit
final recent = await (select(localMessages)
      ..where((m) => m.chatId.equals(chatId))
      ..orderBy([(m) => OrderingTerm.desc(m.createdAt)])
      ..limit(50))
    .get();

// Bad: Load all messages
final all = await select(localMessages).get(); // Don't do this
```

## Debugging

### View Database File

Database file location:
- Android: `/data/data/com.lenden.app/databases/lenden_db.db`
- iOS: Library/Application Support/lenden_db.db

Use SQLite browser to inspect:
```bash
adb pull /data/data/com.lenden.app/databases/lenden_db.db
# Open with DB Browser for SQLite
```

### Print Database Stats

```dart
final stats = await localDb.getDatabaseStats();
print('''
Database Statistics:
- Messages: ${stats['messages']}
- Chats: ${stats['chats']}
- Items: ${stats['items']}
- Contacts: ${stats['contacts']}
''');
```

## Migration

When changing schema (adding/modifying tables):

1. Update table definitions in `app_database.dart`
2. Increment `schemaVersion`
3. Implement `migration` strategy

Example:

```dart
@DriftDatabase(tables: [LocalMessages, LocalChats])
class AppDatabase extends _$AppDatabase {
  @override
  int get schemaVersion => 2; // Increment version
  
  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        await m.createAll();
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from == 1) {
          // Migration from version 1 to 2
          await m.addColumn(localChats, localChats.contactName);
        }
      },
    );
  }
}
```

## Testing

### Unit Tests

```dart
test('should insert and retrieve message', () async {
  final db = AppDatabase();
  
  await db.insertMessage(LocalMessagesCompanion(
    id: Value('test-1'),
    chatId: Value('chat-1'),
    // ...
  ));
  
  final messages = await db.getMessagesForChat('chat-1');
  expect(messages.length, 1);
  expect(messages.first.id, 'test-1');
});
```

## Best Practices

1. **Always use Companions for inserts/updates**
   - Provides type safety
   - Handles nullable fields correctly

2. **Use streams for real-time updates**
   ```dart
   Stream<List<LocalMessage>> watchMessages(String chatId) {
     return (select(localMessages)
       ..where((m) => m.chatId.equals(chatId)))
       .watch();
   }
   ```

3. **Batch operations for multiple inserts**
   - Better performance
   - Single transaction

4. **Clean up on logout**
   - Protect user privacy
   - Free up storage

5. **Handle migrations carefully**
   - Test on dev first
   - Backup data if needed

## Resources

- Drift Documentation: https://drift.simonbinder.eu/
- SQLite Documentation: https://www.sqlite.org/docs.html
- Flutter Offline-First Patterns: https://docs.flutter.dev/data-and-backend

## Support

For issues:
- Check build_runner output for generation errors
- Review Drift documentation for schema syntax
- Check main SETUP_GUIDE.md for general issues
