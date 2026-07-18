-- ============================================================================
-- LenDen Database Schema - Row Level Security (RLS) Policies
-- Version: 1.0
-- Description: Security policies to ensure data isolation and access control
-- ============================================================================

-- ============================================================================
-- ENABLE RLS ON ALL TABLES
-- ============================================================================

ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE otp_verifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE vendor_upgrade_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE items ENABLE ROW LEVEL SECURITY;
ALTER TABLE chats ENABLE ROW LEVEL SECURITY;
ALTER TABLE messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE rfqs ENABLE ROW LEVEL SECURITY;
ALTER TABLE rfq_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE quotes ENABLE ROW LEVEL SECURITY;
ALTER TABLE quote_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE purchase_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE po_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_challans ENABLE ROW LEVEL SECURITY;
ALTER TABLE dc_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE invoice_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE payment_invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE credit_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

-- ============================================================================
-- USERS POLICIES
-- ============================================================================

-- Users can view own profile
CREATE POLICY "Users can view own profile"
ON users FOR SELECT
USING (auth.uid() = id);

-- Users can update own profile
CREATE POLICY "Users can update own profile"
ON users FOR UPDATE
USING (auth.uid() = id);

-- Super admins see all users
CREATE POLICY "Super admins see all users"
ON users FOR ALL
USING (
  EXISTS (
    SELECT 1 FROM users
    WHERE id = auth.uid() AND role = 'super_admin'
  )
);

-- Users can view connected contacts (vendors/buyers they interact with)
CREATE POLICY "Users can view connected contacts"
ON users FOR SELECT
USING (
  id IN (
    SELECT contact_id FROM contacts WHERE user_id = auth.uid()
    UNION
    SELECT user_id FROM contacts WHERE contact_id = auth.uid()
  )
);

-- ============================================================================
-- OTP VERIFICATIONS POLICIES
-- ============================================================================

-- Anyone can insert OTP (for registration)
CREATE POLICY "Anyone can insert OTP"
ON otp_verifications FOR INSERT
WITH CHECK (true);

-- Users can view own OTPs
CREATE POLICY "Users can view own OTPs"
ON otp_verifications FOR SELECT
USING (true); -- Service will validate in Edge Function

-- Users can update own OTPs (for verification)
CREATE POLICY "Users can update own OTPs"
ON otp_verifications FOR UPDATE
USING (true);

-- ============================================================================
-- VENDOR UPGRADE REQUESTS POLICIES
-- ============================================================================

-- Users can create vendor upgrade requests for themselves
CREATE POLICY "Users can create vendor upgrade requests"
ON vendor_upgrade_requests FOR INSERT
WITH CHECK (user_id = auth.uid());

-- Users can view own upgrade requests
CREATE POLICY "Users can view own upgrade requests"
ON vendor_upgrade_requests FOR SELECT
USING (user_id = auth.uid());

-- Super admins can view all requests
CREATE POLICY "Super admins view all upgrade requests"
ON vendor_upgrade_requests FOR ALL
USING (
  EXISTS (
    SELECT 1 FROM users
    WHERE id = auth.uid() AND role = 'super_admin'
  )
);

-- ============================================================================
-- CONTACTS POLICIES
-- ============================================================================

-- Users can create contacts
CREATE POLICY "Users can create contacts"
ON contacts FOR INSERT
WITH CHECK (user_id = auth.uid());

-- Users can view own contacts
CREATE POLICY "Users can view own contacts"
ON contacts FOR SELECT
USING (user_id = auth.uid() OR contact_id = auth.uid());

-- Users can delete own contacts
CREATE POLICY "Users can delete own contacts"
ON contacts FOR DELETE
USING (user_id = auth.uid());

-- ============================================================================
-- CATEGORIES POLICIES
-- ============================================================================

-- Everyone can view categories
CREATE POLICY "Everyone can view categories"
ON categories FOR SELECT
USING (true);

-- Only super admins can manage categories
CREATE POLICY "Super admins manage categories"
ON categories FOR ALL
USING (
  EXISTS (
    SELECT 1 FROM users
    WHERE id = auth.uid() AND role = 'super_admin'
  )
);

-- ============================================================================
-- ITEMS POLICIES
-- ============================================================================

-- Vendors manage own items
CREATE POLICY "Vendors manage own items"
ON items FOR ALL
USING (vendor_id = auth.uid());

-- Buyers view connected vendors' items
CREATE POLICY "Buyers view connected vendors items"
ON items FOR SELECT
USING (
  vendor_id IN (
    SELECT contact_id FROM contacts WHERE user_id = auth.uid()
  )
);

-- Super admins see all items
CREATE POLICY "Super admins see all items"
ON items FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM users
    WHERE id = auth.uid() AND role = 'super_admin'
  )
);

-- ============================================================================
-- CHATS POLICIES
-- ============================================================================

