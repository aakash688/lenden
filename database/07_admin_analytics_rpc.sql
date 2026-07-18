-- Admin Dashboard Analytics RPC Functions
-- These functions provide efficient aggregated metrics for the admin dashboard

-- Function: Get dashboard metrics (totals, MAU)
CREATE OR REPLACE FUNCTION rpc_admin_dashboard_metrics(
  from_ts TIMESTAMP WITH TIME ZONE DEFAULT NULL,
  to_ts TIMESTAMP WITH TIME ZONE DEFAULT NULL
)
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  result JSON;
  total_users INT;
  total_vendors INT;
  total_buyers INT;
  mau INT;
  daily_messages INT;
  weekly_messages INT;
  monthly_messages INT;
  daily_images INT;
  weekly_images INT;
  monthly_images INT;
  thirty_days_ago TIMESTAMP WITH TIME ZONE;
  seven_days_ago TIMESTAMP WITH TIME ZONE;
  one_day_ago TIMESTAMP WITH TIME ZONE;
BEGIN
  -- Set time boundaries
  thirty_days_ago := NOW() - INTERVAL '30 days';
  seven_days_ago := NOW() - INTERVAL '7 days';
  one_day_ago := NOW() - INTERVAL '1 day';
  
  -- Total users
  SELECT COUNT(*) INTO total_users FROM users;
  
  -- Total vendors
  SELECT COUNT(*) INTO total_vendors FROM users WHERE role = 'vendor';
  
  -- Total buyers
  SELECT COUNT(*) INTO total_buyers FROM users WHERE role = 'buyer';
  
  -- MAU (Monthly Active Users - users with last_seen in last 30 days)
  SELECT COUNT(*) INTO mau 
  FROM users 
  WHERE last_seen >= thirty_days_ago;
  
  -- Messages count (try chat_messages first, fallback to messages)
  BEGIN
    SELECT COUNT(*) INTO daily_messages 
    FROM chat_messages 
    WHERE created_at >= one_day_ago;
    
    SELECT COUNT(*) INTO weekly_messages 
    FROM chat_messages 
    WHERE created_at >= seven_days_ago;
    
    SELECT COUNT(*) INTO monthly_messages 
    FROM chat_messages 
    WHERE created_at >= thirty_days_ago;
  EXCEPTION
    WHEN undefined_table THEN
      -- Try messages table
      BEGIN
        SELECT COUNT(*) INTO daily_messages 
        FROM messages 
        WHERE created_at >= one_day_ago;
        
        SELECT COUNT(*) INTO weekly_messages 
        FROM messages 
        WHERE created_at >= seven_days_ago;
        
        SELECT COUNT(*) INTO monthly_messages 
        FROM messages 
        WHERE created_at >= thirty_days_ago;
      EXCEPTION
        WHEN undefined_table THEN
          daily_messages := 0;
          weekly_messages := 0;
          monthly_messages := 0;
      END;
  END;
  
  -- Images count (chat media + catalog images)
  BEGIN
    -- Chat images/documents
    SELECT COUNT(*) INTO daily_images 
    FROM chat_messages 
    WHERE created_at >= one_day_ago 
      AND message_type IN ('image', 'document');
    
    SELECT COUNT(*) INTO weekly_images 
    FROM chat_messages 
    WHERE created_at >= seven_days_ago 
      AND message_type IN ('image', 'document');
    
    SELECT COUNT(*) INTO monthly_images 
    FROM chat_messages 
    WHERE created_at >= thirty_days_ago 
      AND message_type IN ('image', 'document');
  EXCEPTION
    WHEN undefined_table THEN
      -- Try messages table
      BEGIN
        SELECT COUNT(*) INTO daily_images 
        FROM messages 
        WHERE created_at >= one_day_ago 
          AND message_type IN ('image', 'document');
        
        SELECT COUNT(*) INTO weekly_images 
        FROM messages 
        WHERE created_at >= seven_days_ago 
          AND message_type IN ('image', 'document');
        
        SELECT COUNT(*) INTO monthly_images 
        FROM messages 
        WHERE created_at >= thirty_days_ago 
          AND message_type IN ('image', 'document');
      EXCEPTION
        WHEN undefined_table THEN
          daily_images := 0;
          weekly_images := 0;
          monthly_images := 0;
      END;
  END;
  
  -- Add catalog images to counts (items with images array not empty)
  DECLARE
    catalog_images_daily INT := 0;
    catalog_images_weekly INT := 0;
    catalog_images_monthly INT := 0;
  BEGIN
    SELECT COUNT(*) INTO catalog_images_daily
    FROM items
    WHERE created_at >= one_day_ago
      AND images IS NOT NULL
      AND jsonb_array_length(images) > 0;
    
    SELECT COUNT(*) INTO catalog_images_weekly
    FROM items
    WHERE created_at >= seven_days_ago
      AND images IS NOT NULL
      AND jsonb_array_length(images) > 0;
    
    SELECT COUNT(*) INTO catalog_images_monthly
    FROM items
    WHERE created_at >= thirty_days_ago
      AND images IS NOT NULL
      AND jsonb_array_length(images) > 0;
    
    daily_images := daily_images + catalog_images_daily;
    weekly_images := weekly_images + catalog_images_weekly;
    monthly_images := monthly_images + catalog_images_monthly;
  EXCEPTION
    WHEN OTHERS THEN
      -- Ignore if items table doesn't exist or has different schema
      NULL;
  END;
  
  -- Build JSON result
  result := json_build_object(
    'total_users', total_users,
    'total_vendors', total_vendors,
    'total_buyers', total_buyers,
    'mau', mau,
    'messages', json_build_object(
      'daily', daily_messages,
      'weekly', weekly_messages,
      'monthly', monthly_messages
    ),
    'images', json_build_object(
      'daily', daily_images,
      'weekly', weekly_images,
      'monthly', monthly_images
    )
  );
  
  RETURN result;
