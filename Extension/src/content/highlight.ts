import type { TextMap } from "./text-map";

const SENTENCE = "speakr-sentence";
const WORD = "speakr-word";

/**
 * Paints the current sentence and word with the CSS Custom Highlight API,
 * which styles text ranges without touching the page's DOM. The matching
 * ::highlight() rules are injected as highlight.css by the service worker.
 */
export class Highlighter {
  private sentenceRange: Range | null = null;

  constructor(private readonly map: TextMap) {}

  static get supported(): boolean {
    return typeof CSS !== "undefined" && "highlights" in CSS && typeof Highlight !== "undefined";
  }

  /** Highlights flat characters [start, end); returns the range painted. */
  showSentence(start: number, end: number): Range | null {
    this.sentenceRange = this.map.rangeFor(start, end);
    if (!Highlighter.supported) return this.sentenceRange;
    CSS.highlights.delete(WORD);
    if (this.sentenceRange) CSS.highlights.set(SENTENCE, new Highlight(this.sentenceRange));
    else CSS.highlights.delete(SENTENCE);
    return this.sentenceRange;
  }

  showWord(start: number, end: number): Range | null {
    const range = this.map.rangeFor(start, end);
    if (!Highlighter.supported) return range;
    if (range) CSS.highlights.set(WORD, new Highlight(range));
    else CSS.highlights.delete(WORD);
    return range;
  }

  clearWord(): void {
    if (Highlighter.supported) CSS.highlights.delete(WORD);
  }

  clear(): void {
    this.sentenceRange = null;
    if (!Highlighter.supported) return;
    CSS.highlights.delete(SENTENCE);
    CSS.highlights.delete(WORD);
  }

  get currentSentenceRange(): Range | null {
    return this.sentenceRange;
  }
}
