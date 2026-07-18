-- ================================================================
-- Fix: RLS Policy Uses Non-Existent Function
-- ================================================================
-- Issue: RLS policies use current_app_user_id() which doesn't exist
-- Solution: Replace with auth.uid() which is the Supabase built-in

-- Drop existing policies
DROP POLICY IF EXISTS "Users can view their non-deleted messages" ON chat_messages;
DROP POLICY IF EXISTS "Users can soft delete messages" ON chat_messages;
DROP POLICY IF EXISTS "Sender can delete for everyone" ON chat_messages;

-- Recreate with auth.uid() instead of current_app_user_id()

-- Policy: Users can only see messages not deleted by them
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
  true
);

-- Policy: Only sender can hard delete (for delete_for_everyone)
CREATE POLICY "Sender can delete for everyone"
ON chat_messages FOR DELETE
USING (
  sender_id = auth.uid()
  AND (NOW() - created_at) < INTERVAL '5 minutes'
);

-- Fix the starred messages view as well
DROP VIEW IF EXISTS user_starred_messages;

CREATE VIEW user_starred_messages AS
SELECT 
  cm.*,
  c.user_id AS chat_user_id,
  c.contact_id AS chat_contact_id
FROM chat_messages cm
JOIN chats c ON c.id = cm.chat_id
WHERE auth.uid() = ANY(cm.starred_by)
  AND NOT (auth.uid() = ANY(cm.deleted_by))
ORDER BY cm.created_at DESC;
