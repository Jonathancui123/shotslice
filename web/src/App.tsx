import { useState, useRef, useCallback } from 'react';
import {
  FileUpload,
  ProgressDisplay,
  ResultsTable,
  VideoPlayer,
  ExportButtons,
  type VideoPlayerHandle,
} from './components';
import { matchKeywords } from './utils/keywordMatcher';
import type {
  ProcessingStep,
  KeywordDetection,
  ExportMetadata,
  SpeechSegment,
  TranscriptionSegment,
} from './types';
import './App.css';

const APP_VERSION = '1.0.0';

function App() {
  const [step, setStep] = useState<ProcessingStep>('idle');
  const [progress, setProgress] = useState(0);
  const [message, setMessage] = useState('');
  const [detections, setDetections] = useState<KeywordDetection[]>([]);
  const [metadata, setMetadata] = useState<ExportMetadata | null>(null);
  const [videoUrl, setVideoUrl] = useState<string | null>(null);
  const [, setVideoFilename] = useState('');
  const [error, setError] = useState<string | null>(null);

  const videoRef = useRef<VideoPlayerHandle>(null);
  const audioWorkerRef = useRef<Worker | null>(null);
  const vadWorkerRef = useRef<Worker | null>(null);
  const asrWorkerRef = useRef<Worker | null>(null);

  const handleJumpToTime = useCallback((time: number) => {
    videoRef.current?.jumpToTime(time);
  }, []);

  const processVideo = useCallback(async (file: File) => {
    // Reset state
    setStep('extracting-audio');
    setProgress(0);
    setMessage('');
    setDetections([]);
    setError(null);

    // Set video URL for playback
    const url = URL.createObjectURL(file);
    setVideoUrl(url);
    setVideoFilename(file.name);

    try {
      // Read file as ArrayBuffer
      const videoBuffer = await file.arrayBuffer();

      // Step 1: Extract audio
      setStep('extracting-audio');
      const { audioData, sampleRate } = await extractAudio(videoBuffer);

      // Step 2: Detect speech segments with VAD
      setStep('detecting-speech');
      setProgress(0);
      const segments = await detectSpeech(audioData, sampleRate);

      if (segments.length === 0) {
        setMessage('No speech detected in the video');
        setStep('complete');
        return;
      }

      setMessage(`Found ${segments.length} speech segment(s)`);

      // Step 3: Transcribe speech segments
      setStep('transcribing');
      setProgress(0);
      const transcriptions = await transcribeSpeech(audioData, sampleRate, segments);

      console.log('[App] Transcriptions received:', transcriptions);
      console.log('[App] Total transcription segments:', transcriptions.length);
      transcriptions.forEach((t, i) => {
        console.log(`[App] Transcription ${i}: "${t.text}" at ${t.start_s.toFixed(2)}s - ${t.end_s.toFixed(2)}s`);
      });

      // Step 4: Match keywords
      setStep('matching');
      setProgress(50);
      const matches = matchKeywords(transcriptions, 0.6);
      console.log('[App] Keyword matches:', matches);
      setDetections(matches);

      // Set metadata for export
      setMetadata({
        model_name: 'whisper-tiny.en',
        sample_rate: sampleRate,
        vad_params: {
          min_speech_ms: 150,
          min_silence_ms: 300,
          speech_pad_ms: 100,
        },
        confidence_threshold: 0.6,
        app_version: APP_VERSION,
        processed_at: new Date().toISOString(),
        video_filename: file.name,
      });

      setProgress(100);
      setStep('complete');
      setMessage(`Found ${matches.length} keyword(s)`);
    } catch (err) {
      console.error('Processing error:', err);
      setError(String(err));
      setStep('error');
    }
  }, []);

  const extractAudio = (videoBuffer: ArrayBuffer): Promise<{ audioData: Float32Array; sampleRate: number }> => {
    return new Promise((resolve, reject) => {
      if (audioWorkerRef.current) {
        audioWorkerRef.current.terminate();
      }

      const worker = new Worker(
        new URL('./workers/audioWorker.ts', import.meta.url),
        { type: 'module' }
      );
      audioWorkerRef.current = worker;

      worker.onmessage = (e) => {
        const { type, audioData, sampleRate, percent, message: msg, error: err } = e.data;

        if (type === 'progress') {
          setProgress(percent);
          if (msg) setMessage(msg);
        } else if (type === 'complete') {
          resolve({ audioData, sampleRate });
        } else if (type === 'error') {
          reject(new Error(err));
        }
      };

      worker.onerror = (err) => {
        reject(new Error(err.message));
      };

      worker.postMessage({ type: 'start', videoData: videoBuffer }, [videoBuffer]);
    });
  };

  const detectSpeech = (audioData: Float32Array, sampleRate: number): Promise<SpeechSegment[]> => {
    return new Promise((resolve, reject) => {
      if (vadWorkerRef.current) {
        vadWorkerRef.current.terminate();
      }

      const worker = new Worker(
        new URL('./workers/vadWorker.ts', import.meta.url),
        { type: 'module' }
      );
      vadWorkerRef.current = worker;

      worker.onmessage = (e) => {
        const { type, segments, percent, error: err } = e.data;

        if (type === 'progress') {
          setProgress(percent);
        } else if (type === 'complete') {
          resolve(segments);
        } else if (type === 'error') {
          reject(new Error(err));
        }
      };

      worker.onerror = (err) => {
        reject(new Error(err.message));
      };

      // Transfer the audio buffer
      const buffer = audioData.buffer.slice(0);
      worker.postMessage(
        { type: 'start', audioData: new Float32Array(buffer), sampleRate },
        [buffer]
      );
    });
  };

  const transcribeSpeech = (
    audioData: Float32Array,
    sampleRate: number,
    segments: SpeechSegment[]
  ): Promise<TranscriptionSegment[]> => {
    return new Promise((resolve, reject) => {
      if (asrWorkerRef.current) {
        asrWorkerRef.current.terminate();
      }

      const worker = new Worker(
        new URL('./workers/asrWorker.ts', import.meta.url),
        { type: 'module' }
      );
      asrWorkerRef.current = worker;

      worker.onmessage = (e) => {
        const { type, transcriptions, current, total, error: err } = e.data;

        if (type === 'model-loaded') {
          setMessage('Model loaded, starting transcription...');
        } else if (type === 'segment-progress') {
          const percent = Math.round((current / total) * 100);
          setProgress(percent);
          setMessage(`Transcribing segment ${current}/${total}...`);
        } else if (type === 'complete') {
          resolve(transcriptions);
        } else if (type === 'error') {
          reject(new Error(err));
        }
      };

      worker.onerror = (err) => {
        reject(new Error(err.message));
      };

      // Transfer the audio buffer
      const buffer = audioData.buffer.slice(0);
      worker.postMessage(
        { type: 'start', audioData: new Float32Array(buffer), sampleRate, segments },
        [buffer]
      );
    });
  };

  const isProcessing = step !== 'idle' && step !== 'complete' && step !== 'error';

  return (
    <div className="app">
      <header className="app-header">
        <h1>ShotSlice</h1>
        <p className="app-subtitle">
          Extract keyword timestamps from basketball training videos
        </p>
      </header>

      <main className="app-main">
        <section className="upload-section">
          <FileUpload onFileSelect={processVideo} disabled={isProcessing} />
        </section>

        {step !== 'idle' && (
          <section className="progress-section">
            <ProgressDisplay step={step} progress={progress} message={message} />
            {error && <p className="error-message">{error}</p>}
          </section>
        )}

        <div className="content-grid">
          <section className="video-section">
            <h2>Video Preview</h2>
            <VideoPlayer ref={videoRef} videoUrl={videoUrl} preRoll={2.0} />
          </section>

          <section className="results-section">
            <div className="results-header">
              <h2>Detected Keywords</h2>
              <ExportButtons
                detections={detections}
                metadata={metadata}
                disabled={isProcessing}
              />
            </div>
            <ResultsTable detections={detections} onJumpToTime={handleJumpToTime} />
          </section>
        </div>

        <section className="keywords-info">
          <h3>Target Keywords</h3>
          <div className="keywords-list">
            <span className="keyword-badge keyword-make">make</span>
            <span className="keyword-badge keyword-right">right</span>
            <span className="keyword-badge keyword-left">left</span>
            <span className="keyword-badge keyword-long">long</span>
            <span className="keyword-badge keyword-short">short</span>
          </div>
        </section>
      </main>

      <footer className="app-footer">
        <p>
          ShotSlice v{APP_VERSION} | All processing happens locally in your browser
        </p>
      </footer>
    </div>
  );
}

export default App;
