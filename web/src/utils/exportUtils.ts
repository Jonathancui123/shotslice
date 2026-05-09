import type { KeywordDetection, ExportMetadata } from '../types';

export function exportToJSON(
  detections: KeywordDetection[],
  metadata: ExportMetadata
): string {
  const exportData = {
    metadata,
    detections,
  };

  return JSON.stringify(exportData, null, 2);
}

export function exportToCSV(detections: KeywordDetection[]): string {
  const headers = ['keyword', 't_start_s', 't_end_s', 'confidence', 'raw_text'];
  const rows = detections.map((d) => [
    d.keyword,
    d.t_start_s.toFixed(3),
    d.t_end_s.toFixed(3),
    d.confidence.toFixed(2),
    `"${d.raw_text.replace(/"/g, '""')}"`, // Escape quotes in CSV
  ]);

  return [headers.join(','), ...rows.map((r) => r.join(','))].join('\n');
}

export function downloadFile(content: string, filename: string, mimeType: string): void {
  const blob = new Blob([content], { type: mimeType });
  const url = URL.createObjectURL(blob);

  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);

  URL.revokeObjectURL(url);
}

export function formatTime(seconds: number): string {
  const mins = Math.floor(seconds / 60);
  const secs = Math.floor(seconds % 60);
  const ms = Math.floor((seconds % 1) * 100);

  return `${mins.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}.${ms.toString().padStart(2, '0')}`;
}
