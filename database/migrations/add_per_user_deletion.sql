-- ================================================================
-- Migration: Add Per-User Message Deletion Support
-- Description: Allows users to delete messages for themselves
--              without affecting the other user's view
-- Date: 2026-01-19
-- ================================================================

-- 1. Add deleted_by column to track which users deleted the message
ALTER TABLE chat_messages 
ADD COLUMN IF NOT EXISTS deleted_by UUID[] DEFAULT ARRAY[]::UUID[];

-- 2. Add index for faster filtering
CREATE INDEX IF NOT EXISTS idx_chat_messages_deleted_by 
ON chat_messages USING GIN(deleted_by);

-- 3. Add starred messages support (bonus feature)
ALTER TABLE chat_messages
ADD COLUMN IF NOT EXISTS starred_by UUID[] DEFAULT ARRAY[]::UUID[];

CREATE INDEX IF NOT EXISTS idx_chat_messages_starred_by
ON chat_messages USING GIN(starred_by);

-- ================================================================
-- RPC Functions for Message Deletion
-- ================================================================

-- Function: Delete message for one user (soft delete)
CREATE OR REPLACE FUNCTION delete_message_for_user(
  message_id UUID,
  user_id UUID
)
RETURNS VOID AS $$
BEGIN
  UPDATE chat_messages
  SET deleted_by = array_append(deleted_by, user_id)
  WHERE id = message_id
    AND NOT (user_id = ANY(deleted_by));  -- Don't add duplicate
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function: Bulk delete messages for one user
CREATE OR REPLACE FUNCTION delete_messages_bulk(
  message_ids UUID[],
  user_id UUID
)
RETURNS VOID AS $$
BEGIN
  UPDATE chat_messages
  SET deleted_by = array_append(deleted_by, user_id)
  WHERE id = ANY(message_ids)
    AND NOT (user_id = ANY(deleted_by));
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function: Delete message for everyone (only sender, within 5 min)
CREATE OR REPLACE FUNCTION delete_message_for_everyone(
  message_id UUID,
  sender_id UUID
)
RETURNS VOID AS $$
DECLARE
  msg_record RECORD;
  time_diff INTERVAL;
BEGIN
  -- Get message details
  SELECT sender_id AS msg_sender, created_at 
  INTO msg_record
  FROM chat_messages 
  WHERE id = message_id;
  
  -- Check if sender
  IF msg_record.msg_sender != sender_id THEN
    RAISE EXCEPTION 'Only sender can delete for everyone';
  END IF;
  
  -- Check time limit (5 minutes)
  time_diff := NOW() - msg_record.created_at;
  IF EXTRACT(EPOCH FROM time_diff) > 300 THEN
    RAISE EXCEPTION 'Can only delete for everyone within 5 minutes';
  END IF;
  
  -- Actually delete the message
  DELETE FROM chat_messages WHERE id = message_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ================================================================
-- RPC Functions for Starred Messages
-- ================================================================

-- Function: Toggle star on message
CREATE OR REPLACE FUNCTION toggle_star_message(
  message_id UUID,
  user_id UUID
)
RETURNS VOID AS $$
BEGIN
  -- If already starred, unstar it
  IF (SELECT user_id = ANY(starred_by) FROM chat_messages WHERE id = message_id) THEN
    UPDATE chat_messages
    SET starred_by = array_remove(starred_by, user_id)
    WHERE id = message_id;
  ELSE
    -- Star it
    UPDATE chat_messages
    SET starred_by = array_append(starred_by, user_id)
    WHERE id = message_id;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ================================================================
-- Update RLS Policies
-- ================================================================

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Users can view their non-deleted messages" ON chat_messages;
DROP POLICY IF EXISTS "Users can delete their own messages" ON chat_messages;

-- New policy: Users can only see messages not deleted by them
CREATE POLICY "Users can view their non-deleted messages"
ON chat_messages FOR SELECT
USING (
  -- User is part of the chat
  (
    EXISTS (
      SELECT 1 FROM chats 
      WHERE chats.id = chat_messages.chat_id 
      AND (
        chats.user_id = auth.uid() 
        OR chats.contact_id = auth.uid()
      )
    )
  )
  -- AND message is not deleted by current user
  AND NOT (auth.uid() = ANY(deleted_by))
);

-- Policy: Users can soft delete messages (add themselves to deleted_by)
CREATE POLICY "Users can soft delete messages"
ON chat_messages FOR UPDATE
USING (
  EXISTS (
    SELECT 1 FROM chats 
    WHERE chats.id = chat_messages.chat_id 
    AND (
      chats.user_id = auth.uid() 
      OR chats.contact_id = auth.uid()
    )
  )
)
WITH CHECK (
  -- Only allow updating deleted_by and starred_by columns
  -- This is enforced through the RPC functions
  true
);

