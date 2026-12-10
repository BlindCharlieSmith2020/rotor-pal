# Rotor Pal

A companion app for VoiceOver users on iPad and iPhone (universal, iOS/iPadOS 17 or later). Built with SwiftUI and fully usable with VoiceOver.

Rotor Pal works alongside VoiceOver. iOS doesn't let any app read or change VoiceOver's settings, so nothing here reaches inside VoiceOver.

## Features

### Trainer
- **Practice pads** marked for direct interaction (`UIAccessibilityTraits.allowsDirectInteraction`, with `accessibilityDirectTouchOptions = .silentOnTouch`). While your finger is on a pad, VoiceOver passes the raw touches to Rotor Pal, which names the gesture: taps of one to four fingers counted up to quadruple, swipes in four directions with one to four fingers, double-tap and hold, touch and hold, drag, split tap, two-finger scrub, rotor twist, and pinch.
- **30 gesture lessons** in five groups, each with what it does and how to do it, in our own words, and a pad that checks your attempt.
- **Gesture quiz** with multiple-choice and do-the-gesture questions.
- **Keyboard trainer** with Explore, Command drill and Command list modes. Keys come from UIKit presses and the Game Controller `GCKeyboard` feed.
- **Honest limits** page that lists what can't be detected.
- **Haptics** from Core Haptics: one click per finger per tap, rising or falling ramps for swipes, a ratchet for the rotor twist, and success and miss patterns. iPads have no Taptic Engine, so on iPad Rotor Pal plays haptics on a connected game controller with rumble.

### Quick
- Buttons for Settings pages (Accessibility, VoiceOver, Speech, Spoken Content, Personal Voice, Accessibility Shortcut, Keyboards, Bluetooth, Siri). These try unofficial `App-prefs:` links, fall back to the documented `openSettingsURLString`, and always say the path.
- Your own shortcut buttons, which run `shortcuts://run-shortcut?name=` with optional text input. You can add, edit, reorder and delete them.
- A guide to useful shortcuts to build.

### My Setup
- Forms for voices and rates per language, rotor items and their order, verbosity and punctuation, activities, custom pronunciations (phrase, substitution, voices, languages, case), braille, and other notes. Changes save automatically.
- Export a JSON backup, or a readable text summary with restore paths, through Files. You can also share the summary.
- Import a JSON backup. Unknown fields are ignored, and missing fields get defaults.

### Voices
- Every voice `AVSpeechSynthesisVoice.speechVoices()` exposes, at every quality level (default, enhanced and premium). That includes voices from speech synthesis extensions such as eSpeak NG or DECtalk apps, and Personal Voice once you allow it.
- Sliders for rate, pitch and volume, an A/B compare with Play A then B, and a swap button.
- Favourite voice and rate combinations.
- A note that Siri voices aren't available to apps, with a button that opens Settings to download Enhanced and Premium voices.


## New in 1.1.0

### Haptics you can customise
- **Outputs:** turn haptics on or off, set the overall intensity, and choose whether haptics play on the device's Taptic Engine, on a connected game controller, or on both. The controller can be used even when the device has its own Taptic Engine.
- **Each event:** success, miss, taps, swipes, rotor, finger on the pad, and keys. For each one you can set the intensity and the sharpness, choose which controller motor plays it (left handle, heavy; right handle, sharp; or both), press **Test**, and assign one of your saved patterns.

### Vibration designer
- **Recording:** choose **Start recording**, then tap and hold on a direct-touch pad to tap out a rhythm. Short touches become taps and holds become buzzes. **Stop recording** ends it.
- **Playback and saving:** play the rhythm back, name it and save it.
- **Editor:** edit the time, length, type, intensity and sharpness of each vibration.
- **AHAP files:** export and import patterns as AHAP files through Files.
- Apps can't change VoiceOver's own system haptics. The designer only changes Rotor Pal's haptics.

### Trackpad Commander and Game Controller Commander (inside Rotor Pal only)
- **Trackpad:** trackpad scrolls are detected with UIPanGestureRecognizer and allowedScrollTypesMask. Clicks and secondary clicks use pointer tap recognisers. Pinch and rotate use their own recognisers.
- **Controller:** controller buttons, the D-pad and the left stick are read with the Game Controller framework.
- **Mappings:** each input can be mapped to next or previous item, activate, back, next or previous tab, play voice A or B, run one of your shortcuts, or play a haptic pattern.
- **Moving between items:** this moves the VoiceOver cursor with the layout-changed notification.
- **Trainer mode:** names each gesture instead of running its action.
- **Guides:** two in-app guides, based on Apple's iPad User Guide:
  - VoiceOver on iPad has Pointer Control settings: the pointer can ignore, follow or move the VoiceOver cursor, and Speak Under Pointer has a delay. Apple doesn't document a Trackpad Commander for iPadOS.
  - Switch Control can use a game controller as an external switch.
  - AssistiveTouch lists game controllers among its pointer devices.
- Rotor Pal can't remap VoiceOver's system-wide trackpad or controller behaviour.

## What iOS doesn't allow
- Apps can't read or change VoiceOver settings, rotor contents, activities or pronunciations. That's why the setup is recorded by hand.
- Edge gestures (Home, Control Centre, Notification Centre) belong to the system.
- When VoiceOver is running, it takes VO-modifier keyboard commands, Quick Nav keys and Escape before apps get them. System shortcuts such as Command Tab and Command Space go to iPadOS. For these, the drill has an "I did it" button.
- `App-prefs:` deep links are undocumented. On recent iOS versions they may only open the top level of Settings.
- Siri voices, including the expressive Siri voices in iOS 27, aren't available through `AVSpeechSynthesizer`.
- Haptics need a Taptic Engine (iPhone) or a controller with haptics.

## Building
- `swift test --package-path Core` runs the logic tests on macOS or Linux.
- CI (`.github/workflows/ios.yml`) generates the project with XcodeGen and builds an unsigned IPA on a macOS runner, ready to sideload.

## Licence
Copyright 2026 Charlie Smith. GPL-2.0-or-later. See COPYING. VoiceOver and Siri are trademarks of Apple Inc. This project isn't affiliated with Apple. It includes no Apple or third-party sound assets.
