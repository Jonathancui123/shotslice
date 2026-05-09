import { useRef, useEffect, forwardRef, useImperativeHandle } from 'react';

interface VideoPlayerProps {
  videoUrl: string | null;
  preRoll?: number;
}

export interface VideoPlayerHandle {
  jumpToTime: (time: number) => void;
}

export const VideoPlayer = forwardRef<VideoPlayerHandle, VideoPlayerProps>(
  function VideoPlayer({ videoUrl, preRoll = 2.0 }, ref) {
    const videoRef = useRef<HTMLVideoElement>(null);

    useImperativeHandle(ref, () => ({
      jumpToTime: (time: number) => {
        if (videoRef.current) {
          const targetTime = Math.max(0, time - preRoll);
          videoRef.current.currentTime = targetTime;
          videoRef.current.play().catch(() => {
            // Autoplay might be blocked, that's okay
          });
        }
      },
    }));

    useEffect(() => {
      // Reset video when URL changes
      if (videoRef.current && videoUrl) {
        videoRef.current.load();
      }
    }, [videoUrl]);

    if (!videoUrl) {
      return (
        <div className="video-placeholder">
          <svg width="64" height="64" viewBox="0 0 24 24" fill="currentColor" opacity="0.3">
            <path d="M17 10.5V7c0-.55-.45-1-1-1H4c-.55 0-1 .45-1 1v10c0 .55.45 1 1 1h12c.55 0 1-.45 1-1v-3.5l4 4v-11l-4 4z" />
          </svg>
          <p>No video loaded</p>
        </div>
      );
    }

    return (
      <div className="video-player">
        <video ref={videoRef} controls src={videoUrl} />
      </div>
    );
  }
);
