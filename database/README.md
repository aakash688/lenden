# LenDen Database Schema

This folder contains the complete database schema for the LenDen B2B Commerce Platform.

## Overview

The database consists of:
- **18 tables** for users, catalog, chats, orders, invoices, payments, and more
- **Performance indexes** for efficient queries
- **Row Level Security (RLS) policies** for data isolation and security
- **Database functions and triggers** for automation
- **Scheduled jobs** for cleanup and maintenance

## File Execution Order

Execute the SQL files in Supabase SQL Editor in this exact order:

1. **01_tables.sql** - Creates all 18 core tables
2. **02_indexes.sql** - Adds performance indexes
3. **03_rls_policies.sql** - Implements Row Level Security policies
4. **04_functions_triggers.sql** - Creates functions, triggers, and scheduled jobs

## How to Execute

### Method 1: Supabase Dashboard (Recommended)

1. Go to your Supabase project dashboard
2. Navigate to **SQL Editor** in the left sidebar
3. Click **New Query**
4. Copy and paste the contents of `01_tables.sql`
5. Click **Run** (or press Ctrl/Cmd + Enter)
6. Wait for completion (you should see success messages)
7. Repeat steps 3-6 for files 02, 03, and 04 in order

### Method 2: Supabase CLI

If you have Supabase CLI installed:

```bash
# Make sure you're in the project root directory
cd D:\Projects\Flutter\LenDen

# Link to your Supabase project (first time only)
supabase link --project-ref your-project-ref

# Execute each file in order
supabase db push --db-url "your-supabase-db-url" --file database/01_tables.sql
supabase db push --db-url "your-supabase-db-url" --file database/02_indexes.sql
supabase db push --db-url "your-supabase-db-url" --file database/03_rls_policies.sql
supabase db push --db-url "your-supabase-db-url" --file database/04_functions_triggers.sql
```

## Database Tables

### User Management
- `users` - All users (admin, vendors, buyers)
- `otp_verifications` - OTP verification records
- `vendor_upgrade_requests` - Buyer to vendor upgrade requests
- `contacts` - Vendor-buyer relationships

### Catalog
- `categories` - Product categories (cement, steel, etc.)
- `items` - Vendor catalog items

### Chat System
- `chats` - Chat conversations
- `messages` - Chat messages (90-day retention for text)

### Orders & Quotes
- `rfqs` - Request for Quotes
- `rfq_items` - RFQ line items
- `quotes` - Vendor quotes
- `quote_items` - Quote line items
- `purchase_orders` - Purchase Orders
- `po_items` - PO line items

### Delivery
- `delivery_challans` - Delivery Challans
- `dc_items` - DC line items

### Invoicing & Payments
- `invoices` - Tax invoices
- `invoice_items` - Invoice line items
- `payments` - Payment records
- `payment_invoices` - Payment-invoice mapping
- `credit_settings` - Customer credit limits and terms

### Notifications
- `notifications` - Push notifications and in-app alerts

## Key Features

### Automatic Number Generation

All documents get auto-generated unique numbers:
- RFQ: `RFQ20240109XXXX`
- Quote: `QT20240109XXXX`
- PO: `PO20240109XXXX`
- DC: `DC20240109XXXX`
- Invoice: `INV20240109XXXX`
- Payment: `PAY20240109XXXX`

### Scheduled Jobs

1. **cleanup_old_messages** - Runs daily at 2 AM
   - Deletes text messages older than 90 days
   - Keeps structured messages (RFQ, quotes, etc.) for 1 year

2. **mark_overdue_invoices** - Runs daily at 1 AM
   - Marks unpaid/partially paid invoices as overdue when past due date

3. **cleanup_old_otps** - Runs every 6 hours
   - Removes expired OTP records

### Row Level Security (RLS)

All tables have RLS enabled with policies ensuring:
- Users can only see their own data
- Vendors see their own catalog and orders
- Buyers see vendors they're connected to
- Super admins have full access
- Data isolation between vendor-buyer relationships

### Utility Functions

- `get_outstanding_amount(buyer_id, vendor_id)` - Calculate total outstanding
- `get_credit_utilization(buyer_id, vendor_id)` - Calculate credit usage %
- `get_vendor_stats(vendor_id)` - Get vendor analytics
- `get_buyer_stats(buyer_id)` - Get buyer analytics

## Verification

