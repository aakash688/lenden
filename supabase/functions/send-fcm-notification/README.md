# Supabase Edge Function: Send FCM Push Notification

## Overview
This Edge Function sends push notifications to users via Firebase Cloud Messaging (FCM).

## Deployment

### Prerequisites
1. Firebase project with FCM enabled
2. Firebase Server Key (from Firebase Console > Project Settings > Cloud Messaging)
3. Supabase project with Edge Functions enabled

### Deploy Command
```bash
supabase functions deploy send-fcm-notification
```

### Set Secrets
```bash
supabase secrets set FIREBASE_SERVER_KEY=your_firebase_server_key_here
```

## Usage

### Request Body
```json
{
  "token": "fcm_device_token",
  "title": "Notification Title",
  "body": "Notification Body",
  "data": {
    "type": "chat",
    "chatId": "chat_id",
    "senderId": "sender_id"
  }
}
```

### Response
```json
{
  "success": true,
  "messageId": "fcm_message_id"
}
```

## Error Handling
- 400: Missing required fields
- 500: FCM API error

## Testing
```bash
curl -i --location --request POST 'https://YOUR_PROJECT.supabase.co/functions/v1/send-fcm-notification' \
  --header 'Authorization: Bearer YOUR_ANON_KEY' \
  --header 'Content-Type: application/json' \
  --data '{"token":"test_token","title":"Test","body":"Test message","data":{}}'
```
