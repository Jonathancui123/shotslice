import type { ProcessingStep } from '../types';

interface ProgressDisplayProps {
  step: ProcessingStep;
  progress: number;
  message?: string;
}

const STEP_LABELS: Record<ProcessingStep, string> = {
  idle: 'Ready',
  'loading-model': 'Loading Whisper model...',
  'extracting-audio': 'Extracting audio from video...',
  'detecting-speech': 'Detecting speech segments...',
  transcribing: 'Transcribing speech...',
  matching: 'Matching keywords...',
  complete: 'Processing complete!',
  error: 'Error occurred',
};

const STEP_ORDER: ProcessingStep[] = [
  'loading-model',
  'extracting-audio',
  'detecting-speech',
  'transcribing',
  'matching',
  'complete',
];

export function ProgressDisplay({ step, progress, message }: ProgressDisplayProps) {
  if (step === 'idle') return null;

  const currentStepIndex = STEP_ORDER.indexOf(step);

  return (
    <div className="progress-display">
      <div className="progress-steps">
        {STEP_ORDER.slice(0, -1).map((s, idx) => {
          const isActive = idx === currentStepIndex;
          const isComplete = idx < currentStepIndex || step === 'complete';
          const isPending = idx > currentStepIndex;

          return (
            <div
              key={s}
              className={`progress-step ${isActive ? 'active' : ''} ${isComplete ? 'complete' : ''} ${isPending ? 'pending' : ''}`}
            >
              <div className="step-indicator">
                {isComplete ? (
                  <svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor">
                    <path d="M9 16.17L4.83 12l-1.42 1.41L9 19 21 7l-1.41-1.41L9 16.17z" />
                  </svg>
                ) : (
                  <span>{idx + 1}</span>
                )}
              </div>
              <span className="step-label">{STEP_LABELS[s]}</span>
            </div>
          );
        })}
      </div>

      {step !== 'complete' && step !== 'error' && (
        <div className="progress-bar-container">
          <div className="progress-bar" style={{ width: `${progress}%` }} />
        </div>
      )}

      {message && <p className="progress-message">{message}</p>}

      {step === 'complete' && (
        <div className="progress-complete">
          <svg width="24" height="24" viewBox="0 0 24 24" fill="currentColor">
            <path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm-2 15l-5-5 1.41-1.41L10 14.17l7.59-7.59L19 8l-9 9z" />
          </svg>
          <span>All done!</span>
        </div>
      )}
    </div>
  );
}