After executing all SQL files, verify the setup:

### Check Tables

```sql
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'public' 
ORDER BY table_name;
```

You should see 18 tables.

### Check Indexes

```sql
SELECT tablename, indexname 
FROM pg_indexes 
WHERE schemaname = 'public' 
ORDER BY tablename, indexname;
```

You should see multiple indexes per table.

### Check RLS Policies

```sql
SELECT schemaname, tablename, policyname 
FROM pg_policies 
WHERE schemaname = 'public' 
ORDER BY tablename, policyname;
```

You should see multiple policies per table.

### Check Functions

```sql
SELECT routine_name 
FROM information_schema.routines 
WHERE routine_schema = 'public' 
AND routine_type = 'FUNCTION'
ORDER BY routine_name;
```

You should see all custom functions listed.

### Check Scheduled Jobs

```sql
SELECT * FROM cron.job;
```

You should see 3 scheduled jobs:
- cleanup-old-messages
- mark-overdue-invoices
- cleanup-old-otps

### Check Categories

```sql
SELECT * FROM categories;
```

You should see 10 default categories (Cement, Steel, Pipes, etc.)

## Testing

After setup, test basic operations:

### Test User Creation

```sql
-- This will fail due to RLS (as expected - users should be created via Edge Functions)
INSERT INTO users (phone, role) VALUES ('+919876543210', 'buyer');
```

### Test Category Access

```sql
-- This should work (categories are public)
SELECT * FROM categories;
```

### Test Function

```sql
-- Test number generation
SELECT generate_unique_number('TEST');
```

Should return something like: `TEST20240109XXXX`

## Troubleshooting

### Error: "extension does not exist"

If you get errors about pg_cron or uuid-ossp:

1. Go to **Database** → **Extensions**
2. Enable:
   - uuid-ossp
   - pg_cron

### Error: "permission denied"

Make sure you're logged in as the database owner (should be automatic in Supabase dashboard).

### RLS Policies Not Working

1. Verify RLS is enabled: `SELECT * FROM pg_tables WHERE schemaname = 'public' AND rowsecurity = true;`
2. Check policies: `SELECT * FROM pg_policies WHERE schemaname = 'public';`
3. Make sure you're testing with proper authentication (auth.uid() needs to be set)

### Scheduled Jobs Not Running

1. Check if pg_cron is enabled
2. Verify jobs are created: `SELECT * FROM cron.job;`
3. Check execution logs: `SELECT * FROM cron.job_run_details ORDER BY start_time DESC LIMIT 10;`

## Migration Strategy

For future schema changes:

1. Create new migration file: `05_migration_name.sql`
2. Always use `IF NOT EXISTS` or `OR REPLACE` clauses
3. Test in development environment first
4. Create rollback script before applying to production

Example migration template:

```sql
-- Migration: Add new column
-- Date: YYYY-MM-DD
-- Description: Brief description

-- Add column if it doesn't exist
DO $$ 
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'table_name' 
        AND column_name = 'new_column'
    ) THEN
        ALTER TABLE table_name ADD COLUMN new_column VARCHAR(100);
    END IF;
END $$;

-- Rollback script (keep commented)
-- ALTER TABLE table_name DROP COLUMN new_column;
```

## Performance Optimization

Current optimizations:
- ✅ Composite indexes on frequently queried columns
- ✅ Foreign key indexes for join performance
- ✅ Date indexes for time-based queries
- ✅ Status indexes for filtering
- ✅ Text search will use default PostgreSQL full-text search (add later if needed)

## Security Best Practices

1. **Never expose Service Role Key** in client applications
2. **Always use RLS** - Every table has RLS enabled
3. **Test policies** thoroughly before production
4. **Regular backups** - Supabase does daily backups automatically
5. **Monitor query performance** - Use Supabase query analyzer

## Next Steps

After database setup is complete:

1. ✅ Database schema created
2. ⏭️ Deploy Supabase Edge Functions (send-otp, verify-otp)
3. ⏭️ Implement authentication in Flutter app
4. ⏭️ Build catalog management features
5. ⏭️ Implement chat system with local database
6. ⏭️ Build order and invoice workflows

## Support

For issues:
- Supabase Documentation: https://supabase.com/docs
- PostgreSQL Documentation: https://www.postgresql.org/docs/
- Project README: ../README.md
- Setup Guide: ../SETUP_GUIDE.md