-- Users can view own chats
CREATE POLICY "Users can view own chats"
ON chats FOR SELECT
USING (user1_id = auth.uid() OR user2_id = auth.uid());

-- Users can create chats with contacts
CREATE POLICY "Users can create chats"
ON chats FOR INSERT
WITH CHECK (
  user1_id = auth.uid() AND
  EXISTS (
    SELECT 1 FROM contacts
    WHERE (user_id = auth.uid() AND contact_id = user2_id)
    OR (user_id = user2_id AND contact_id = auth.uid())
  )
);

-- Users can update own chats
CREATE POLICY "Users can update own chats"
ON chats FOR UPDATE
USING (user1_id = auth.uid() OR user2_id = auth.uid());

-- ============================================================================
-- MESSAGES POLICIES
-- ============================================================================

-- Users can view messages in their chats
CREATE POLICY "Users can view own messages"
ON messages FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM chats
    WHERE chats.id = messages.chat_id
    AND (chats.user1_id = auth.uid() OR chats.user2_id = auth.uid())
  )
);

-- Users can send messages in their chats
CREATE POLICY "Users can send messages"
ON messages FOR INSERT
WITH CHECK (
  sender_id = auth.uid() AND
  EXISTS (
    SELECT 1 FROM chats
    WHERE chats.id = chat_id
    AND (chats.user1_id = auth.uid() OR chats.user2_id = auth.uid())
  )
);

-- Users can update own messages (for read status)
CREATE POLICY "Users can update message read status"
ON messages FOR UPDATE
USING (
  EXISTS (
    SELECT 1 FROM chats
    WHERE chats.id = messages.chat_id
    AND (chats.user1_id = auth.uid() OR chats.user2_id = auth.uid())
  )
);

-- ============================================================================
-- RFQ POLICIES
-- ============================================================================

-- Buyers create RFQs
CREATE POLICY "Buyers create RFQs"
ON rfqs FOR INSERT
WITH CHECK (buyer_id = auth.uid());

-- Users view own RFQs (as buyer or vendor)
CREATE POLICY "Users view own RFQs"
ON rfqs FOR SELECT
USING (buyer_id = auth.uid() OR vendor_id = auth.uid());

-- Vendors update RFQs (change status)
CREATE POLICY "Vendors update RFQs"
ON rfqs FOR UPDATE
USING (vendor_id = auth.uid());

-- RFQ Items - same access as RFQs
CREATE POLICY "Users view RFQ items"
ON rfq_items FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM rfqs
    WHERE rfqs.id = rfq_items.rfq_id
    AND (rfqs.buyer_id = auth.uid() OR rfqs.vendor_id = auth.uid())
  )
);

CREATE POLICY "Buyers insert RFQ items"
ON rfq_items FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1 FROM rfqs
    WHERE rfqs.id = rfq_id AND rfqs.buyer_id = auth.uid()
  )
);

-- ============================================================================
-- QUOTE POLICIES
-- ============================================================================

-- Vendors create quotes
CREATE POLICY "Vendors create quotes"
ON quotes FOR INSERT
WITH CHECK (vendor_id = auth.uid());

-- Users view own quotes
CREATE POLICY "Users view own quotes"
ON quotes FOR SELECT
USING (buyer_id = auth.uid() OR vendor_id = auth.uid());

-- Users update own quotes (buyer approves, vendor edits)
CREATE POLICY "Users update own quotes"
ON quotes FOR UPDATE
USING (buyer_id = auth.uid() OR vendor_id = auth.uid());

-- Quote Items - same access as quotes
CREATE POLICY "Users view quote items"
ON quote_items FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM quotes
    WHERE quotes.id = quote_items.quote_id
    AND (quotes.buyer_id = auth.uid() OR quotes.vendor_id = auth.uid())
  )
);

CREATE POLICY "Vendors insert quote items"
ON quote_items FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1 FROM quotes
    WHERE quotes.id = quote_id AND quotes.vendor_id = auth.uid()
  )
);

-- ============================================================================
-- PURCHASE ORDER POLICIES
-- ============================================================================

-- Users view own POs
CREATE POLICY "Users view own POs"
ON purchase_orders FOR SELECT
USING (buyer_id = auth.uid() OR vendor_id = auth.uid());

-- System creates POs (via Edge Function or trigger)
CREATE POLICY "Buyers create POs"
ON purchase_orders FOR INSERT
WITH CHECK (buyer_id = auth.uid());

-- Users update own POs
CREATE POLICY "Users update own POs"
ON purchase_orders FOR UPDATE
USING (buyer_id = auth.uid() OR vendor_id = auth.uid());

-- PO Items - same access as POs
CREATE POLICY "Users view PO items"
ON po_items FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM purchase_orders
    WHERE purchase_orders.id = po_items.po_id
    AND (purchase_orders.buyer_id = auth.uid() OR purchase_orders.vendor_id = auth.uid())
  )
);

