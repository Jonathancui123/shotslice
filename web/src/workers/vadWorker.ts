import type { SpeechSegment } from '../types';

interface VadParams {
  frameSizeMs: number;
  energyThreshold: number;
  minSpeechMs: number;
  minSilenceMs: number;
  speechPadMs: number;
  mergeGapMs: number;
}

const DEFAULT_PARAMS: VadParams = {
  frameSizeMs: 30,
  energyThreshold: 0.001, // Lowered from 0.01 for more sensitivity
  minSpeechMs: 100,       // Lowered from 150 to catch shorter utterances
  minSilenceMs: 200,      // Lowered from 300 for quicker segment breaks
  speechPadMs: 150,       // Increased from 100 to ensure we don't clip words
  mergeGapMs: 300,        // Increased from 250 to merge more segments
};

function computeEnergy(samples: Float32Array): number {
  let sum = 0;
  for (let i = 0; i < samples.length; i++) {
    sum += samples[i] * samples[i];
  }
  return Math.sqrt(sum / samples.length);
}

function detectSpeechSegments(
  audioData: Float32Array,
  sampleRate: number,
  params: VadParams = DEFAULT_PARAMS
): SpeechSegment[] {
  const frameSamples = Math.floor((params.frameSizeMs / 1000) * sampleRate);
  const numFrames = Math.floor(audioData.length / frameSamples);

  // Compute energy for each frame
  const energies: number[] = [];
  for (let i = 0; i < numFrames; i++) {
    const start = i * frameSamples;
    const frame = audioData.subarray(start, start + frameSamples);
    energies.push(computeEnergy(frame));
  }

  // Adaptive threshold: use percentile of energies
  const sortedEnergies = [...energies].sort((a, b) => a - b);
  const noiseFloor = sortedEnergies[Math.floor(sortedEnergies.length * 0.3)] || 0;
  const threshold = Math.max(params.energyThreshold, noiseFloor * 3);

  // Debug logging
  const maxEnergy = sortedEnergies[sortedEnergies.length - 1] || 0;
  const medianEnergy = sortedEnergies[Math.floor(sortedEnergies.length * 0.5)] || 0;
  console.log('[VAD] Energy stats - noise floor:', noiseFloor.toFixed(6),
    'threshold:', threshold.toFixed(6),
    'max:', maxEnergy.toFixed(4),
    'median:', medianEnergy.toFixed(6));

  // Mark speech frames
  const isSpeech: boolean[] = energies.map((e) => e > threshold);
  const speechFrameCount = isSpeech.filter(Boolean).length;
  console.log('[VAD] Speech frames:', speechFrameCount, 'of', numFrames, 'total frames');

  // Apply minimum speech duration
  const minSpeechFrames = Math.ceil(params.minSpeechMs / params.frameSizeMs);
  const minSilenceFrames = Math.ceil(params.minSilenceMs / params.frameSizeMs);

  // Find raw segments
  const rawSegments: { startFrame: number; endFrame: number }[] = [];
  let inSpeech = false;
  let speechStart = 0;
  let silenceCount = 0;

  for (let i = 0; i < isSpeech.length; i++) {
    if (isSpeech[i]) {
      if (!inSpeech) {
        inSpeech = true;
        speechStart = i;
      }
      silenceCount = 0;
    } else if (inSpeech) {
      silenceCount++;
      if (silenceCount >= minSilenceFrames) {
        const speechEnd = i - silenceCount;
        if (speechEnd - speechStart >= minSpeechFrames) {
          rawSegments.push({ startFrame: speechStart, endFrame: speechEnd });
        }
        inSpeech = false;
        silenceCount = 0;
      }
    }
  }

  // Handle end of audio
  if (inSpeech) {
    const speechEnd = isSpeech.length - silenceCount;
    if (speechEnd - speechStart >= minSpeechFrames) {
      rawSegments.push({ startFrame: speechStart, endFrame: speechEnd });
    }
  }

  // Merge close segments
  const mergeGapFrames = Math.ceil(params.mergeGapMs / params.frameSizeMs);
  const mergedSegments: { startFrame: number; endFrame: number }[] = [];

  for (const seg of rawSegments) {
    if (mergedSegments.length === 0) {
      mergedSegments.push(seg);
    } else {
      const last = mergedSegments[mergedSegments.length - 1];
      if (seg.startFrame - last.endFrame <= mergeGapFrames) {
        last.endFrame = seg.endFrame;
      } else {
        mergedSegments.push(seg);
      }
    }
  }

  // Convert to milliseconds with padding
  const padFrames = Math.ceil(params.speechPadMs / params.frameSizeMs);
  const audioDurationMs = (audioData.length / sampleRate) * 1000;

  const segments: SpeechSegment[] = mergedSegments.map((seg) => ({
    start_ms: Math.max(0, (seg.startFrame - padFrames) * params.frameSizeMs),
    end_ms: Math.min(audioDurationMs, (seg.endFrame + padFrames) * params.frameSizeMs),
  }));

  return segments;
}

self.onmessage = async (event) => {
  const { type, audioData, sampleRate } = event.data;

  if (type === 'start') {
    try {
      console.log('[VAD] Starting VAD with', audioData.length, 'samples at', sampleRate, 'Hz');
      console.log('[VAD] Audio duration:', (audioData.length / sampleRate).toFixed(2), 'seconds');

      // Check audio levels
      let maxAmp = 0;
      let sumAmp = 0;
      for (let i = 0; i < audioData.length; i++) {
        const abs = Math.abs(audioData[i]);
        if (abs > maxAmp) maxAmp = abs;
        sumAmp += abs;
      }
      const avgAmp = sumAmp / audioData.length;
      console.log('[VAD] Audio stats - max amplitude:', maxAmp.toFixed(4), 'avg amplitude:', avgAmp.toFixed(6));

      self.postMessage({ type: 'progress', percent: 10 });

      const segments = detectSpeechSegments(audioData, sampleRate);

      console.log('[VAD] Detected', segments.length, 'speech segments:', segments);

      self.postMessage({ type: 'progress', percent: 100 });
      self.postMessage({ type: 'complete', segments });
    } catch (error) {
      console.error('[VAD] Error:', error);
      self.postMessage({ type: 'error', error: String(error) });
    }
  }
};
