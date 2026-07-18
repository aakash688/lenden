-- Admin Activity Logs Table
-- Tracks all admin actions for audit purposes

CREATE TABLE IF NOT EXISTS admin_activity_logs (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  admin_id UUID NOT NULL REFERENCES admin_users(id) ON DELETE CASCADE,
  admin_email VARCHAR(255) NOT NULL,
  action VARCHAR(50) NOT NULL,
  target_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  details JSONB,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Index for faster queries
CREATE INDEX IF NOT EXISTS idx_admin_activity_logs_admin_id ON admin_activity_logs(admin_id);
CREATE INDEX IF NOT EXISTS idx_admin_activity_logs_created_at ON admin_activity_logs(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_activity_logs_action ON admin_activity_logs(action);

-- RLS policies
ALTER TABLE admin_activity_logs ENABLE ROW LEVEL SECURITY;

-- Admins can read all logs (via service role key, no RLS needed in practice)
CREATE POLICY admin_activity_logs_select ON admin_activity_logs
  FOR SELECT
  USING (true);

-- Only allow inserts (admins insert via service role)
CREATE POLICY admin_activity_logs_insert ON admin_activity_logs
  FOR INSERT
  WITH CHECK (true);
