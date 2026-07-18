-- ============================================================================
-- LenDen Database Schema - Functions & Triggers
-- Version: 1.0
-- Description: Database functions, triggers, and scheduled jobs
-- ============================================================================

-- ============================================================================
-- TIMESTAMP UPDATE FUNCTIONS
-- ============================================================================

-- Function to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Apply trigger to relevant tables
CREATE TRIGGER update_users_updated_at
BEFORE UPDATE ON users
FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_items_updated_at
BEFORE UPDATE ON items
FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER update_credit_settings_updated_at
BEFORE UPDATE ON credit_settings
FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================================
-- CHAT MANAGEMENT FUNCTIONS
-- ============================================================================

-- Function to update chat last_message
CREATE OR REPLACE FUNCTION update_chat_last_message()
RETURNS TRIGGER AS $$
BEGIN
  UPDATE chats
  SET last_message = NEW.content,
      last_message_at = NEW.created_at
  WHERE id = NEW.chat_id;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_chat_on_message
AFTER INSERT ON messages
FOR EACH ROW EXECUTE FUNCTION update_chat_last_message();

-- ============================================================================
-- MESSAGE CLEANUP FUNCTIONS
-- ============================================================================

-- Function to auto-cleanup old messages (run daily)
CREATE OR REPLACE FUNCTION cleanup_old_messages()
RETURNS void AS $$
DECLARE
  deleted_count INTEGER;
BEGIN
  -- Delete text messages older than 90 days
  DELETE FROM messages
  WHERE created_at < NOW() - INTERVAL '90 days'
  AND message_type = 'text';
  
  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  
  RAISE NOTICE 'Deleted % old text messages', deleted_count;
  
  -- Keep structured messages (rfq, quote, po, dc, invoice) for 1 year
  DELETE FROM messages
  WHERE created_at < NOW() - INTERVAL '1 year'
  AND message_type IN ('rfq', 'quote', 'po', 'dc', 'invoice');
  
  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  
  RAISE NOTICE 'Deleted % old structured messages', deleted_count;
END;
$$ LANGUAGE plpgsql;

-- Schedule cleanup to run daily at 2 AM
SELECT cron.schedule(
  'cleanup-old-messages',
  '0 2 * * *',
  'SELECT cleanup_old_messages();'
);

-- ============================================================================
-- NUMBER GENERATION FUNCTIONS
-- ============================================================================

-- Function to generate unique numbers with prefix
CREATE OR REPLACE FUNCTION generate_unique_number(prefix TEXT)
RETURNS TEXT AS $$
DECLARE
  current_date TEXT;
  random_suffix TEXT;
BEGIN
  current_date := TO_CHAR(NOW(), 'YYYYMMDD');
  random_suffix := LPAD(FLOOR(RANDOM() * 10000)::TEXT, 4, '0');
  RETURN prefix || current_date || random_suffix;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- AUTO-GENERATE DOCUMENT NUMBERS
-- ============================================================================

-- Auto-generate RFQ numbers
CREATE OR REPLACE FUNCTION set_rfq_number()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.rfq_number IS NULL OR NEW.rfq_number = '' THEN
    NEW.rfq_number := generate_unique_number('RFQ');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER set_rfq_number_trigger
BEFORE INSERT ON rfqs
FOR EACH ROW EXECUTE FUNCTION set_rfq_number();

-- Auto-generate quote numbers
CREATE OR REPLACE FUNCTION set_quote_number()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.quote_number IS NULL OR NEW.quote_number = '' THEN
    NEW.quote_number := generate_unique_number('QT');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER set_quote_number_trigger
BEFORE INSERT ON quotes
FOR EACH ROW EXECUTE FUNCTION set_quote_number();

-- Auto-generate PO numbers
CREATE OR REPLACE FUNCTION set_po_number()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.po_number IS NULL OR NEW.po_number = '' THEN
    NEW.po_number := generate_unique_number('PO');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER set_po_number_trigger
BEFORE INSERT ON purchase_orders
FOR EACH ROW EXECUTE FUNCTION set_po_number();

-- Auto-generate DC numbers
CREATE OR REPLACE FUNCTION set_dc_number()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.dc_number IS NULL OR NEW.dc_number = '' THEN
    NEW.dc_number := generate_unique_number('DC');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER set_dc_number_trigger
BEFORE INSERT ON delivery_challans
FOR EACH ROW EXECUTE FUNCTION set_dc_number();

-- Auto-generate invoice numbers
CREATE OR REPLACE FUNCTION set_invoice_number()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.invoice_number IS NULL OR NEW.invoice_number = '' THEN
    NEW.invoice_number := generate_unique_number('INV');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER set_invoice_number_trigger
BEFORE INSERT ON invoices
FOR EACH ROW EXECUTE FUNCTION set_invoice_number();