END;
$$;

-- Function: Get recent activity (last 10 messages, last 10 images)
CREATE OR REPLACE FUNCTION rpc_admin_recent_activity()
RETURNS JSON
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  result JSON;
  recent_messages JSON;
  recent_images JSON;
BEGIN
  -- Get last 10 messages
  BEGIN
    SELECT json_agg(row_to_json(t)) INTO recent_messages
    FROM (
      SELECT 
        id,
        sender_id,
        content,
        message_type,
        created_at
      FROM chat_messages
      ORDER BY created_at DESC
      LIMIT 10
    ) t;
  EXCEPTION
    WHEN undefined_table THEN
      -- Try messages table
      BEGIN
        SELECT json_agg(row_to_json(t)) INTO recent_messages
        FROM (
          SELECT 
            id,
            sender_id,
            content,
            message_type,
            created_at
          FROM messages
          ORDER BY created_at DESC
          LIMIT 10
        ) t;
      EXCEPTION
        WHEN undefined_table THEN
          recent_messages := '[]'::JSON;
      END;
  END;
  
  -- Get last 10 images/documents from chat
  BEGIN
    SELECT json_agg(row_to_json(t)) INTO recent_images
    FROM (
      SELECT 
        id,
        sender_id,
        message_type,
        media_metadata,
        created_at
      FROM chat_messages
      WHERE message_type IN ('image', 'document')
      ORDER BY created_at DESC
      LIMIT 10
    ) t;
  EXCEPTION
    WHEN undefined_table THEN
      -- Try messages table
      BEGIN
        SELECT json_agg(row_to_json(t)) INTO recent_images
        FROM (
          SELECT 
            id,
            sender_id,
            message_type,
            metadata,
            created_at
          FROM messages
          WHERE message_type IN ('image', 'document')
          ORDER BY created_at DESC
          LIMIT 10
        ) t;
      EXCEPTION
        WHEN undefined_table THEN
          recent_images := '[]'::JSON;
      END;
  END;
  
  -- Build JSON result
  result := json_build_object(
    'recent_messages', COALESCE(recent_messages, '[]'::JSON),
    'recent_images', COALESCE(recent_images, '[]'::JSON)
  );
  
  RETURN result;
END;
$$;

-- Grant execute permissions (adjust as needed for your RLS setup)
-- GRANT EXECUTE ON FUNCTION rpc_admin_dashboard_metrics TO authenticated;
-- GRANT EXECUTE ON FUNCTION rpc_admin_recent_activity TO authenticated;

-- Note: These functions use SECURITY DEFINER to bypass RLS
-- Only call them from admin panel with service role key
