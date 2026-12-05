import { splitSentences, type SentenceSpan } from "../shared/segment";
import { buildTextMap, type TextMap } from "./text-map";

export const PLAYER_HOST_ID = "speakr-player-host";

export interface Extraction {
  scope: "page" | "selection";
  root: Element;
  map: TextMap;
  sentences: SentenceSpan[];
  title: string;
}

const ALWAYS_SKIP = new Set([
  "SCRIPT", "STYLE", "NOSCRIPT", "TEMPLATE", "SVG", "CANVAS", "IFRAME", "OBJECT", "EMBED",
  "VIDEO", "AUDIO", "BUTTON", "SELECT", "TEXTAREA", "INPUT", "OPTION", "MATH", "HEAD",
]);

/** Page chrome and code blocks: rarely what someone wants read. A selection still reads them. */
const PAGE_CHROME_SKIP = new Set(["NAV", "ASIDE", "FOOTER", "DIALOG", "PRE"]);
const PAGE_CHROME_ROLES = new Set(["navigation", "banner", "contentinfo", "complementary", "search", "dialog", "menu", "menubar", "toolbar"]);

function isHidden(el: Element): boolean {
  if (el.hasAttribute("hidden") || el.getAttribute("aria-hidden") === "true") return true;
  const html = el as HTMLElement;
  if (typeof html.checkVisibility === "function") {
    return !html.checkVisibility({ visibilityProperty: true } as CheckVisibilityOptions);
  }
  const style = el.ownerDocument.defaultView?.getComputedStyle(el);
  return style?.display === "none" || style?.visibility === "hidden";
}

function makeSkip(scope: "page" | "selection", root: Element) {
  return (el: Element): boolean => {
    if (el.id === PLAYER_HOST_ID) return true;
    if (ALWAYS_SKIP.has(el.tagName.toUpperCase())) return true;
    if (scope === "page" && el !== root) {
      if (PAGE_CHROME_SKIP.has(el.tagName)) return true;
      const role = el.getAttribute("role");
      if (role && PAGE_CHROME_ROLES.has(role)) return true;
      // A site header outside the article; headers inside it hold the title.
      if (el.tagName === "HEADER" && !el.closest("article, main, [role=main]")) return true;
    }
    return isHidden(el);
  };
}

const CANDIDATE_SELECTOR = [
  "article",
  "main",
  "[role=main]",
  "[itemprop=articleBody]",
  ".post-content",
  ".entry-content",
  ".article-body",
  ".article-content",
  "#content",
  "#main",
].join(",");

const TEXT_BLOCKS = "p, li, blockquote, pre, h1, h2, h3, h4, h5, h6, dd, td, figcaption";

function linkText(el: Element): number {
  let n = 0;
  el.querySelectorAll("a").forEach((a) => (n += (a.textContent ?? "").trim().length));
  return n;
}

/** Text in paragraph-like blocks, discounted by how much of it is links. */
function contentScore(el: Element): number {
  let score = 0;
  el.querySelectorAll(TEXT_BLOCKS).forEach((block) => {
    const len = (block.textContent ?? "").trim().length;
    if (len < 25) return;
    score += len - linkText(block) * 0.75;
  });
  return score;
}

/**
 * Picks the element that holds the main readable content: a semantic
 * container when one holds most of the text, otherwise the element whose
 * paragraphs add up to the most text (a small take on Readability).
 */
export function findReadableRoot(doc: Document): Element {
  const body = doc.body ?? doc.documentElement;
  const scores = new Map<Element, number>();
  doc.querySelectorAll("p, pre, blockquote").forEach((p) => {
    const len = (p.textContent ?? "").trim().length;
    if (len < 40) return;
    const weight = len - linkText(p) * 0.75;
    const parent = p.parentElement;
    if (parent) scores.set(parent, (scores.get(parent) ?? 0) + weight);
    const grand = parent?.parentElement;
    if (grand) scores.set(grand, (scores.get(grand) ?? 0) + weight / 2);
  });
  let best: Element | null = null;
  let bestScore = 0;
  for (const [el, score] of scores) {
    if (score > bestScore) {
      best = el;
      bestScore = score;
    }
  }

  let semantic: Element | null = null;
  let semanticScore = 0;
  doc.querySelectorAll(CANDIDATE_SELECTOR).forEach((el) => {
    const score = contentScore(el);
    if (score > semanticScore) {
      semantic = el;
      semanticScore = score;
    }
  });

  const totalScore = contentScore(body);
  if (semantic && semanticScore >= totalScore * 0.5) return semantic;
  if (best && bestScore >= 200) {
    // Climb while the parent adds little besides the chosen element, so
    // headings that sit just outside the paragraph container are included.
    let el: Element = best;
    while (el.parentElement && el.parentElement !== body && contentScore(el.parentElement) <= contentScore(el) * 1.25) {
      el = el.parentElement;
    }
    return el;
  }
  return body;
}

export function currentSelectionRange(doc: Document): Range | null {
  const selection = doc.getSelection();
  if (!selection || selection.rangeCount === 0 || selection.isCollapsed) return null;
  const range = selection.getRangeAt(0);
  if (!/[\p{L}\p{N}]/u.test(range.toString())) return null;
  return range;
}

function rootElementOf(node: Node): Element {
  return node.nodeType === Node.ELEMENT_NODE ? (node as Element) : (node.parentElement ?? node.ownerDocument!.body);
}

/** Extracts the readable text of the page, or of the selection if asked. */
export function extract(doc: Document, scope: "page" | "selection" | "auto"): Extraction | null {
  const range = scope === "page" ? null : currentSelectionRange(doc);
  if (scope === "selection" && !range) return null;
  const lang = doc.documentElement.lang || undefined;
  if (range) {
    const root = rootElementOf(range.commonAncestorContainer);
    const map = buildTextMap(root, { range, skip: makeSkip("selection", root) });
    const sentences = splitSentences(map.text, lang);
    if (sentences.length > 0) {
      return { scope: "selection", root, map, sentences, title: doc.title };
    }
    if (scope === "selection") return null;
  }
  const root = findReadableRoot(doc);
  const map = buildTextMap(root, { skip: makeSkip("page", root) });
  const sentences = splitSentences(map.text, lang);
  if (sentences.length === 0) return null;
  return { scope: "page", root, map, sentences, title: doc.title };
}

/** Index of the sentence containing flat character `index`, or -1. */
export function sentenceIndexAt(sentences: SentenceSpan[], index: number): number {
  if (index < 0) return -1;
  let lo = 0;
  let hi = sentences.length - 1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    const s = sentences[mid]!;
    if (index < s.start) hi = mid - 1;
    else if (index >= s.end) lo = mid + 1;
    else return mid;
  }
  // Between sentences: start at the next one.
  return lo < sentences.length ? lo : -1;
}
