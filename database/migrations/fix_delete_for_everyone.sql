-- ================================================================
-- Fix: Delete for Everyone Function (Ambiguous sender_id)
-- ================================================================
-- Issue: Parameter name "sender_id" conflicts with column name
-- Solution: Qualify the column reference explicitly

CREATE OR REPLACE FUNCTION delete_message_for_everyone(
  message_id UUID,
  sender_id UUID
)
RETURNS VOID AS $$
DECLARE
  msg_record RECORD;
  time_diff INTERVAL;
BEGIN
  -- Get message details (FIX: Qualify column name to avoid ambiguity)
  SELECT chat_messages.sender_id AS msg_sender, chat_messages.created_at 
  INTO msg_record
  FROM chat_messages 
  WHERE chat_messages.id = message_id;
  
  -- Check if message exists
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Message not found';
  END IF;
  
  -- Check if sender (FIX: Use parameter explicitly)
  IF msg_record.msg_sender != delete_message_for_everyone.sender_id THEN
    RAISE EXCEPTION 'Only sender can delete for everyone';
  END IF;
  
  -- Check time limit (5 minutes)
  time_diff := NOW() - msg_record.created_at;
  IF EXTRACT(EPOCH FROM time_diff) > 300 THEN
    RAISE EXCEPTION 'Can only delete for everyone within 5 minutes';
  END IF;
  
  -- Actually delete the message permanently
  DELETE FROM chat_messages WHERE id = message_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
