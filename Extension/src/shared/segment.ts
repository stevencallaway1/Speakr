export interface SentenceSpan {
  text: string;
  /** Offsets into the source text; `end` is exclusive. */
  start: number;
  end: number;
}

/** Matches the app's SentenceSplitter so long sentences are chunked the same
 * way whichever engine reads them. */
export const MAX_SENTENCE_LENGTH = 400;
const SOFT_WRAP_LENGTH = 300;

const SPEAKABLE = /[\p{L}\p{N}]/u;

/**
 * Splits text into sentences, keeping offsets into the original string so
 * each sentence can be mapped back to the DOM. Paragraph breaks (newlines)
 * always end a sentence.
 */
export function splitSentences(text: string, locale?: string): SentenceSpan[] {
  const segmenter = new Intl.Segmenter(locale, { granularity: "sentence" });
  const out: SentenceSpan[] = [];
  const paragraph = /[^\n]+/g;
  for (let p = paragraph.exec(text); p; p = paragraph.exec(text)) {
    const base = p.index;
    for (const seg of segmenter.segment(p[0])) {
      const span = trimSpan(text, base + seg.index, base + seg.index + seg.segment.length);
      if (!span || !SPEAKABLE.test(span.text)) continue;
      if (span.text.length <= MAX_SENTENCE_LENGTH) out.push(span);
      else out.push(...splitLong(text, span));
    }
  }
  return out;
}

function trimSpan(text: string, start: number, end: number): SentenceSpan | null {
  while (start < end && /\s/.test(text[start]!)) start++;
  while (end > start && /\s/.test(text[end - 1]!)) end--;
  if (start >= end) return null;
  return { text: text.slice(start, end), start, end };
}

function splitLong(text: string, span: SentenceSpan): SentenceSpan[] {
  const out: SentenceSpan[] = [];
  let start = span.start;
  while (span.end - start > MAX_SENTENCE_LENGTH) {
    const window = text.slice(start, start + MAX_SENTENCE_LENGTH);
    let cut = -1;
    for (let i = window.length - 1; i >= SOFT_WRAP_LENGTH / 2; i--) {
      if (/[,;:\u2014\u2013)]/.test(window[i]!) && i <= SOFT_WRAP_LENGTH + 60) {
        cut = i + 1;
        break;
      }
    }
    if (cut < 0) {
      const space = window.lastIndexOf(" ");
      cut = space > SOFT_WRAP_LENGTH / 2 ? space : window.length;
    }
    const piece = trimSpan(text, start, start + cut);
    if (piece && SPEAKABLE.test(piece.text)) out.push(piece);
    start += cut;
  }
  const rest = trimSpan(text, start, span.end);
  if (rest && SPEAKABLE.test(rest.text)) out.push(rest);
  return out;
}
