import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

serve(async (req) => {
  // Handle CORS preflight requests
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const fcmServerKey = Deno.env.get("FCM_SERVER_KEY")!;

    const { userId, title, body, data } = await req.json();

    if (!userId || !title || !body) {
      return new Response(
        JSON.stringify({ error: "userId, title, and body are required" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const supabase = createClient(supabaseUrl, supabaseKey);

    // Get user's FCM token
    // Note: FCM tokens should be stored in user_devices table (to be added)
    // For now, we'll create a notification record
    const { error: notifError } = await supabase
      .from("notifications")
      .insert({
        user_id: userId,
        title: title,
        body: body,
        type: data?.type || 'general',
        metadata: data || null,
      });

    if (notifError) {
      console.error("Failed to create notification record:", notifError);
    }

    // Send FCM push notification
    // Note: In production, you would fetch the user's FCM token(s) from database
    // and send to all their devices
    const fcmPayload = {
      notification: {
        title: title,
        body: body,
      },
      data: data || {},
      // To be replaced with actual user FCM tokens from database
      // For now, this is a placeholder
      to: "/topics/all_users", // Or specific user token
    };

    const fcmResponse = await fetch("https://fcm.googleapis.com/fcm/send", {
      method: "POST",
      headers: {
        "Authorization": `key=${fcmServerKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(fcmPayload),
    });

    const fcmData = await fcmResponse.json();

    if (!fcmResponse.ok) {
      console.error("FCM error:", fcmData);
      throw new Error("Failed to send push notification");
    }

    console.log("Push notification sent successfully to user:", userId);

    return new Response(
      JSON.stringify({ 
        success: true, 
        message: "Push notification sent successfully",
        fcm_response: fcmData,
      }),
      { 
        status: 200, 
        headers: { ...corsHeaders, "Content-Type": "application/json" } 
      }
    );

  } catch (error: any) {
    console.error("Error in send-push-notification function:", error);
    
    return new Response(
      JSON.stringify({ 
        error: error.message || "An unexpected error occurred" 
      }),
      { 
        status: 500, 
        headers: { ...corsHeaders, "Content-Type": "application/json" } 
      }
    );
  }
});

/* 
 * TODO: Add user_devices table to store FCM tokens
 * 
 * CREATE TABLE user_devices (
 *   id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
 *   user_id UUID REFERENCES users(id) ON DELETE CASCADE,
 *   fcm_token TEXT NOT NULL,
 *   device_type VARCHAR(20), -- 'android', 'ios', 'web'
 *   device_name VARCHAR(255),
 *   last_active TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
 *   created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
 * );
 * 
 * Then update this function to fetch FCM tokens and send to all user devices.
 */
