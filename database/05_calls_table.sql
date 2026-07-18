-- ============================================================================
-- CALLS TABLE - WebRTC Voice and Video Calls
-- ============================================================================

-- Calls table for tracking voice and video calls
CREATE TABLE IF NOT EXISTS calls (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  chat_id UUID REFERENCES chats(id) ON DELETE CASCADE NOT NULL,
  caller_id UUID REFERENCES users(id) ON DELETE CASCADE NOT NULL,
  callee_id UUID REFERENCES users(id) ON DELETE CASCADE NOT NULL,
  call_type VARCHAR(10) NOT NULL CHECK (call_type IN ('voice', 'video')),
  status VARCHAR(20) NOT NULL DEFAULT 'ringing' CHECK (status IN ('ringing', 'connecting', 'active', 'ended', 'missed', 'rejected', 'cancelled')),
  started_at TIMESTAMP WITH TIME ZONE,
  ended_at TIMESTAMP WITH TIME ZONE,
  duration_seconds INTEGER DEFAULT 0,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Indexes for efficient queries
CREATE INDEX IF NOT EXISTS idx_calls_chat_id ON calls(chat_id);
CREATE INDEX IF NOT EXISTS idx_calls_caller_id ON calls(caller_id);
CREATE INDEX IF NOT EXISTS idx_calls_callee_id ON calls(callee_id);
CREATE INDEX IF NOT EXISTS idx_calls_status ON calls(status);
CREATE INDEX IF NOT EXISTS idx_calls_created_at ON calls(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_calls_chat_created ON calls(chat_id, created_at DESC);

-- Enable Row Level Security
-- NOTE: RLS is currently DISABLED because the app uses anonymous auth
-- and auth.uid() doesn't match the actual user IDs from the users table.
-- TODO: Implement proper JWT-based auth or use service role key for calls
-- ALTER TABLE calls ENABLE ROW LEVEL SECURITY;

-- Helper function to check if user can create a call
-- Uses SECURITY DEFINER to bypass RLS on chats table for the check
-- Uses auth.uid() internally to get the current authenticated user
CREATE OR REPLACE FUNCTION can_create_call(p_chat_id UUID)
RETURNS BOOLEAN AS $$
BEGIN
  -- Security definer runs with the function owner's privileges
  -- Check if the current authenticated user is part of the chat
  RETURN EXISTS (
    SELECT 1 FROM chats
    WHERE id = p_chat_id
    AND (user_id = auth.uid() OR contact_id = auth.uid())
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant execute permission to authenticated users
GRANT EXECUTE ON FUNCTION can_create_call(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION can_create_call(UUID) TO anon;

-- RLS Policies: Users can view calls where they are caller or callee
CREATE POLICY "Users can view own calls"
ON calls FOR SELECT
USING (caller_id = auth.uid() OR callee_id = auth.uid());

-- Users can create calls in their chats
-- Simplified policy: caller_id must match authenticated user
CREATE POLICY "Users can create calls"
ON calls FOR INSERT
WITH CHECK (caller_id = auth.uid());

-- Users can update calls they initiated or received
CREATE POLICY "Users can update own calls"
ON calls FOR UPDATE
USING (caller_id = auth.uid() OR callee_id = auth.uid());

-- Trigger to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_calls_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_update_calls_updated_at
BEFORE UPDATE ON calls
FOR EACH ROW
EXECUTE FUNCTION update_calls_updated_at();

-- Function to auto-mark missed calls after timeout (2 minutes)
CREATE OR REPLACE FUNCTION mark_missed_calls()
RETURNS void AS $$
BEGIN
  UPDATE calls
  SET status = 'missed',
      updated_at = NOW()
  WHERE status = 'ringing'
  AND created_at < NOW() - INTERVAL '2 minutes';
END;
$$ LANGUAGE plpgsql;

-- Scheduled job to mark missed calls (runs every minute)
-- Note: Requires pg_cron extension
SELECT cron.schedule(
  'mark-missed-calls',
  '* * * * *', -- Every minute
  'SELECT mark_missed_calls();'
);

COMMENT ON TABLE calls IS 'Tracks voice and video calls between users';
COMMENT ON COLUMN calls.call_type IS 'Type of call: voice or video';
COMMENT ON COLUMN calls.status IS 'Call status: ringing, connecting, active, ended, missed, rejected, cancelled';
COMMENT ON COLUMN calls.duration_seconds IS 'Call duration in seconds (only for ended calls)';
