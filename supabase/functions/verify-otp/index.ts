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

    const { phone, otp } = await req.json();

    if (!phone || !otp) {
      return new Response(
        JSON.stringify({ error: "Phone number and OTP are required" }),
        { 
          status: 400, 
          headers: { ...corsHeaders, "Content-Type": "application/json" } 
        }
      );
    }

    const supabase = createClient(supabaseUrl, supabaseKey);

    // Verify OTP
    const { data: verification, error: verifyError } = await supabase
      .from("otp_verifications")
      .select("*")
      .eq("phone", phone)
      .eq("otp", otp)
      .eq("verified", false)
      .gt("expires_at", new Date().toISOString())
      .order("created_at", { ascending: false })
      .limit(1)
      .single();

    if (verifyError || !verification) {
      console.log("OTP verification failed:", verifyError);
      return new Response(
        JSON.stringify({ 
          error: "Invalid or expired OTP. Please request a new one." 
        }),
        { 
          status: 400, 
          headers: { ...corsHeaders, "Content-Type": "application/json" } 
        }
      );
    }

    // Mark OTP as verified
    await supabase
      .from("otp_verifications")
      .update({ verified: true })
      .eq("id", verification.id);

    // Check if user already exists
    const { data: existingUser, error: userError } = await supabase
      .from("users")
      .select("*")
      .eq("phone", phone)
      .maybeSingle();

    let user = existingUser;
    let isNewUser = false;

    // Create user if doesn't exist
    if (!existingUser) {
      const { data: newUser, error: createError } = await supabase
        .from("users")
        .insert({
          phone: phone,
          role: "buyer", // Default role
          status: "active",
        })
        .select()
        .single();

      if (createError) {
        console.error("Error creating user:", createError);
        throw new Error("Failed to create user account");
      }

      user = newUser;
      isNewUser = true;
    }

    // Create or get auth user (for Supabase Auth integration)
    const virtualEmail = `${phone.replace("+", "")}@lenden.app`;
    
    // Try to sign in first
    let authUser = null;
    const { data: signInData, error: signInError } = await supabase.auth.signInWithPassword({
      email: virtualEmail,
      password: phone, // Using phone as password for simplicity
    });

    if (signInError) {
      // If sign in fails, create auth user
      const { data: authData, error: authError } = await supabase.auth.admin.createUser({
        email: virtualEmail,
        password: phone,
        email_confirm: true,
        user_metadata: {
          phone: phone,
          user_id: user.id,
        },
      });

      if (authError) {
        console.error("Error creating auth user:", authError);
        // Continue anyway - user exists in database
      } else {
        authUser = authData.user;
      }
    } else {
      authUser = signInData.user;
    }

    // Generate session token
    const { data: sessionData, error: sessionError } = await supabase.auth.admin.generateLink({
      type: 'magiclink',
      email: virtualEmail,
    });

    if (sessionError) {
      console.error("Error generating session:", sessionError);
    }

    console.log("User verified successfully:", user.id);

    return new Response(
      JSON.stringify({
        success: true,
        user: {
          id: user.id,
          phone: user.phone,
          role: user.role,
          status: user.status,
          business_name: user.business_name,
          owner_name: user.owner_name,
          profile_photo_url: user.profile_photo_url,
        },
        isNewUser: isNewUser,
        session: sessionData,
      }),
      { 
        status: 200, 
        headers: { ...corsHeaders, "Content-Type": "application/json" } 
      }
    );

  } catch (error) {
    console.error("Error in verify-otp function:", error);
    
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
