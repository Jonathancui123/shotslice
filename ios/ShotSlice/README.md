# ShotSlice iOS App

Native iOS app for automatically creating basketball training highlight reels from your videos using on-device speech recognition.

## Features

- **Video Selection**: Pick videos directly from your camera roll
- **Speech Recognition**: On-device transcription using WhisperKit (no internet required)
- **Keyword Detection**: Detects spoken keywords (MAKE, RIGHT, LEFT, LONG, SHORT)
- **Automatic Editing**: Creates highlight reels organized by keyword
- **Section Headers**: White text overlays introduce each section
- **Save to Camera Roll**: Export finished videos directly to Photos

## Requirements

- iOS 16.0 or later
- Xcode 15.0 or later
- iPhone with A12 chip or newer (for CoreML performance)

## Building the Project

1. **Open in Xcode**
   ```bash
   open ShotSlice.xcodeproj
   ```

2. **Wait for Package Resolution**
   - Xcode will automatically download WhisperKit from GitHub
   - This may take a minute on first open

3. **Select Your Team**
   - Go to Project Settings → Signing & Capabilities
   - Select your development team

4. **Build and Run**
   - Select your iPhone or a simulator
   - Press Cmd+R to build and run

## Project Structure

```
ShotSlice/
├── ShotSliceApp.swift              # App entry point
├── Models/
│   └── Types.swift                 # Data models (SpeechSegment, KeywordDetection, etc.)
├── Services/
│   ├── AudioExtractor.swift        # AVFoundation audio extraction (16kHz mono)
│   ├── VADProcessor.swift          # Energy-based voice activity detection
│   ├── SpeechRecognizerProtocol.swift  # Protocol for speech recognizers
│   ├── WhisperRecognizer.swift     # WhisperKit integration for transcription
│   ├── AppleSpeechRecognizer.swift # iOS Speech framework integration
│   ├── KeywordMatcher.swift        # Confusion mapping & keyword matching
│   ├── DebugSettings.swift         # Runtime-configurable settings
│   └── VideoComposer.swift         # AVMutableComposition for video editing
├── Views/
│   ├── ContentView.swift           # Main screen with video picker
│   ├── ProcessingView.swift        # Progress indicator during processing
│   ├── ProcessingViewModel.swift   # Processing pipeline orchestration
│   ├── DebugSettingsView.swift     # Settings UI
│   └── SummaryView.swift           # Results display with save button
└── Info.plist                      # Permissions (Photos, Microphone, Speech)
```

## Processing Pipeline

1. **Audio Extraction**: Extract mono 16kHz PCM audio from video using AVFoundation
2. **Voice Activity Detection**: Energy-based speech segment detection
3. **Speech Recognition**: Transcribe each segment using configurable recognizer (WhisperKit or Apple Speech)
4. **Keyword Matching**: Match transcriptions to target keywords with confusion mapping
5. **Video Composition**: Create highlight reel with section headers

## Speech Recognition Engines

The app supports two speech recognition engines that can be switched via Debug Settings:

| Engine | Description | Pros | Cons |
|--------|-------------|------|------|
| **WhisperKit** (default) | On-device Whisper model (tiny.en) | More accurate, fully offline after initial download | Slower, larger model size (~40MB) |
| **Apple Speech** | iOS built-in Speech framework | Faster, no model download needed | Requires Speech permission, may use network |

To switch between engines:
1. Open Debug Settings (gear icon)
2. Select the desired engine under "Speech Recognition Engine"
3. Process your video

## Output Video Structure

```
[MAKE - centered white text, 3 seconds]
[Make clip 1 - 4 seconds]
[Make clip 2 - 4 seconds]
...
[RIGHT - centered white text, 3 seconds]
[Right clip 1 - 4 seconds]
...
(continues for LEFT, LONG, SHORT)
```

Sections with no detected keywords are automatically skipped.

## Clip Extraction Logic

For each detected keyword at time `t`:
- Clip starts at `t - 4.0` seconds
- Clip ends at `t` (keyword utterance time)
- Edge case: if start < 0, starts at 0

## Keyword Confusion Mappings

The app handles common speech recognition errors:

| Keyword | Also matches |
|---------|-------------|
| MAKE | meeek, meek, meak, mike, mick, made, makes, etc. |
| RIGHT | rite, wright, write, righ, etc. |
| LEFT | lite, lift, loft, lef, etc. |
| LONG | lng, longer, lon, lawng, etc. |
| SHORT | shrt, shot, shorter, shor, etc. |

## Permissions Required

- **Photo Library**: Read videos, save output
- **Microphone**: Required by WhisperKit (even for file processing)
- **Speech Recognition**: Required by Apple Speech engine (if selected)

## Troubleshooting

**"No speech detected"**
- Ensure your video has clear audio
- Speak the keywords clearly while training

**"No keywords found"**
- The app looks for specific keywords: make, right, left, long, short
- Ensure you're speaking these during your training session

**Build errors with WhisperKit**
- Clean build folder (Cmd+Shift+K)
- Reset package cache (File → Packages → Reset Package Cache)

## First Run

On first run, WhisperKit will download the `whisper-tiny.en` model (~40MB). This requires an internet connection. Subsequent runs work fully offline.

## Credits

- [WhisperKit](https://github.com/argmaxinc/WhisperKit) - On-device Whisper for Apple Silicon
- Original web app using transformers.js and FFmpeg.wasm
