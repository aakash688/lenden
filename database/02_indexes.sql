-- ============================================================================
-- LenDen Database Schema - Indexes
-- Version: 1.0
-- Description: Performance indexes for efficient queries
-- ============================================================================

-- ============================================================================
-- USER INDEXES
-- ============================================================================

CREATE INDEX idx_users_phone ON users(phone);
CREATE INDEX idx_users_role_status ON users(role, status);
CREATE INDEX idx_users_role ON users(role);
CREATE INDEX idx_users_status ON users(status);
CREATE INDEX idx_users_created_at ON users(created_at DESC);

-- ============================================================================
-- OTP INDEXES
-- ============================================================================

CREATE INDEX idx_otp_phone ON otp_verifications(phone);
CREATE INDEX idx_otp_expires_at ON otp_verifications(expires_at);
CREATE INDEX idx_otp_phone_verified ON otp_verifications(phone, verified);

-- ============================================================================
-- VENDOR UPGRADE REQUESTS INDEXES
-- ============================================================================

CREATE INDEX idx_vendor_requests_user_id ON vendor_upgrade_requests(user_id);
CREATE INDEX idx_vendor_requests_status ON vendor_upgrade_requests(status);
CREATE INDEX idx_vendor_requests_created_at ON vendor_upgrade_requests(created_at DESC);

-- ============================================================================
-- CONTACTS INDEXES
-- ============================================================================

CREATE INDEX idx_contacts_user_id ON contacts(user_id);
CREATE INDEX idx_contacts_contact_id ON contacts(contact_id);
CREATE INDEX idx_contacts_created_at ON contacts(created_at DESC);

-- ============================================================================
-- CATALOG INDEXES
-- ============================================================================

CREATE INDEX idx_items_vendor_id ON items(vendor_id);
CREATE INDEX idx_items_category_id ON items(category_id);
CREATE INDEX idx_items_stock_status ON items(stock_status);
CREATE INDEX idx_items_vendor_stock ON items(vendor_id, stock_status);
CREATE INDEX idx_items_created_at ON items(created_at DESC);
CREATE INDEX idx_items_name ON items(name);

-- ============================================================================
-- CHAT INDEXES
-- ============================================================================

CREATE INDEX idx_chats_user1_id ON chats(user1_id);
CREATE INDEX idx_chats_user2_id ON chats(user2_id);
CREATE INDEX idx_chats_users ON chats(user1_id, user2_id);
CREATE INDEX idx_chats_last_message_at ON chats(last_message_at DESC);

CREATE INDEX idx_messages_chat_id ON messages(chat_id);
CREATE INDEX idx_messages_sender_id ON messages(sender_id);
CREATE INDEX idx_messages_created_at ON messages(created_at DESC);
CREATE INDEX idx_messages_chat_created ON messages(chat_id, created_at DESC);
CREATE INDEX idx_messages_type ON messages(message_type);
CREATE INDEX idx_messages_read_at ON messages(read_at);

-- ============================================================================
-- RFQ INDEXES
-- ============================================================================

CREATE INDEX idx_rfqs_buyer_id ON rfqs(buyer_id);
CREATE INDEX idx_rfqs_vendor_id ON rfqs(vendor_id);
CREATE INDEX idx_rfqs_status ON rfqs(status);
CREATE INDEX idx_rfqs_vendor_status ON rfqs(vendor_id, status);
CREATE INDEX idx_rfqs_buyer_status ON rfqs(buyer_id, status);
CREATE INDEX idx_rfqs_created_at ON rfqs(created_at DESC);
CREATE INDEX idx_rfqs_number ON rfqs(rfq_number);

CREATE INDEX idx_rfq_items_rfq_id ON rfq_items(rfq_id);
CREATE INDEX idx_rfq_items_item_id ON rfq_items(item_id);

-- ============================================================================
-- QUOTE INDEXES
-- ============================================================================

CREATE INDEX idx_quotes_rfq_id ON quotes(rfq_id);
CREATE INDEX idx_quotes_vendor_id ON quotes(vendor_id);
CREATE INDEX idx_quotes_buyer_id ON quotes(buyer_id);
CREATE INDEX idx_quotes_status ON quotes(status);
CREATE INDEX idx_quotes_vendor_status ON quotes(vendor_id, status);
CREATE INDEX idx_quotes_buyer_status ON quotes(buyer_id, status);
CREATE INDEX idx_quotes_created_at ON quotes(created_at DESC);
CREATE INDEX idx_quotes_number ON quotes(quote_number);

CREATE INDEX idx_quote_items_quote_id ON quote_items(quote_id);
CREATE INDEX idx_quote_items_item_id ON quote_items(item_id);

-- ============================================================================
-- PURCHASE ORDER INDEXES
-- ============================================================================