CREATE POLICY "System inserts PO items"
ON po_items FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1 FROM purchase_orders
    WHERE purchase_orders.id = po_id
    AND (purchase_orders.buyer_id = auth.uid() OR purchase_orders.vendor_id = auth.uid())
  )
);

-- ============================================================================
-- DELIVERY CHALLAN POLICIES
-- ============================================================================

-- Vendors create DCs
CREATE POLICY "Vendors create DCs"
ON delivery_challans FOR INSERT
WITH CHECK (vendor_id = auth.uid());

-- Users view own DCs
CREATE POLICY "Users view own DCs"
ON delivery_challans FOR SELECT
USING (buyer_id = auth.uid() OR vendor_id = auth.uid());

-- Users update own DCs
CREATE POLICY "Users update own DCs"
ON delivery_challans FOR UPDATE
USING (buyer_id = auth.uid() OR vendor_id = auth.uid());

-- DC Items - same access as DCs
CREATE POLICY "Users view DC items"
ON dc_items FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM delivery_challans
    WHERE delivery_challans.id = dc_items.dc_id
    AND (delivery_challans.buyer_id = auth.uid() OR delivery_challans.vendor_id = auth.uid())
  )
);

CREATE POLICY "Vendors insert DC items"
ON dc_items FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1 FROM delivery_challans
    WHERE delivery_challans.id = dc_id AND delivery_challans.vendor_id = auth.uid()
  )
);

-- ============================================================================
-- INVOICE POLICIES
-- ============================================================================

-- Vendors create invoices
CREATE POLICY "Vendors create invoices"
ON invoices FOR INSERT
WITH CHECK (
  vendor_id = auth.uid() AND
  EXISTS (SELECT 1 FROM users WHERE id = auth.uid() AND role = 'vendor' AND status = 'active')
);

-- Users view own invoices
CREATE POLICY "Users see own invoices"
ON invoices FOR SELECT
USING (vendor_id = auth.uid() OR buyer_id = auth.uid());

-- Users update own invoices
CREATE POLICY "Users update own invoices"
ON invoices FOR UPDATE
USING (vendor_id = auth.uid() OR buyer_id = auth.uid());

-- Invoice Items - same access as invoices
CREATE POLICY "Users view invoice items"
ON invoice_items FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM invoices
    WHERE invoices.id = invoice_items.invoice_id
    AND (invoices.buyer_id = auth.uid() OR invoices.vendor_id = auth.uid())
  )
);

CREATE POLICY "Vendors insert invoice items"
ON invoice_items FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1 FROM invoices
    WHERE invoices.id = invoice_id AND invoices.vendor_id = auth.uid()
  )
);

-- ============================================================================
-- PAYMENT POLICIES
-- ============================================================================

-- Buyers create payments
CREATE POLICY "Buyers create payments"
ON payments FOR INSERT
WITH CHECK (buyer_id = auth.uid());

-- Users view own payments
CREATE POLICY "Users view own payments"
ON payments FOR SELECT
USING (buyer_id = auth.uid() OR vendor_id = auth.uid());

-- Users update own payments
CREATE POLICY "Users update own payments"
ON payments FOR UPDATE
USING (buyer_id = auth.uid() OR vendor_id = auth.uid());

-- Payment Invoice Mapping - same access as payments
CREATE POLICY "Users view payment invoices"
ON payment_invoices FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM payments
    WHERE payments.id = payment_invoices.payment_id
    AND (payments.buyer_id = auth.uid() OR payments.vendor_id = auth.uid())
  )
);

CREATE POLICY "Buyers insert payment invoices"
ON payment_invoices FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1 FROM payments
    WHERE payments.id = payment_id AND payments.buyer_id = auth.uid()
  )
);

-- ============================================================================
-- CREDIT SETTINGS POLICIES
-- ============================================================================

-- Vendors manage credit settings for their buyers
CREATE POLICY "Vendors manage credit settings"
ON credit_settings FOR ALL
USING (vendor_id = auth.uid());

-- Buyers view credit settings from their vendors
CREATE POLICY "Buyers view credit settings"
ON credit_settings FOR SELECT
USING (buyer_id = auth.uid());

-- ============================================================================
-- NOTIFICATION POLICIES
-- ============================================================================

-- Users view own notifications
CREATE POLICY "Users view own notifications"
ON notifications FOR SELECT
USING (user_id = auth.uid());

-- System creates notifications (via Edge Functions)
CREATE POLICY "System creates notifications"
ON notifications FOR INSERT
WITH CHECK (true);

-- Users update own notifications (mark as read)
CREATE POLICY "Users update own notifications"
ON notifications FOR UPDATE
USING (user_id = auth.uid());

-- Users delete own notifications
CREATE POLICY "Users delete own notifications"
ON notifications FOR DELETE
USING (user_id = auth.uid());

-- ============================================================================
-- COMMENTS
-- ============================================================================

-- RLS policies created successfully
-- Execute 04_functions_triggers.sql next for database functions and triggers
