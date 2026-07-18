# Adding Notification Sound to Android

## Steps to Add Custom Notification Sound

### 1. Create the `raw` directory (if it doesn't exist)
```
android/app/src/main/res/raw/
```

### 2. Add your notification sound file
Place a sound file named `notification.mp3` or `notification.wav` in the `raw` directory.

**File Requirements:**
- Format: MP3, WAV, or OGG
- Duration: 1-3 seconds (recommended)
- File size: < 100KB (recommended)
- Name: `notification.mp3` (lowercase, no spaces)

### 3. Where to get notification sounds (FREE)
- **Zedge**: https://www.zedge.net/ringtones
- **Notification Sounds**: https://notificationsounds.com/
- **Freesound**: https://freesound.org/

### 4. Recommended Sound
Download a subtle "message received" sound similar to WhatsApp.

**Example Files to Use:**
```
android/app/src/main/res/raw/notification.mp3
```

### 5. Verify Installation
After adding the file, rebuild the Android app:
```bash
flutter clean
flutter pub get
flutter run
```

### 6. File Structure
```
android/
└── app/
    └── src/
        └── main/
            └── res/
                └── raw/
                    └── notification.mp3   <-- Add this file
```

## Alternative: Use System Default Sound
If you don't want to add a custom sound, you can use the system default by removing the `sound` parameter from notification channels in the code.

## Testing
1. Run the app on a physical device (notifications don't work on emulators properly)
2. Send a test notification
3. Listen for the notification sound

## Important Notes
- The file name **must** be lowercase
- No spaces or special characters in the filename
- Android will automatically handle different audio formats
- If sound doesn't play, check device volume and Do Not Disturb settings
