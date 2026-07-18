import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { create, getNumericDate } from "https://deno.land/x/djwt@v2.8/mod.ts"

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!

// FCM v1 API Configuration (from service account JSON)
const FIREBASE_PROJECT_ID = Deno.env.get('FIREBASE_PROJECT_ID') || 'lenden-appli'
const FIREBASE_CLIENT_EMAIL = Deno.env.get('FIREBASE_CLIENT_EMAIL') || 'firebase-adminsdk-fbsvc@lenden-appli.iam.gserviceaccount.com'
const FIREBASE_PRIVATE_KEY = Deno.env.get('FIREBASE_PRIVATE_KEY')!
const FCM_V1_ENDPOINT = `https://fcm.googleapis.com/v1/projects/${FIREBASE_PROJECT_ID}/messages:send`

// Create Supabase client with service role (bypasses RLS)
const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY)

interface FCMRequest {
  token: string
  title: string
  body: string
  userId: string  // Recipient user ID
  referenceId?: string
  referenceType?: string
  data?: Record<string, any>
}

// Convert PEM to ArrayBuffer (DER format)
function pemToArrayBuffer(pem: string): ArrayBuffer {
  const pemHeader = '-----BEGIN PRIVATE KEY-----'
  const pemFooter = '-----END PRIVATE KEY-----'
  
  // Normalize the PEM string - handle both \n escape sequences and actual newlines
  let normalizedPem = pem.trim()
  
  // If it contains \n escape sequences, convert them to actual newlines
  if (normalizedPem.includes('\\n')) {
    normalizedPem = normalizedPem.replace(/\\n/g, '\n')
  }
  
  // Extract the base64 content
  const pemContents = normalizedPem
    .replace(pemHeader, '')
    .replace(pemFooter, '')
    .replace(/\r\n/g, '\n')  // Handle Windows line endings
    .replace(/\r/g, '\n')   // Handle old Mac line endings
    .replace(/\n/g, '')     // Remove all newlines
    .replace(/\s/g, '')     // Remove all whitespace
  
  if (!pemContents || pemContents.length === 0) {
    throw new Error('Private key content is empty after parsing')
  }
  
  try {
    const binaryString = atob(pemContents)
    const bytes = new Uint8Array(binaryString.length)
    for (let i = 0; i < binaryString.length; i++) {
      bytes[i] = binaryString.charCodeAt(i)
    }
    return bytes.buffer
  } catch (e) {
    throw new Error(`Failed to decode base64 private key: ${e.message}. Key length: ${pemContents.length}`)
  }
}

// Generate OAuth2 access token using service account
async function getAccessToken(): Promise<string> {
  try {
    // Validate private key exists
    if (!FIREBASE_PRIVATE_KEY || FIREBASE_PRIVATE_KEY.trim().length === 0) {
      throw new Error('FIREBASE_PRIVATE_KEY environment variable is not set or empty')
    }
    
    console.log(`🔑 Private key length: ${FIREBASE_PRIVATE_KEY.length} characters`)
    console.log(`🔑 Private key starts with: ${FIREBASE_PRIVATE_KEY.substring(0, 50)}...`)
    
    // Normalize the private key - ensure it has proper format
    let keyData = FIREBASE_PRIVATE_KEY.trim()
    
    // Check if headers exist (handle both with and without dashes)
    const hasBeginHeader = keyData.includes('BEGIN PRIVATE KEY')
    const hasEndHeader = keyData.includes('END PRIVATE KEY')
    
    if (!hasBeginHeader || !hasEndHeader) {
      console.log('⚠️ Headers missing, attempting to reconstruct...')
      // Extract base64 content (remove any existing headers, newlines, whitespace)
      let base64Content = keyData
        .replace(/-----BEGIN PRIVATE KEY-----/g, '')
        .replace(/-----END PRIVATE KEY-----/g, '')
        .replace(/\\n/g, '')
        .replace(/\n/g, '')
        .replace(/\r/g, '')
        .replace(/\s/g, '')
      
      if (base64Content.length < 100) {
        throw new Error(`Private key content too short (${base64Content.length} chars). Expected ~1600+ characters. Make sure you copied the ENTIRE key from the JSON file.`)
      }
      
      // Reconstruct with proper headers and \n escape sequences
      keyData = `-----BEGIN PRIVATE KEY-----\\n${base64Content}\\n-----END PRIVATE KEY-----\\n`
      console.log(`✅ Reconstructed private key with headers (content length: ${base64Content.length})`)
    } else {
      console.log('✅ Private key headers found')
    }
    
    // Import private key (convert PEM to DER format)
    const keyBuffer = pemToArrayBuffer(keyData)
    
    console.log(`🔑 Key buffer size: ${keyBuffer.byteLength} bytes`)
    
    const key = await crypto.subtle.importKey(
      'pkcs8',
      keyBuffer,
      {
        name: 'RSASSA-PKCS1-v1_5',
        hash: 'SHA-256',
      },
      false,
      ['sign']
    )

    // Create JWT payload
    const payload = {
      iss: FIREBASE_CLIENT_EMAIL,
      sub: FIREBASE_CLIENT_EMAIL,
      aud: 'https://oauth2.googleapis.com/token',
      iat: getNumericDate(new Date()),
      exp: getNumericDate(new Date(Date.now() + 3600 * 1000)), // 1 hour
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
    }

    // Create and sign JWT
    const jwt = await create({ alg: 'RS256', typ: 'JWT' }, payload, key)

    // Exchange JWT for access token
    const tokenResponse = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion: jwt,
      }),
    })

    const tokenData = await tokenResponse.json()
    
    if (!tokenResponse.ok) {
      throw new Error(`OAuth2 token error: ${JSON.stringify(tokenData)}`)
    }

    return tokenData.access_token
  } catch (error) {
    console.error('❌ Error getting access token:', error)
    console.error('❌ Error details:', {
      message: error.message,
      stack: error.stack,
      keyLength: FIREBASE_PRIVATE_KEY?.length || 0,
      keyPreview: FIREBASE_PRIVATE_KEY?.substring(0, 100) || 'N/A'
    })
    throw new Error(`OAuth2 token generation failed: ${error.message}`)
  }
}