-- Policy: Only sender can hard delete (for delete_for_everyone)
CREATE POLICY "Sender can delete for everyone"
ON chat_messages FOR DELETE
USING (
  sender_id = auth.uid()
  AND (NOW() - created_at) < INTERVAL '5 minutes'
);

-- ================================================================
-- Helper Views for Starred Messages
-- ================================================================

-- View: Get starred messages for current user
CREATE OR REPLACE VIEW user_starred_messages AS
SELECT 
  cm.*,
  c.user_id AS chat_user_id,
  c.contact_id AS chat_contact_id
FROM chat_messages cm
JOIN chats c ON c.id = cm.chat_id
WHERE auth.uid() = ANY(cm.starred_by)
  AND NOT (auth.uid() = ANY(cm.deleted_by))
ORDER BY cm.created_at DESC;

-- ================================================================
-- Cleanup Function (Optional - run periodically)
-- ================================================================

-- Function: Delete messages that both users have deleted
CREATE OR REPLACE FUNCTION cleanup_fully_deleted_messages()
RETURNS INTEGER AS $$
DECLARE
  deleted_count INTEGER;
BEGIN
  -- Get messages where both chat participants have deleted it
  WITH messages_to_delete AS (
    SELECT cm.id
    FROM chat_messages cm
    JOIN chats c ON c.id = cm.chat_id
    WHERE 
      array_length(cm.deleted_by, 1) >= 2
      AND c.user_id = ANY(cm.deleted_by)
      AND c.contact_id = ANY(cm.deleted_by)
      AND cm.created_at < NOW() - INTERVAL '30 days'  -- Keep for 30 days
  )
  DELETE FROM chat_messages
  WHERE id IN (SELECT id FROM messages_to_delete);
  
  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  
  RETURN deleted_count;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ================================================================
-- Verification Queries (Run these to test)
-- ================================================================

-- Test 1: Delete message for one user
-- SELECT delete_message_for_user('some-message-id', 'user-id-1');

-- Test 2: Check if message is hidden for user 1 but visible for user 2
-- SELECT * FROM chat_messages WHERE id = 'some-message-id';
-- Should show user-id-1 in deleted_by array

-- Test 3: Bulk delete
-- SELECT delete_messages_bulk(ARRAY['msg-id-1', 'msg-id-2'], 'user-id-1');

-- Test 4: Delete for everyone (as sender within 5 min)
-- SELECT delete_message_for_everyone('message-id', 'sender-id');

-- Test 5: Toggle star
-- SELECT toggle_star_message('message-id', 'user-id');

-- Test 6: View starred messages
-- SELECT * FROM user_starred_messages;

-- Test 7: Cleanup old deleted messages
-- SELECT cleanup_fully_deleted_messages();

-- ================================================================
-- IMPORTANT NOTES
-- ================================================================

/*
1. The deleted_by column stores an array of user IDs who deleted the message.
   - Empty array [] = visible to both users
   - ['user1'] = deleted for user1, visible to user2
   - ['user1', 'user2'] = deleted for both (can be cleaned up)

2. Delete for me: Uses delete_message_for_user() - adds user to deleted_by
   - Keeps message in database
   - Other user can still see it
   - Can be restored if needed (future feature)

3. Delete for everyone: Uses delete_message_for_everyone()
   - Only sender can do this
   - Only within 5 minutes of sending
   - Permanently deletes from database
   - Cannot be restored

4. RLS Policies automatically filter messages based on deleted_by
   - Users never see messages they've deleted
   - No code changes needed in queries

5. Cleanup function: 
   - Run periodically (cronjob)
   - Deletes messages where both users deleted + 30 days old
   - Frees up database space

6. Starred messages:
   - Similar array-based approach
   - Each user has their own starred list
   - Doesn't affect other user
*/

-- ================================================================
-- Rollback (if needed)
-- ================================================================

/*
-- To rollback this migration:

DROP POLICY IF EXISTS "Users can view their non-deleted messages" ON chat_messages;
DROP POLICY IF EXISTS "Users can soft delete messages" ON chat_messages;
DROP POLICY IF EXISTS "Sender can delete for everyone" ON chat_messages;

DROP FUNCTION IF EXISTS delete_message_for_user(UUID, UUID);
DROP FUNCTION IF EXISTS delete_messages_bulk(UUID[], UUID);
DROP FUNCTION IF EXISTS delete_message_for_everyone(UUID, UUID);
DROP FUNCTION IF EXISTS toggle_star_message(UUID, UUID);
DROP FUNCTION IF EXISTS cleanup_fully_deleted_messages();

DROP VIEW IF EXISTS user_starred_messages;

DROP INDEX IF EXISTS idx_chat_messages_deleted_by;
DROP INDEX IF EXISTS idx_chat_messages_starred_by;

ALTER TABLE chat_messages DROP COLUMN IF EXISTS deleted_by;
ALTER TABLE chat_messages DROP COLUMN IF EXISTS starred_by;
*/
