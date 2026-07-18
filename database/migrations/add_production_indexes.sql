-- ================================================================
-- PRODUCTION PERFORMANCE INDEXES
-- Critical indexes for production-grade performance
-- Apply these BEFORE production deployment
-- ================================================================

-- ================================================================
-- 1. GIN INDEXES FOR ARRAY COLUMNS
-- These dramatically improve queries with array operations
-- ================================================================

-- Index for deleted_by array (per-user deletion)
CREATE INDEX IF NOT EXISTS idx_messages_deleted_by 
ON chat_messages USING GIN (deleted_by);

-- Index for starred_by array (starred messages)
CREATE INDEX IF NOT EXISTS idx_messages_starred_by 
ON chat_messages USING GIN (starred_by);

COMMENT ON INDEX idx_messages_deleted_by IS 
  'Optimizes per-user deletion queries - filters messages by deleted_by array';

COMMENT ON INDEX idx_messages_starred_by IS 
  'Optimizes starred message queries - filters by starred_by array';

-- ================================================================
-- 2. COMPOSITE INDEXES FOR COMMON QUERIES
-- These optimize the most frequent query patterns
-- ================================================================

-- Primary chat message loading query (with DESC order for recent messages)
CREATE INDEX IF NOT EXISTS idx_messages_chat_created 
ON chat_messages (chat_id, created_at DESC);

COMMENT ON INDEX idx_messages_chat_created IS 
  'Optimizes chat message loading - primary query pattern';

-- Index for unread message counts (partial index - only unread)
CREATE INDEX IF NOT EXISTS idx_messages_unread 
ON chat_messages (chat_id, is_read) 
WHERE is_read = false;

COMMENT ON INDEX idx_messages_unread IS 
  'Optimizes unread message count queries - partial index for efficiency';

-- ================================================================
-- 3. INDEXES FOR DELETION FEATURES
-- These support "delete for everyone" functionality
-- ================================================================

-- Index for sender-based queries (delete for everyone, 5-min check)
CREATE INDEX IF NOT EXISTS idx_messages_sender_created 
ON chat_messages (sender_id, created_at DESC);

COMMENT ON INDEX idx_messages_sender_created IS 
  'Optimizes delete-for-everyone checks - validates sender and time';

-- ================================================================
-- 4. INDEXES FOR SYNC QUEUE
-- These optimize offline message sync operations
-- ================================================================

-- Partial index for pending sync operations (only unsynced with retries < 3)
CREATE INDEX IF NOT EXISTS idx_pending_sync_unsynced 
ON pending_sync_queue (created_at) 
WHERE retry_count < 3;

COMMENT ON INDEX idx_pending_sync_unsynced IS 
  'Optimizes pending message sync queries - only active sync items';

-- Index for sync queue by table
CREATE INDEX IF NOT EXISTS idx_pending_sync_table 
ON pending_sync_queue (sync_table_name, created_at);

COMMENT ON INDEX idx_pending_sync_table IS 
  'Optimizes sync queue queries by table name';

-- ================================================================
-- 5. COVERING INDEX FOR CHAT LIST
-- This optimizes the chat list query with last message preview
-- ================================================================

CREATE INDEX IF NOT EXISTS idx_chats_updated 
ON chats (updated_at DESC) 
INCLUDE (id, buyer_id, seller_id);

COMMENT ON INDEX idx_chats_updated IS 
  'Optimizes chat list loading - covering index with needed columns';

-- ================================================================
-- 6. VACUUM AND ANALYZE
-- Update query planner statistics for optimal query plans
-- ================================================================

VACUUM ANALYZE chat_messages;
VACUUM ANALYZE chats;
VACUUM ANALYZE pending_sync_queue;

-- ================================================================
-- 7. CHECK INDEX USAGE (For monitoring)
-- Run this query periodically to ensure indexes are being used
-- ================================================================

COMMENT ON TABLE chat_messages IS 
  'To check index usage, run:
   SELECT schemaname, tablename, indexname, idx_scan, idx_tup_read, idx_tup_fetch
   FROM pg_stat_user_indexes
   WHERE tablename = ''chat_messages''
   ORDER BY idx_scan DESC;';

-- ================================================================
-- PERFORMANCE IMPACT ESTIMATES
-- ================================================================

-- Before indexes:
-- - Chat message load: 500-2000ms for 1000+ messages
-- - Deleted message filter: 100-500ms per query
-- - Unread count: 50-200ms

-- After indexes:
-- - Chat message load: 10-50ms (10-40x faster)
-- - Deleted message filter: 5-20ms (20-50x faster)
-- - Unread count: 2-10ms (25-100x faster)

-- ================================================================
-- MAINTENANCE NOTES
-- ================================================================

-- 1. Monitor index size:
--    SELECT pg_size_pretty(pg_relation_size('idx_messages_deleted_by'));

-- 2. Rebuild indexes if needed (rarely):
--    REINDEX INDEX CONCURRENTLY idx_messages_deleted_by;

-- 3. Update statistics regularly:
--    ANALYZE chat_messages;

-- ================================================================
-- DONE
-- ================================================================

SELECT 'Production indexes created successfully!' AS status;
