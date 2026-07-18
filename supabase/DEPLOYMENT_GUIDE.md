# Supabase Edge Functions - Deployment Guide

This guide explains how to deploy the Supabase Edge Functions for the LenDen platform.

## Prerequisites

1. Supabase project created
2. Supabase CLI installed
3. Fast2SMS API key obtained
4. Firebase FCM Server Key obtained

## Installation

### Step 1: Install Supabase CLI

```bash
# Windows (PowerShell)
npm install -g supabase

# Verify installation
supabase --version
```

### Step 2: Login to Supabase

```bash
supabase login
```

This will open your browser to authenticate.

### Step 3: Link to Your Project

```bash
cd D:\Projects\Flutter\LenDen

# Link to your project
supabase link --project-ref your-project-ref
```

Get your `project-ref` from:
- Supabase Dashboard → Project Settings → General → Reference ID

## Edge Functions

We have 3 edge functions:

1. **send-otp** - Sends OTP via Fast2SMS
2. **verify-otp** - Verifies OTP and creates/authenticates user
3. **send-push-notification** - Sends FCM push notifications (to be implemented)

## Deployment

### Deploy All Functions

```bash
# Deploy send-otp
supabase functions deploy send-otp

# Deploy verify-otp
supabase functions deploy verify-otp

# Deploy send-push-notification (when implemented)
supabase functions deploy send-push-notification
```

### Set Environment Secrets

Edge functions need environment variables for API keys:

```bash
# Fast2SMS API Key (REQUIRED)
supabase secrets set FAST2SMS_API_KEY=your_fast2sms_api_key_here

# Firebase FCM Server Key (for push notifications)
supabase secrets set FCM_SERVER_KEY=your_firebase_fcm_server_key

# ImageKit Private Key (for server-side uploads)
supabase secrets set IMAGEKIT_PRIVATE_KEY=your_imagekit_private_key

# Environment (development/production)
supabase secrets set ENVIRONMENT=development
```

### Verify Deployment

```bash
# List all functions
supabase functions list

# Check function logs
supabase functions logs send-otp
supabase functions logs verify-otp
```

## Testing Edge Functions

### Test send-otp Function

```bash
curl -X POST https://your-project-ref.supabase.co/functions/v1/send-otp \
  -H "Authorization: Bearer YOUR_ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{"phone": "+919876543210"}'
```

Expected response:
```json
{
  "success": true,
  "message": "OTP sent successfully",
  "otp": "123456"  // Only in development mode
}
```

### Test verify-otp Function

```bash
curl -X POST https://your-project-ref.supabase.co/functions/v1/verify-otp \
  -H "Authorization: Bearer YOUR_ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "phone": "+919876543210",
    "otp": "123456"
  }'
```

Expected response:
```json
{
  "success": true,
  "user": {
    "id": "uuid",
    "phone": "+919876543210",
    "role": "buyer",
    "status": "active",
    ...
  },
  "isNewUser": true,
  "session": {...}
}
```

## Development vs Production

### Development Mode

In development, the `send-otp` function returns the OTP in the response for easy testing:

```json
{
  "success": true,
  "message": "OTP sent successfully",
  "otp": "123456"  // Only when ENVIRONMENT=development
}
```

### Production Mode

In production, OTP is never returned in the response for security:

```json
{
  "success": true,
  "message": "OTP sent successfully"
}
```

To switch modes:
```bash
supabase secrets set ENVIRONMENT=production
```

## Monitoring

### View Logs

```bash
# Real-time logs for send-otp
supabase functions logs send-otp --follow

# Real-time logs for verify-otp
supabase functions logs verify-otp --follow

# Logs with timestamp filter
supabase functions logs send-otp --since 1h
```

### Check Function Status

Go to:
- Supabase Dashboard → Edge Functions
- View invocation count, error rate, response time

## Updating Functions

When you make changes to function code:

```bash
# Deploy updated function
supabase functions deploy send-otp

# The function will be updated automatically
# No downtime required
```

## Troubleshooting

### Error: "Function not found"

**Solution:**
- Verify function is deployed: `supabase functions list`
- Check function name spelling in client code
- Re-deploy: `supabase functions deploy send-otp`

### Error: "Environment variable not set"

**Solution:**
```bash
# List all secrets
supabase secrets list

# Set missing secret
supabase secrets set FAST2SMS_API_KEY=your_key
```

### Error: "CORS error in browser"

**Solution:**
- CORS headers are already configured in function code
- If still having issues, verify `Access-Control-Allow-Origin` is set to `*`

### Error: "Fast2SMS API failed"

**Solutions:**
- Check Fast2SMS balance (need credits)
- Verify API key is correct
- Check Fast2SMS dashboard for error logs
- For testing, use route: "q" instead of "otp" (quick mode)

### Error: "RLS policy violation"

**Solution:**
- Verify RLS policies are deployed in database
- Check if Service Role Key is used (bypasses RLS)
- Review policy logic in `database/03_rls_policies.sql`

## Security Best Practices

1. **Never expose Service Role Key in client code**
   - Only use in Edge Functions (server-side)
   - Client apps should use Anon Key

2. **Rotate secrets regularly**
   ```bash
   supabase secrets set FAST2SMS_API_KEY=new_key
   ```

3. **Monitor invocation count**
   - Set up alerts in Supabase dashboard
   - Free tier: 500K invocations/month

4. **Rate limiting** (to be implemented)
   - Limit OTP requests per phone number (e.g., 3 per hour)
   - Implement in send-otp function

## Cost Monitoring

Free tier limits:
- 500K function invocations/month
- If exceeded: $2 per 1M invocations

Current usage:
- Check Supabase Dashboard → Edge Functions → Usage

## Next Steps

After deploying edge functions:

1. ✅ Update Flutter app config with Supabase URL
2. ✅ Test authentication flow in Flutter app
3. ⏭️ Deploy admin panel to Vercel
4. ⏭️ Implement remaining features

## Support

For issues:
- Supabase Edge Functions Docs: https://supabase.com/docs/guides/functions
- Fast2SMS API Docs: https://docs.fast2sms.com
- Check main SETUP_GUIDE.md for general setup issues