serve(async (req) => {
  // Handle CORS
  if (req.method === 'OPTIONS') {
    return new Response('ok', {
      headers: {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Methods': 'POST, OPTIONS',
        'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
      },
    })
  }

  try {
    // Parse request body
    const { token, title, body, userId, referenceId, referenceType, data }: FCMRequest = await req.json()

    // Validate required fields
    if (!token || !title || !body || !userId) {
      return new Response(
        JSON.stringify({ error: 'Missing required fields: token, title, body, userId' }),
        {
          status: 400,
          headers: { 'Content-Type': 'application/json' },
        }
      )
    }

    console.log(`📤 Processing notification for user: ${userId}`)
    console.log(`   Token: ${token.substring(0, 20)}...`)

    // Save notification to database using service role (bypasses RLS)
    console.log('💾 Saving notification to database...')
    let notificationSaved = false
    const { error: dbError } = await supabase
      .from('notifications')
      .insert({
        user_id: userId,
        type: referenceType || 'chat',
        title: title,
        body: body,
        reference_id: referenceId || null,
        reference_type: referenceType || 'chat',
        data: data || {},
        is_read: false,
        is_sent: true,
        created_at: new Date().toISOString(),
      })

    if (dbError) {
      console.error('❌ Error saving notification to database:', dbError)
      // Continue anyway - we'll still try to send FCM
    } else {
      console.log('✅ Notification saved to database')
      notificationSaved = true
    }

    // Get OAuth2 access token
    console.log('🔑 Getting OAuth2 access token...')
    const accessToken = await getAccessToken()
    console.log('✅ Access token obtained')

    // Prepare FCM v1 API payload
    // FCM v1 requires all data values to be strings
    const fcmData: Record<string, string> = {
      click_action: 'FLUTTER_NOTIFICATION_CLICK',
    };
    
    // Determine channel ID from data type (before converting to strings)
    const notificationType = data?.type as string | undefined;
    const channelId = notificationType === 'chat' ? 'lenden_messages' : 'lenden_general';
    
    // Convert all data values to strings
    if (data) {
      for (const [key, value] of Object.entries(data)) {
        fcmData[key] = String(value ?? '');
      }
    }
    
    const fcmPayload = {
      message: {
        token: token,
        notification: {
          title: title,
          body: body,
        },
        data: fcmData,
        android: {
          priority: 'high',
          notification: {
            sound: 'notification',
            channel_id: channelId,
            click_action: 'FLUTTER_NOTIFICATION_CLICK',
          },
        },
        apns: {
          payload: {
            aps: {
              sound: 'notification.wav',
              badge: 1,
              alert: {
                title: title,
                body: body,
              },
            },
          },
        },
      },
    }

    // Send to FCM v1 API
    console.log('📤 Sending to FCM v1 API...')
    const response = await fetch(FCM_V1_ENDPOINT, {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(fcmPayload),
    })

    const responseData = await response.json()

    if (!response.ok) {
      console.error('❌ FCM v1 API Error:', responseData)
      return new Response(
        JSON.stringify({ error: 'FCM v1 API error', details: responseData }),
        {
          status: 500,
          headers: { 'Content-Type': 'application/json' },
        }
      )
    }

    console.log('✅ FCM v1 notification sent successfully')
    console.log('   Message name:', responseData.name)

    return new Response(
      JSON.stringify({
        success: true,
        messageId: responseData.name || 'unknown',
        messageName: responseData.name,
        notificationSaved: notificationSaved,
      }),
      {
        headers: {
          'Content-Type': 'application/json',
          'Access-Control-Allow-Origin': '*',
        },
      }
    )
  } catch (error) {
    console.error('❌ Error in send-fcm-notification function:', error)
    return new Response(
      JSON.stringify({ error: error.message }),
      {
        status: 500,
        headers: { 'Content-Type': 'application/json' },
      }
    )
  }
})
