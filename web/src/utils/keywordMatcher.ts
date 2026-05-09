import { TARGET_KEYWORDS, type TargetKeyword, type TranscriptionSegment, type KeywordDetection } from '../types';

// Common confusion mappings
const CONFUSION_MAP: Record<string, TargetKeyword> = {
  // "make" variations
  'mak': 'make',
  'makes': 'make',
  'made': 'make',
  'meeek': 'make',
  'meek': 'make',
  'meak': 'make',
  'maek': 'make',
  'mayke': 'make',
  'maik': 'make',
  'mic': 'make',
  'mike': 'make',
  'mick': 'make',
  'mek': 'make',
  'meke': 'make',
  'makey': 'make',
  'makе': 'make', // cyrillic 'е'

  // "right" variations
  'rite': 'right',
  'wright': 'right',
  'write': 'right',
  'richt': 'right',
  'righ': 'right',
  'rait': 'right',
  'riight': 'right',
  'righte': 'right',

  // "left" variations
  'lite': 'left',
  'lift': 'left',
  'loft': 'left',
  'lef': 'left',
  'lef t': 'left',
  'lefft': 'left',
  'lefte': 'left',

  // "long" variations
  'lng': 'long',
  'longer': 'long',
  'lon': 'long',
  'longg': 'long',
  'lawng': 'long',
  'loong': 'long',

  // "short" variations
  'shrt': 'short',
  'shorter': 'short',
  'shot': 'short',
  'shor': 'short',
  'shortt': 'short',
  'shourt': 'short',
  'shoort': 'short',
};

function normalizeText(text: string): string {
  return text
    .toLowerCase()
    .replace(/[^\w\s]/g, '') // Remove punctuation
    .trim();
}

function getMatchedKeyword(word: string): TargetKeyword | null {
  const normalized = normalizeText(word);

  // Direct match
  if (TARGET_KEYWORDS.includes(normalized as TargetKeyword)) {
    return normalized as TargetKeyword;
  }

  // Confusion mapping
  if (normalized in CONFUSION_MAP) {
    return CONFUSION_MAP[normalized];
  }

  return null;
}

function computeConfidence(
  segment: TranscriptionSegment,
  matchedKeyword: TargetKeyword
): number {
  const normalized = normalizeText(segment.text);
  const words = normalized.split(/\s+/).filter((w) => w.length > 0);

  let confidence = segment.confidence || 0.7;

  // Exact single-word match gets highest confidence
  if (words.length === 1 && words[0] === matchedKeyword) {
    confidence = Math.min(0.95, confidence + 0.15);
  }
  // Two words still acceptable but lower confidence
  else if (words.length === 2) {
    confidence = Math.min(0.85, confidence);
  }
  // More than 2 words, reduce confidence
  else if (words.length > 2) {
    confidence *= 0.7;
  }

  // Confusion mapping reduces confidence slightly
  if (normalized !== matchedKeyword && words.length === 1) {
    confidence *= 0.9;
  }

  return Math.round(confidence * 100) / 100;
}

export function matchKeywords(
  transcriptions: TranscriptionSegment[],
  confidenceThreshold: number = 0.6
): KeywordDetection[] {
  console.log('[Matcher] Starting keyword matching with', transcriptions.length, 'transcriptions');
  console.log('[Matcher] Target keywords:', TARGET_KEYWORDS);
  console.log('[Matcher] Confidence threshold:', confidenceThreshold);

  const detections: KeywordDetection[] = [];

  for (const segment of transcriptions) {
    const normalized = normalizeText(segment.text);
    const words = normalized.split(/\s+/).filter((w) => w.length > 0);

    console.log(`[Matcher] Segment: "${segment.text}" -> normalized: "${normalized}" -> words:`, words);

    // Skip if too many words (likely noise/background)
    if (words.length > 3) {
      console.log('[Matcher]   Skipped: too many words');
      continue;
    }

    for (const word of words) {
      const matchedKeyword = getMatchedKeyword(word);

      if (matchedKeyword) {
        const confidence = computeConfidence(segment, matchedKeyword);
        console.log(`[Matcher]   Word "${word}" matched keyword "${matchedKeyword}" with confidence ${confidence}`);

        if (confidence >= confidenceThreshold) {
          detections.push({
            keyword: matchedKeyword,
            t_start_s: segment.start_s,
            t_end_s: segment.end_s,
            confidence,
            source: 'asr',
            raw_text: segment.text,
          });
          console.log('[Matcher]   -> Added to detections');
        } else {
          console.log('[Matcher]   -> Rejected: confidence below threshold');
        }
      } else {
        console.log(`[Matcher]   Word "${word}" did not match any keyword`);
      }
    }
  }

  console.log('[Matcher] Total detections before dedup:', detections.length);
  const result = deduplicateDetections(detections);
  console.log('[Matcher] Total detections after dedup:', result.length);
  return result;
}

function deduplicateDetections(detections: KeywordDetection[]): KeywordDetection[] {
  if (detections.length === 0) return [];

  // Sort by start time
  const sorted = [...detections].sort((a, b) => a.t_start_s - b.t_start_s);

  const result: KeywordDetection[] = [];

  for (const detection of sorted) {
    // Find if there's a recent detection of the same keyword within 1 second
    const recentSame = result.find(
      (d) =>
        d.keyword === detection.keyword &&
        Math.abs(d.t_start_s - detection.t_start_s) < 1.0
    );

    if (recentSame) {
      // Keep the one with higher confidence
      if (detection.confidence > recentSame.confidence) {
        const idx = result.indexOf(recentSame);
        result[idx] = detection;
      }
    } else {
      result.push(detection);
    }
  }

  return result;
}
