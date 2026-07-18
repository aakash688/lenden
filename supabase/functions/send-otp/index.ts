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
    const fast2smsApiKey = Deno.env.get("FAST2SMS_API_KEY")!;

    const { phone } = await req.json();

    // Validate phone number (Indian format)
    if (!phone || !/^\+91\d{10}$/.test(phone)) {
      return new Response(
        JSON.stringify({ error: "Invalid phone number. Format: +919876543210" }),
        { 
          status: 400, 
          headers: { ...corsHeaders, "Content-Type": "application/json" } 
        }
      );
    }

    // Generate 6-digit OTP
    const otp = Math.floor(100000 + Math.random() * 900000).toString();

    // Store OTP in database with 5-minute expiry
    const supabase = createClient(supabaseUrl, supabaseKey);
    const { error: dbError } = await supabase
      .from("otp_verifications")
      .insert({
        phone: phone,
        otp: otp,
        expires_at: new Date(Date.now() + 5 * 60000).toISOString(), // 5 minutes
        verified: false,
      });

    if (dbError) {
      console.error("Database error:", dbError);
      throw new Error("Failed to store OTP");
    }

    // Send OTP via Fast2SMS
    const phoneWithoutPrefix = phone.replace("+91", "");
    
    const fast2smsResponse = await fetch("https://www.fast2sms.com/dev/bulkV2", {
      method: "POST",
      headers: {
        "authorization": fast2smsApiKey,
        "content-type": "application/json",
      },
      body: JSON.stringify({
        route: "otp",
        variables_values: otp,
        numbers: phoneWithoutPrefix,
      }),
    });

    const fast2smsData = await fast2smsResponse.json();

    if (!fast2smsResponse.ok || !fast2smsData.return) {
      console.error("Fast2SMS error:", fast2smsData);
      
      // Delete the OTP from database if SMS failed
      await supabase
        .from("otp_verifications")
        .delete()
        .eq("phone", phone)
        .eq("otp", otp);
      
      throw new Error("Failed to send OTP via SMS");
    }

    console.log("OTP sent successfully to", phoneWithoutPrefix);

    return new Response(
      JSON.stringify({ 
        success: true, 
        message: "OTP sent successfully",
        // For development/testing - remove in production
        ...(Deno.env.get("ENVIRONMENT") === "development" && { otp })
      }),
      { 
        status: 200, 
        headers: { ...corsHeaders, "Content-Type": "application/json" } 
      }
    );

  } catch (error) {
    console.error("Error in send-otp function:", error);
    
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
