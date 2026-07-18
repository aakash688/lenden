# Audio Assets for Voice Calls

## Required Files

This folder should contain the following audio files:

1. **ringtone.mp3** - Plays when receiving an incoming call
2. **ringback.mp3** - Plays for the caller while waiting for the callee to answer

## How to Add Audio Files

### Option 1: Use Free Sound Libraries
Download free ringtone and ringback sounds from:
- https://freesound.org/
- https://www.zapsplat.com/
- https://mixkit.co/free-sound-effects/phone/

### Option 2: Create Simple Tones
Use audio editing software like Audacity to create simple beep tones.

### Option 3: Extract from System
You can also extract system ringtones from Android/iOS devices.

## File Specifications

- **Format**: MP3 (recommended) or WAV
- **Sample Rate**: 44.1 kHz or 48 kHz
- **Bitrate**: 128 kbps minimum
- **Duration**: 
  - Ringtone: 3-5 seconds (will loop)
  - Ringback: 2-3 seconds (will loop)

## Temporary Workaround

If you don't have audio files yet, the app will work without actual sounds but will show visual notifications. The ringtone service will log warnings but won't crash.

## Adding Files

1. Download or create `ringtone.mp3` and `ringback.mp3`
2. Place them in this folder (`lenden_mobile/assets/sounds/`)
3. The files are already configured in `pubspec.yaml`
4. Run `flutter pub get` to update assets
5. Restart the app to use the new sounds
