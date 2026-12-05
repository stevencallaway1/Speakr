import type { WordTiming } from "./messages";

const WORD = /[\p{L}\p{N}][\p{L}\p{N}\p{M}'\u2019.-]*[\p{L}\p{N}]|[\p{L}\p{N}]/gu;

/** Character spans of the words in `text`, without surrounding punctuation. */
export function wordSpans(text: string): Array<{ start: number; end: number }> {
  const spans: Array<{ start: number; end: number }> = [];
  for (const m of text.matchAll(WORD)) {
    spans.push({ start: m.index, end: m.index + m[0].length });
  }
  return spans;
}

/**
 * Estimates when each word is spoken, for engines that return audio without
 * word timings (Kokoro). Time is shared out by word length, with extra weight
 * for the pause after punctuation.
 */
export function estimateWordTimings(text: string, durationMs: number): WordTiming[] {
  const spans = wordSpans(text);
  if (spans.length === 0 || !(durationMs > 0)) return [];
  const weights = spans.map((span, i) => {
    const next = spans[i + 1]?.start ?? text.length;
    const gap = text.slice(span.end, next);
    let pause = 0;
    if (/[.!?]/.test(gap)) pause = 4;
    else if (/[,;:\u2014\u2013]/.test(gap)) pause = 2.5;
    return 2 + (span.end - span.start) + pause;
  });
  const total = weights.reduce((a, b) => a + b, 0);
  let t = 0;
  return spans.map((span, i) => {
    const share = (weights[i]! / total) * durationMs;
    const timing = { start: span.start, end: span.end, startMs: t, endMs: t + share };
    t += share;
    return timing;
  });
}

/** Index of the word being spoken at `ms`, or -1 before the first word. */
export function wordIndexAt(timings: WordTiming[], ms: number): number {
  let lo = 0;
  let hi = timings.length - 1;
  let found = -1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (timings[mid]!.startMs <= ms) {
      found = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return found;
}

/** Rough speaking time used before real audio duration is known. */
export function estimateDurationMs(text: string, rate: number): number {
  const charsPerSecond = 14.5 * Math.max(rate, 0.1);
  return Math.max(600, (text.length / charsPerSecond) * 1000);
}
