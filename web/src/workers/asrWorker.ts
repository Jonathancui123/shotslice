import { pipeline, env } from '@huggingface/transformers';
import type { SpeechSegment, TranscriptionSegment } from '../types';

// Configure transformers.js
env.allowLocalModels = false;
env.useBrowserCache = true;

// eslint-disable-next-line @typescript-eslint/no-explicit-any
let transcriber: any = null;

async function initModel(): Promise<void> {
  if (transcriber) return;

  // Use whisper-tiny for faster processing
  transcriber = await pipeline('automatic-speech-recognition', 'Xenova/whisper-tiny.en', {
    dtype: 'fp32',
  });
}

function sliceAudio(
  audioData: Float32Array,
  sampleRate: number,
  startMs: number,
  endMs: number
): Float32Array {
  const startSample = Math.floor((startMs / 1000) * sampleRate);
  const endSample = Math.floor((endMs / 1000) * sampleRate);
  return audioData.slice(startSample, endSample);
}

async function transcribeSegments(
  audioData: Float32Array,
  sampleRate: number,
  segments: SpeechSegment[]
): Promise<TranscriptionSegment[]> {
  if (!transcriber) {
    throw new Error('Model not initialized');
  }

  const results: TranscriptionSegment[] = [];

  for (let i = 0; i < segments.length; i++) {
    const segment = segments[i];

    self.postMessage({
      type: 'segment-progress',
      current: i + 1,
      total: segments.length,
    });

    const segmentAudio = sliceAudio(audioData, sampleRate, segment.start_ms, segment.end_ms);
    console.log(`[ASR] Segment ${i}: ${segment.start_ms}ms - ${segment.end_ms}ms, ${segmentAudio.length} samples`);

    try {
      const result = await transcriber(segmentAudio, {
        sampling_rate: sampleRate,
        return_timestamps: 'word',
        // Note: Don't pass language for English-only models like whisper-tiny.en
      });

      console.log(`[ASR] Raw result for segment ${i}:`, JSON.stringify(result));

      // Handle the result
      if (result && typeof result === 'object') {
        const output = result as {
          text?: string;
          chunks?: Array<{ text: string; timestamp: [number, number] }>;
        };

        if (output.chunks && Array.isArray(output.chunks)) {
          // Word-level timestamps available
          console.log(`[ASR] Segment ${i} has ${output.chunks.length} word chunks`);
          for (const chunk of output.chunks) {
            const [wordStart, wordEnd] = chunk.timestamp;
            console.log(`[ASR]   Word: "${chunk.text}" at ${wordStart}-${wordEnd}`);
            results.push({
              text: chunk.text.trim(),
              start_s: segment.start_ms / 1000 + (wordStart || 0),
              end_s: segment.start_ms / 1000 + (wordEnd || wordStart || 0),
              confidence: 0.8, // Default confidence when not available
            });
          }
        } else if (output.text) {
          // Segment-level only
          console.log(`[ASR] Segment ${i} text (no chunks): "${output.text}"`);
          results.push({
            text: output.text.trim(),
            start_s: segment.start_ms / 1000,
            end_s: segment.end_ms / 1000,
            confidence: 0.7,
          });
        }
      }
    } catch (error) {
      console.error(`[ASR] Error transcribing segment ${i}:`, error);
    }
  }

  return results;
}

self.onmessage = async (event) => {
  const { type } = event.data;

  if (type === 'init') {
    try {
      await initModel();
      self.postMessage({ type: 'model-loaded' });
    } catch (error) {
      self.postMessage({ type: 'error', error: String(error) });
    }
  } else if (type === 'start') {
    const { audioData, sampleRate, segments } = event.data;

    try {
      if (!transcriber) {
        await initModel();
        self.postMessage({ type: 'model-loaded' });
      }

      const transcriptions = await transcribeSegments(audioData, sampleRate, segments);
      self.postMessage({ type: 'complete', transcriptions });
    } catch (error) {
      self.postMessage({ type: 'error', error: String(error) });
    }
  }
};
