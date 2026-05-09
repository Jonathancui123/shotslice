import type { KeywordDetection, ExportMetadata } from '../types';
import { exportToJSON, exportToCSV, downloadFile } from '../utils/exportUtils';

interface ExportButtonsProps {
  detections: KeywordDetection[];
  metadata: ExportMetadata | null;
  disabled?: boolean;
}

export function ExportButtons({ detections, metadata, disabled = false }: ExportButtonsProps) {
  const handleExportJSON = () => {
    if (!metadata || detections.length === 0) return;

    const json = exportToJSON(detections, metadata);
    const filename = `keywords_${metadata.video_filename.replace(/\.[^/.]+$/, '')}.json`;
    downloadFile(json, filename, 'application/json');
  };

  const handleExportCSV = () => {
    if (!metadata || detections.length === 0) return;

    const csv = exportToCSV(detections);
    const filename = `keywords_${metadata.video_filename.replace(/\.[^/.]+$/, '')}.csv`;
    downloadFile(csv, filename, 'text/csv');
  };

  const isDisabled = disabled || detections.length === 0;

  return (
    <div className="export-buttons">
      <button
        className="export-button export-json"
        onClick={handleExportJSON}
        disabled={isDisabled}
      >
        <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor">
          <path d="M19 9h-4V3H9v6H5l7 7 7-7zM5 18v2h14v-2H5z" />
        </svg>
        Export JSON
      </button>
      <button
        className="export-button export-csv"
        onClick={handleExportCSV}
        disabled={isDisabled}
      >
        <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor">
          <path d="M19 9h-4V3H9v6H5l7 7 7-7zM5 18v2h14v-2H5z" />
        </svg>
        Export CSV
      </button>
    </div>
  );
}
