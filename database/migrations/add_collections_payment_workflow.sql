-- Collections, payment schedules, two-step payment status, system chat messages.
-- Apply on Supabase (SQL editor or migration pipeline).

-- Widen payments.status to support pending_vendor_confirmation
ALTER TABLE payments
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

ALTER TABLE payments DROP CONSTRAINT IF EXISTS payments_status_check;
ALTER TABLE payments ADD CONSTRAINT payments_status_check
  CHECK (status IN (
    'pending',
    'confirmed',
    'rejected',
    'pending_vendor_confirmation'
  ));

-- Scheduled collections (per vendor–buyer, optionally per invoice)
CREATE TABLE IF NOT EXISTS payment_schedules (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  vendor_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  buyer_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  invoice_id UUID REFERENCES invoices(id) ON DELETE SET NULL,
  scheduled_date DATE NOT NULL,
  amount DECIMAL(12,2),
  status VARCHAR(30) NOT NULL DEFAULT 'scheduled'
    CHECK (status IN (
      'scheduled',
      'completed',
      'missed',
      'rescheduled',
      'future_scheduled'
    )),
  missed_at TIMESTAMPTZ,
  next_scheduled_date DATE,
  notes TEXT,
  created_by UUID REFERENCES users(id),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_payment_schedules_vendor_date
  ON payment_schedules(vendor_id, scheduled_date);
CREATE INDEX IF NOT EXISTS idx_payment_schedules_buyer
  ON payment_schedules(buyer_id);

ALTER TABLE payment_schedules ENABLE ROW LEVEL SECURITY;

CREATE POLICY "payment_schedules_select_parties"
  ON payment_schedules FOR SELECT
  USING (auth.uid() = vendor_id OR auth.uid() = buyer_id);

CREATE POLICY "payment_schedules_vendor_insert"
  ON payment_schedules FOR INSERT
  WITH CHECK (auth.uid() = vendor_id);

CREATE POLICY "payment_schedules_vendor_update"
  ON payment_schedules FOR UPDATE
  USING (auth.uid() = vendor_id)
  WITH CHECK (auth.uid() = vendor_id);

CREATE POLICY "payment_schedules_vendor_delete"
  ON payment_schedules FOR DELETE
  USING (auth.uid() = vendor_id);

-- System / reminder messages in chat (app uses `chat_messages`)
ALTER TABLE chat_messages DROP CONSTRAINT IF EXISTS chat_messages_message_type_check;
ALTER TABLE chat_messages ADD CONSTRAINT chat_messages_message_type_check
  CHECK (message_type IN (
    'text',
    'image',
    'document',
    'rfq',
    'quote',
    'po',
    'dc',
    'invoice',
    'payment',
    'status_update',
    'system'
  ));