-- Auto-generate payment numbers
CREATE OR REPLACE FUNCTION set_payment_number()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.payment_number IS NULL OR NEW.payment_number = '' THEN
    NEW.payment_number := generate_unique_number('PAY');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER set_payment_number_trigger
BEFORE INSERT ON payments
FOR EACH ROW EXECUTE FUNCTION set_payment_number();

-- ============================================================================
-- PAYMENT & INVOICE MANAGEMENT FUNCTIONS
-- ============================================================================

-- Function to update invoice paid amount and status when payment is confirmed
CREATE OR REPLACE FUNCTION update_invoice_on_payment()
RETURNS TRIGGER AS $$
DECLARE
  payment_rec RECORD;
  invoice_rec RECORD;
  total_allocated DECIMAL(12,2);
BEGIN
  -- Only process when payment status changes to 'confirmed'
  IF NEW.status = 'confirmed' AND (OLD.status IS NULL OR OLD.status != 'confirmed') THEN
    
    -- Get payment details
    SELECT * INTO payment_rec FROM payments WHERE id = NEW.id;
    
    -- Update each invoice linked to this payment
    FOR invoice_rec IN
      SELECT invoice_id, allocated_amount
      FROM payment_invoices
      WHERE payment_id = NEW.id
    LOOP
      -- Add allocated amount to invoice paid_amount
      UPDATE invoices
      SET paid_amount = paid_amount + invoice_rec.allocated_amount,
          status = CASE
            WHEN paid_amount + invoice_rec.allocated_amount >= total_amount THEN 'paid'
            WHEN paid_amount + invoice_rec.allocated_amount > 0 THEN 'partially_paid'
            ELSE status
          END
      WHERE id = invoice_rec.invoice_id;
    END LOOP;
    
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_invoice_on_payment_trigger
AFTER UPDATE ON payments
FOR EACH ROW EXECUTE FUNCTION update_invoice_on_payment();

-- ============================================================================
-- INVOICE OVERDUE CHECK FUNCTION
-- ============================================================================

-- Function to mark invoices as overdue
CREATE OR REPLACE FUNCTION mark_overdue_invoices()
RETURNS void AS $$
BEGIN
  UPDATE invoices
  SET status = 'overdue'
  WHERE status IN ('unpaid', 'partially_paid')
  AND due_date < CURRENT_DATE;
END;
$$ LANGUAGE plpgsql;

-- Schedule to run daily at 1 AM
SELECT cron.schedule(
  'mark-overdue-invoices',
  '0 1 * * *',
  'SELECT mark_overdue_invoices();'
);

-- ============================================================================
-- DELIVERY TRACKING FUNCTIONS
-- ============================================================================

-- Function to update PO delivered quantity when DC is confirmed
CREATE OR REPLACE FUNCTION update_po_delivered_quantity()
RETURNS TRIGGER AS $$
BEGIN
  -- Only process when DC status changes to 'delivered'
  IF NEW.status = 'delivered' AND (OLD.status IS NULL OR OLD.status != 'delivered') THEN
    
    -- Update delivered quantity for each PO item in this DC
    UPDATE po_items
    SET delivered_quantity = delivered_quantity + dc_items.quantity
    FROM dc_items
    WHERE dc_items.dc_id = NEW.id
    AND po_items.id = dc_items.po_item_id;
    
    -- Check if PO is fully delivered and update status
    UPDATE purchase_orders po
    SET status = CASE
      WHEN NOT EXISTS (
        SELECT 1 FROM po_items
        WHERE po_id = po.id
        AND delivered_quantity < quantity
      ) THEN 'completed'
      ELSE 'in_progress'
    END
    WHERE id = NEW.po_id;
    
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_po_delivered_quantity_trigger
AFTER UPDATE ON delivery_challans
FOR EACH ROW EXECUTE FUNCTION update_po_delivered_quantity();

-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================

-- Function to get outstanding amount for a buyer-vendor relationship
CREATE OR REPLACE FUNCTION get_outstanding_amount(
  p_buyer_id UUID,
  p_vendor_id UUID
)
RETURNS DECIMAL(12,2) AS $$
DECLARE
  outstanding DECIMAL(12,2);
BEGIN
  SELECT COALESCE(SUM(total_amount - paid_amount), 0)
  INTO outstanding
  FROM invoices
  WHERE buyer_id = p_buyer_id
  AND vendor_id = p_vendor_id
  AND status IN ('unpaid', 'partially_paid', 'overdue');
  
  RETURN outstanding;
END;
$$ LANGUAGE plpgsql;

-- Function to get credit utilization percentage
CREATE OR REPLACE FUNCTION get_credit_utilization(
  p_buyer_id UUID,
  p_vendor_id UUID
)
RETURNS DECIMAL(5,2) AS $$
DECLARE
  credit_limit DECIMAL(12,2);
  outstanding DECIMAL(12,2);
  utilization DECIMAL(5,2);