CREATE INDEX idx_pos_quote_id ON purchase_orders(quote_id);
CREATE INDEX idx_pos_vendor_id ON purchase_orders(vendor_id);
CREATE INDEX idx_pos_buyer_id ON purchase_orders(buyer_id);
CREATE INDEX idx_pos_status ON purchase_orders(status);
CREATE INDEX idx_pos_vendor_status ON purchase_orders(vendor_id, status);
CREATE INDEX idx_pos_buyer_status ON purchase_orders(buyer_id, status);
CREATE INDEX idx_pos_created_at ON purchase_orders(created_at DESC);
CREATE INDEX idx_pos_number ON purchase_orders(po_number);

CREATE INDEX idx_po_items_po_id ON po_items(po_id);
CREATE INDEX idx_po_items_item_id ON po_items(item_id);

-- ============================================================================
-- DELIVERY CHALLAN INDEXES
-- ============================================================================

CREATE INDEX idx_dcs_po_id ON delivery_challans(po_id);
CREATE INDEX idx_dcs_vendor_id ON delivery_challans(vendor_id);
CREATE INDEX idx_dcs_buyer_id ON delivery_challans(buyer_id);
CREATE INDEX idx_dcs_status ON delivery_challans(status);
CREATE INDEX idx_dcs_vendor_status ON delivery_challans(vendor_id, status);
CREATE INDEX idx_dcs_buyer_status ON delivery_challans(buyer_id, status);
CREATE INDEX idx_dcs_created_at ON delivery_challans(created_at DESC);
CREATE INDEX idx_dcs_number ON delivery_challans(dc_number);

CREATE INDEX idx_dc_items_dc_id ON dc_items(dc_id);
CREATE INDEX idx_dc_items_po_item_id ON dc_items(po_item_id);
CREATE INDEX idx_dc_items_item_id ON dc_items(item_id);

-- ============================================================================
-- INVOICE INDEXES
-- ============================================================================

CREATE INDEX idx_invoices_po_id ON invoices(po_id);
CREATE INDEX idx_invoices_dc_id ON invoices(dc_id);
CREATE INDEX idx_invoices_vendor_id ON invoices(vendor_id);
CREATE INDEX idx_invoices_buyer_id ON invoices(buyer_id);
CREATE INDEX idx_invoices_status ON invoices(status);
CREATE INDEX idx_invoices_vendor_status ON invoices(vendor_id, status);
CREATE INDEX idx_invoices_buyer_status ON invoices(buyer_id, status);
CREATE INDEX idx_invoices_buyer_vendor ON invoices(buyer_id, vendor_id);
CREATE INDEX idx_invoices_due_date ON invoices(due_date);
CREATE INDEX idx_invoices_created_at ON invoices(created_at DESC);
CREATE INDEX idx_invoices_number ON invoices(invoice_number);

CREATE INDEX idx_invoice_items_invoice_id ON invoice_items(invoice_id);
CREATE INDEX idx_invoice_items_item_id ON invoice_items(item_id);

-- ============================================================================
-- PAYMENT INDEXES
-- ============================================================================

CREATE INDEX idx_payments_buyer_id ON payments(buyer_id);
CREATE INDEX idx_payments_vendor_id ON payments(vendor_id);
CREATE INDEX idx_payments_status ON payments(status);
CREATE INDEX idx_payments_buyer_status ON payments(buyer_id, status);
CREATE INDEX idx_payments_vendor_status ON payments(vendor_id, status);
CREATE INDEX idx_payments_created_at ON payments(created_at DESC);
CREATE INDEX idx_payments_number ON payments(payment_number);

CREATE INDEX idx_payment_invoices_payment_id ON payment_invoices(payment_id);
CREATE INDEX idx_payment_invoices_invoice_id ON payment_invoices(invoice_id);

-- ============================================================================
-- CREDIT SETTINGS INDEXES
-- ============================================================================

CREATE INDEX idx_credit_vendor_id ON credit_settings(vendor_id);
CREATE INDEX idx_credit_buyer_id ON credit_settings(buyer_id);
CREATE INDEX idx_credit_vendor_buyer ON credit_settings(vendor_id, buyer_id);

-- ============================================================================
-- NOTIFICATION INDEXES
-- ============================================================================

CREATE INDEX idx_notifications_user_id ON notifications(user_id);
CREATE INDEX idx_notifications_user_read ON notifications(user_id, read_at);
CREATE INDEX idx_notifications_type ON notifications(type);
CREATE INDEX idx_notifications_created_at ON notifications(created_at DESC);

-- ============================================================================
-- COMMENTS
-- ============================================================================

-- Indexes created successfully for optimal query performance
-- Execute 03_rls_policies.sql next for Row Level Security
