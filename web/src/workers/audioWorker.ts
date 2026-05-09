import { FFmpeg } from '@ffmpeg/ffmpeg';
import { toBlobURL } from '@ffmpeg/util';

const ffmpeg = new FFmpeg();

let loaded = false;

async function loadFFmpeg(): Promise<void> {
  if (loaded) return;

  const baseURL = 'https://unpkg.com/@ffmpeg/core@0.12.6/dist/esm';

  await ffmpeg.load({
    coreURL: await toBlobURL(`${baseURL}/ffmpeg-core.js`, 'text/javascript'),
    wasmURL: await toBlobURL(`${baseURL}/ffmpeg-core.wasm`, 'application/wasm'),
  });

  loaded = true;
}

async function extractAudio(videoData: ArrayBuffer): Promise<{ audioData: Float32Array; sampleRate: number }> {
  await loadFFmpeg();

  self.postMessage({ type: 'progress', percent: 10, message: 'FFmpeg loaded, processing video...' });

  // Write video to virtual filesystem
  await ffmpeg.writeFile('input.mp4', new Uint8Array(videoData));

  self.postMessage({ type: 'progress', percent: 20, message: 'Extracting audio...' });

  // Extract audio as 16kHz mono WAV
  await ffmpeg.exec([
    '-i', 'input.mp4',
    '-ac', '1',
    '-ar', '16000',
    '-f', 'wav',
    'output.wav'
  ]);

  self.postMessage({ type: 'progress', percent: 80, message: 'Reading audio data...' });

  // Read the output
  const data = await ffmpeg.readFile('output.wav');
  const uint8Data = data as Uint8Array;
  // Create a proper ArrayBuffer from the Uint8Array
  const wavBuffer = uint8Data.buffer.slice(uint8Data.byteOffset, uint8Data.byteOffset + uint8Data.byteLength) as ArrayBuffer;

  // Clean up
  await ffmpeg.deleteFile('input.mp4');
  await ffmpeg.deleteFile('output.wav');

  // Parse WAV file to get Float32Array
  const audioData = parseWav(wavBuffer);

  // Debug: check audio stats
  let maxAmp = 0;
  let minAmp = 0;
  for (let i = 0; i < audioData.length; i++) {
    if (audioData[i] > maxAmp) maxAmp = audioData[i];
    if (audioData[i] < minAmp) minAmp = audioData[i];
  }
  console.log('[AudioWorker] Extracted audio:', audioData.length, 'samples');
  console.log('[AudioWorker] Duration:', (audioData.length / 16000).toFixed(2), 'seconds');
  console.log('[AudioWorker] Audio range:', minAmp.toFixed(4), 'to', maxAmp.toFixed(4));

  self.postMessage({ type: 'progress', percent: 100, message: 'Audio extraction complete' });

  return { audioData, sampleRate: 16000 };
}

function parseWav(arrayBuffer: ArrayBuffer): Float32Array {
  const dataView = new DataView(arrayBuffer);

  // Skip RIFF header (44 bytes for standard WAV)
  // Find "data" chunk
  let offset = 12; // Skip "RIFF" + size + "WAVE"

  while (offset < dataView.byteLength - 8) {
    const chunkId = String.fromCharCode(
      dataView.getUint8(offset),
      dataView.getUint8(offset + 1),
      dataView.getUint8(offset + 2),
      dataView.getUint8(offset + 3)
    );
    const chunkSize = dataView.getUint32(offset + 4, true);

    if (chunkId === 'data') {
      offset += 8;
      break;
    }

    offset += 8 + chunkSize;
    if (chunkSize % 2 !== 0) offset++; // Padding byte
  }

  // Read PCM16 data and convert to Float32
  const numSamples = (dataView.byteLength - offset) / 2;
  const float32Data = new Float32Array(numSamples);

  for (let i = 0; i < numSamples; i++) {
    const sample = dataView.getInt16(offset + i * 2, true);
    float32Data[i] = sample / 32768;
  }

  return float32Data;
}

self.onmessage = async (event) => {
  const { type, videoData } = event.data;

  if (type === 'start') {
    try {
      self.postMessage({ type: 'progress', percent: 0, message: 'Loading FFmpeg...' });
      const result = await extractAudio(videoData);
      self.postMessage(
        { type: 'complete', audioData: result.audioData, sampleRate: result.sampleRate },
        { transfer: [result.audioData.buffer] }
      );
    } catch (error) {
      self.postMessage({ type: 'error', error: String(error) });
    }
  }
};
