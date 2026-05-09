// Target keywords for detection
export const TARGET_KEYWORDS = ['make', 'right', 'left', 'long', 'short'] as const;
export type TargetKeyword = typeof TARGET_KEYWORDS[number];

// Processing status
export type ProcessingStep =
  | 'idle'
  | 'loading-model'
  | 'extracting-audio'
  | 'detecting-speech'
  | 'transcribing'
  | 'matching'
  | 'complete'
  | 'error';

// VAD segment
export interface SpeechSegment {
  start_ms: number;
  end_ms: number;
}

// ASR result
export interface TranscriptionSegment {
  text: string;
  start_s: number;
  end_s: number;
  confidence?: number;
}

// Final keyword detection result
export interface KeywordDetection {
  keyword: TargetKeyword;
  t_start_s: number;
  t_end_s: number;
  confidence: number;
  source: 'asr';
  raw_text: string;
}

// Export metadata
export interface ExportMetadata {
  model_name: string;
  sample_rate: number;
  vad_params: {
    min_speech_ms: number;
    min_silence_ms: number;
    speech_pad_ms: number;
  };
  confidence_threshold: number;
  app_version: string;
  processed_at: string;
  video_filename: string;
}

// Worker message types
export type AudioWorkerMessage =
  | { type: 'start'; videoData: ArrayBuffer }
  | { type: 'progress'; percent: number; message: string }
  | { type: 'complete'; audioData: Float32Array; sampleRate: number }
  | { type: 'error'; error: string };

export type VadWorkerMessage =
  | { type: 'start'; audioData: Float32Array; sampleRate: number }
  | { type: 'progress'; percent: number }
  | { type: 'complete'; segments: SpeechSegment[] }
  | { type: 'error'; error: string };

export type AsrWorkerMessage =
  | { type: 'init' }
  | { type: 'model-loaded' }
  | { type: 'start'; audioData: Float32Array; sampleRate: number; segments: SpeechSegment[] }
  | { type: 'segment-progress'; current: number; total: number }
  | { type: 'complete'; transcriptions: TranscriptionSegment[] }
  | { type: 'error'; error: string };
