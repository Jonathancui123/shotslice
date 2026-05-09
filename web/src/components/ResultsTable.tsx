import type { KeywordDetection } from '../types';
import { formatTime } from '../utils/exportUtils';

interface ResultsTableProps {
  detections: KeywordDetection[];
  onJumpToTime?: (time: number) => void;
}

export function ResultsTable({ detections, onJumpToTime }: ResultsTableProps) {
  if (detections.length === 0) {
    return (
      <div className="results-empty">
        <p>No keywords detected yet. Upload a video to get started.</p>
      </div>
    );
  }

  return (
    <div className="results-table-container">
      <table className="results-table">
        <thead>
          <tr>
            <th>#</th>
            <th>Keyword</th>
            <th>Start</th>
            <th>End</th>
            <th>Confidence</th>
            <th>Raw Text</th>
            <th>Action</th>
          </tr>
        </thead>
        <tbody>
          {detections.map((detection, index) => (
            <tr key={`${detection.keyword}-${detection.t_start_s}`}>
              <td>{index + 1}</td>
              <td>
                <span className={`keyword-badge keyword-${detection.keyword}`}>
                  {detection.keyword}
                </span>
              </td>
              <td>{formatTime(detection.t_start_s)}</td>
              <td>{formatTime(detection.t_end_s)}</td>
              <td>
                <span
                  className={`confidence-badge ${getConfidenceClass(detection.confidence)}`}
                >
                  {(detection.confidence * 100).toFixed(0)}%
                </span>
              </td>
              <td className="raw-text">{detection.raw_text}</td>
              <td>
                {onJumpToTime && (
                  <button
                    className="jump-button"
                    onClick={() => onJumpToTime(detection.t_start_s)}
                    title="Jump to timestamp"
                  >
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor">
                      <path d="M8 5v14l11-7z" />
                    </svg>
                  </button>
                )}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function getConfidenceClass(confidence: number): string {
  if (confidence >= 0.85) return 'high';
  if (confidence >= 0.7) return 'medium';
  return 'low';
}
