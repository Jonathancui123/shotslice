# ShotSlice

Extract keyword timestamps from basketball training videos using on-device speech recognition.

## Features

- **Local Processing**: All processing happens in your browser - no video uploads required
- **Voice Activity Detection (VAD)**: Efficiently detects speech segments to minimize ASR processing
- **Whisper ASR**: Uses Whisper tiny.en model for fast, accurate speech recognition
- **Keyword Detection**: Detects basketball training keywords: make, right, left, long, short
- **Export**: Export detected timestamps as JSON or CSV for downstream video editing

## How It Works

1. **Upload Video**: Drag and drop or browse for an MP4, MOV, or WebM file
2. **Audio Extraction**: FFmpeg.wasm extracts audio and converts to 16kHz mono
3. **Speech Detection**: Energy-based VAD identifies speech segments
4. **Transcription**: Whisper model transcribes each speech segment
5. **Keyword Matching**: Detected text is matched against target keywords
6. **Export Results**: Download timestamps as JSON or CSV

## Getting Started

### Prerequisites

- Node.js 20.19+ or 22.12+
- npm or yarn

### Installation

```bash
npm install
```

### Development

```bash
npm run dev
```

Open [http://localhost:5173](http://localhost:5173) in your browser.

**Note**: The development server requires CORS headers for SharedArrayBuffer support (used by FFmpeg.wasm). These are configured in `vite.config.ts`.

### Production Build

```bash
npm run build
```

The built files will be in the `dist` directory.

## Target Keywords

The app detects these basketball training keywords:
- **make** - successful shot
- **right** - shot went right
- **left** - shot went left
- **long** - shot went long
- **short** - shot was short

## Export Formats

### JSON

```json
{
  "metadata": {
    "model_name": "whisper-tiny.en",
    "sample_rate": 16000,
    "vad_params": {...},
    "confidence_threshold": 0.6,
    "app_version": "1.0.0",
    "processed_at": "2024-01-01T00:00:00.000Z",
    "video_filename": "training.mp4"
  },
  "detections": [
    {
      "keyword": "make",
      "t_start_s": 123.45,
      "t_end_s": 123.78,
      "confidence": 0.86,
      "source": "asr",
      "raw_text": "make"
    }
  ]
}
```

### CSV

```csv
keyword,t_start_s,t_end_s,confidence,raw_text
make,123.450,123.780,0.86,"make"
```

## Architecture

```
Video File
    │
    ▼
┌─────────────────┐
│  AudioWorker    │  FFmpeg.wasm extracts audio
│  (Web Worker)   │  Converts to 16kHz mono PCM
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│   VadWorker     │  Energy-based voice activity detection
│  (Web Worker)   │  Outputs speech segment timestamps
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│   AsrWorker     │  Whisper tiny.en model (transformers.js)
│  (Web Worker)   │  Transcribes each speech segment
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│ Keyword Matcher │  Normalizes text, matches keywords
│    (Main)       │  Computes confidence, deduplicates
└────────┬────────┘
         │
         ▼
    Results Table
    + Export (JSON/CSV)
```

## Tuning

The following parameters can be adjusted in the code:

### VAD Parameters (vadWorker.ts)
- `frameSizeMs`: Frame size for energy computation (default: 30ms)
- `energyThreshold`: Minimum energy to consider as speech (default: 0.01)
- `minSpeechMs`: Minimum speech duration (default: 150ms)
- `minSilenceMs`: Silence duration to end segment (default: 300ms)
- `speechPadMs`: Padding added to segment boundaries (default: 100ms)

### Keyword Matching (keywordMatcher.ts)
- `confidenceThreshold`: Minimum confidence to accept detection (default: 0.6)
- Confusion mappings for common misrecognitions

## Tech Stack

- React + TypeScript + Vite
- Web Workers for heavy computation
- FFmpeg.wasm for video/audio processing
- transformers.js (@huggingface/transformers) for Whisper ASR
- CSS (no framework) for styling

## License

MIT