BEGIN
  -- Get credit limit
  SELECT cs.credit_limit INTO credit_limit
  FROM credit_settings cs
  WHERE cs.buyer_id = p_buyer_id
  AND cs.vendor_id = p_vendor_id;
  
  -- If no credit settings, return 0
  IF credit_limit IS NULL OR credit_limit = 0 THEN
    RETURN 0;
  END IF;
  
  -- Get outstanding amount
  outstanding := get_outstanding_amount(p_buyer_id, p_vendor_id);
  
  -- Calculate utilization percentage
  utilization := (outstanding / credit_limit) * 100;
  
  RETURN LEAST(utilization, 100); -- Cap at 100%
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- ANALYTICS FUNCTIONS
-- ============================================================================

-- Function to get vendor statistics
CREATE OR REPLACE FUNCTION get_vendor_stats(p_vendor_id UUID)
RETURNS TABLE (
  total_orders BIGINT,
  total_revenue DECIMAL(12,2),
  total_outstanding DECIMAL(12,2),
  active_buyers BIGINT,
  total_items BIGINT
) AS $$
BEGIN
  RETURN QUERY
  SELECT
    (SELECT COUNT(*) FROM purchase_orders WHERE vendor_id = p_vendor_id) as total_orders,
    (SELECT COALESCE(SUM(total_amount), 0) FROM invoices WHERE vendor_id = p_vendor_id AND status = 'paid') as total_revenue,
    (SELECT COALESCE(SUM(total_amount - paid_amount), 0) FROM invoices WHERE vendor_id = p_vendor_id AND status IN ('unpaid', 'partially_paid', 'overdue')) as total_outstanding,
    (SELECT COUNT(DISTINCT buyer_id) FROM purchase_orders WHERE vendor_id = p_vendor_id) as active_buyers,
    (SELECT COUNT(*) FROM items WHERE vendor_id = p_vendor_id) as total_items;
END;
$$ LANGUAGE plpgsql;

-- Function to get buyer statistics
CREATE OR REPLACE FUNCTION get_buyer_stats(p_buyer_id UUID)
RETURNS TABLE (
  total_orders BIGINT,
  total_spent DECIMAL(12,2),
  total_outstanding DECIMAL(12,2),
  active_vendors BIGINT
) AS $$
BEGIN
  RETURN QUERY
  SELECT
    (SELECT COUNT(*) FROM purchase_orders WHERE buyer_id = p_buyer_id) as total_orders,
    (SELECT COALESCE(SUM(total_amount), 0) FROM invoices WHERE buyer_id = p_buyer_id AND status = 'paid') as total_spent,
    (SELECT COALESCE(SUM(total_amount - paid_amount), 0) FROM invoices WHERE buyer_id = p_buyer_id AND status IN ('unpaid', 'partially_paid', 'overdue')) as total_outstanding,
    (SELECT COUNT(DISTINCT vendor_id) FROM purchase_orders WHERE buyer_id = p_buyer_id) as active_vendors;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- CLEANUP OLD OTP RECORDS
-- ============================================================================

-- Function to cleanup expired OTP records
CREATE OR REPLACE FUNCTION cleanup_old_otps()
RETURNS void AS $$
DECLARE
  deleted_count INTEGER;
BEGIN
  DELETE FROM otp_verifications
  WHERE expires_at < NOW() - INTERVAL '1 day';
  
  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  
  RAISE NOTICE 'Deleted % expired OTP records', deleted_count;
END;
$$ LANGUAGE plpgsql;

-- Schedule to run every 6 hours
SELECT cron.schedule(
  'cleanup-old-otps',
  '0 */6 * * *',
  'SELECT cleanup_old_otps();'
);

-- ============================================================================
-- INSERT DEFAULT DATA
-- ============================================================================

-- Insert default categories
INSERT INTO categories (name, icon) VALUES
  ('Cement', 'cement_icon'),
  ('Steel & Iron', 'steel_icon'),
  ('Pipes & Fittings', 'pipe_icon'),
  ('Bricks & Blocks', 'brick_icon'),
  ('Sand & Aggregates', 'sand_icon'),
  ('Tiles & Marbles', 'tile_icon'),
  ('Paint & Hardware', 'paint_icon'),
  ('Electrical', 'electrical_icon'),
  ('Plumbing', 'plumbing_icon'),
  ('Other', 'other_icon')
ON CONFLICT DO NOTHING;

-- ============================================================================
-- COMMENTS
-- ============================================================================

-- Database functions and triggers created successfully
-- Schema setup complete!
-- 
-- Next steps:
-- 1. Deploy Supabase Edge Functions (send-otp, verify-otp)
-- 2. Configure environment variables
-- 3. Test authentication flow
-- 4. Start building Flutter app features
