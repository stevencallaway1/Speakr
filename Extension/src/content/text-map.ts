/**
 * A flat, whitespace-normalized copy of the readable text on a page, with a
 * map from every character back to the DOM text node and offset it came
 * from. Block boundaries become "\n" (not mapped to any node).
 */
export interface TextSegment {
  node: Text;
  flatStart: number;
  /** Exclusive. */
  flatEnd: number;
  /** offsets[i] is the node offset of flat character flatStart + i. */
  offsets: Int32Array;
}

export class TextMap {
  private readonly byNode = new Map<Text, TextSegment>();

  constructor(
    readonly text: string,
    readonly segments: TextSegment[],
  ) {
    for (const seg of segments) this.byNode.set(seg.node, seg);
  }

  /** A DOM Range covering flat characters [start, end), or null. */
  rangeFor(start: number, end: number): Range | null {
    if (end <= start || this.segments.length === 0) return null;
    const first = this.segmentAtOrAfter(start);
    const last = this.segmentAtOrBefore(end - 1);
    if (!first || !last || first.flatStart >= end || last.flatEnd <= start) return null;
    const s = Math.max(start, first.flatStart);
    const e = Math.min(end, last.flatEnd);
    const doc = first.node.ownerDocument;
    const range = doc.createRange();
    try {
      range.setStart(first.node, first.offsets[s - first.flatStart]!);
      range.setEnd(last.node, last.offsets[e - 1 - last.flatStart]! + 1);
    } catch {
      return null;
    }
    return range;
  }

  /** The flat index for a DOM position, or -1 if it is not in the map. */
  indexAt(node: Node, offset: number): number {
    const seg = node.nodeType === Node.TEXT_NODE ? this.byNode.get(node as Text) : undefined;
    if (!seg) return -1;
    const { offsets } = seg;
    let lo = 0;
    let hi = offsets.length - 1;
    let found = offsets.length - 1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      if (offsets[mid]! >= offset) {
        found = mid;
        hi = mid - 1;
      } else {
        lo = mid + 1;
      }
    }
    return seg.flatStart + found;
  }

  /** True if every mapped node is still attached to the document. */
  isConnected(): boolean {
    return this.segments.every((s) => s.node.isConnected);
  }

  private segmentAtOrAfter(index: number): TextSegment | undefined {
    let lo = 0;
    let hi = this.segments.length - 1;
    let found: TextSegment | undefined;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      const seg = this.segments[mid]!;
      if (seg.flatEnd > index) {
        found = seg;
        hi = mid - 1;
      } else {
        lo = mid + 1;
      }
    }
    return found;
  }

  private segmentAtOrBefore(index: number): TextSegment | undefined {
    let lo = 0;
    let hi = this.segments.length - 1;
    let found: TextSegment | undefined;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1;
      const seg = this.segments[mid]!;
      if (seg.flatStart <= index) {
        found = seg;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found;
  }
}

const BLOCK_TAGS = new Set([
  "ADDRESS", "ARTICLE", "ASIDE", "BLOCKQUOTE", "BR", "DD", "DETAILS", "DIV", "DL", "DT",
  "FIELDSET", "FIGCAPTION", "FIGURE", "FOOTER", "FORM", "H1", "H2", "H3", "H4", "H5", "H6",
  "HEADER", "HR", "LI", "MAIN", "NAV", "OL", "P", "PRE", "SECTION", "SUMMARY", "TABLE",
  "TBODY", "TD", "TH", "THEAD", "TR", "UL",
]);

export function isBlock(el: Element): boolean {
  if (BLOCK_TAGS.has(el.tagName)) return true;
  const display = el.ownerDocument.defaultView?.getComputedStyle(el).display ?? "";
  return display !== "" && !display.startsWith("inline") && display !== "contents" && display !== "none";
}

export interface BuildOptions {
  /** Limit to the text inside this range (a user selection). */
  range?: Range;
  /** Return true to leave an element and its subtree out. */
  skip: (el: Element) => boolean;
}

/** Walks `root` in document order and builds the flat text and its map. */
export function buildTextMap(root: Node, options: BuildOptions): TextMap {
  const doc = root.ownerDocument ?? (root as Document);
  // acceptNode runs in document order as the walker advances, so it can note
  // line breaks that fall between two accepted text nodes.
  let pendingBreak = false;
  const walker = doc.createTreeWalker(root, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, {
    acceptNode(node) {
      if (node.nodeType === Node.ELEMENT_NODE) {
        const el = node as Element;
        if (options.skip(el)) return NodeFilter.FILTER_REJECT;
        if (el.tagName === "BR" || el.tagName === "HR") pendingBreak = true;
        return NodeFilter.FILTER_SKIP;
      }
      if (options.range && !options.range.intersectsNode(node)) return NodeFilter.FILTER_REJECT;
      return NodeFilter.FILTER_ACCEPT;
    },
  });

  const blockCache = new Map<Element, Element | null>();
  const blockOf = (node: Node): Element | null => {
    const start = node.parentElement;
    if (!start) return null;
    if (blockCache.has(start)) return blockCache.get(start)!;
    let el: Element | null = start;
    while (el && el !== root && !isBlock(el)) el = el.parentElement;
    const block = el ?? null;
    blockCache.set(start, block);
    return block;
  };

  let text = "";
  const segments: TextSegment[] = [];
  let lastBlock: Element | null | undefined;

  for (let node = walker.nextNode() as Text | null; node; node = walker.nextNode() as Text | null) {
    const data = node.data;
    let from = 0;
    let to = data.length;
    if (options.range) {
      if (node === options.range.startContainer) from = options.range.startOffset;
      if (node === options.range.endContainer) to = options.range.endOffset;
    }
    if (from >= to) continue;

    const block = blockOf(node);
    if (text.length > 0 && (block !== lastBlock || pendingBreak) && !text.endsWith("\n")) {
      const last = segments[segments.length - 1];
      if (text.endsWith(" ") && last && last.flatEnd === text.length) {
        text = text.slice(0, -1);
        last.flatEnd -= 1;
        last.offsets = last.offsets.subarray(0, last.offsets.length - 1);
        if (last.flatEnd === last.flatStart) segments.pop();
      }
      text += "\n";
    }
    pendingBreak = false;
    lastBlock = block;

    const offsets: number[] = [];
    let chunk = "";
    for (let i = from; i < to; i++) {
      const ch = data[i]!;
      if (/\s/.test(ch)) {
        const prev = chunk.length > 0 ? chunk[chunk.length - 1] : text[text.length - 1];
        if (prev === undefined || prev === " " || prev === "\n") continue;
        chunk += " ";
      } else {
        chunk += ch;
      }
      offsets.push(i);
    }
    if (chunk.length === 0) continue;
    segments.push({
      node,
      flatStart: text.length,
      flatEnd: text.length + chunk.length,
      offsets: Int32Array.from(offsets),
    });
    text += chunk;
  }
  return new TextMap(text, segments);
}
