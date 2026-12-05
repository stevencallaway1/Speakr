import { PAGE_PORT, type PageToWorker, type PlayerState, type TabCommand, type WorkerToPage } from "../shared/messages";
import type { EngineId } from "../shared/settings";
import { PLAYER_HOST_ID, currentSelectionRange, extract, sentenceIndexAt, type Extraction } from "./extract";
import { Highlighter } from "./highlight";
import { Player } from "./player";

declare global {
  interface Window {
    __speakrContent?: boolean;
  }
}

const SCROLL_KEYS = new Set(["ArrowUp", "ArrowDown", "PageUp", "PageDown", "Home", "End", " "]);
const USER_SCROLL_GRACE_MS = 4000;

class PageReader {
  private extraction: Extraction | null = null;
  private highlighter: Highlighter | null = null;
  private port: chrome.runtime.Port | null = null;
  private state: PlayerState = "idle";
  private engine: EngineId = "browser";
  private rate = 1;
  private autoScroll = true;
  private currentIndex = -1;
  private lastUserScroll = 0;
  private tipShown = false;
  private readonly player: Player;

  constructor(private readonly doc: Document) {
    this.player = new Player(doc, {
      playPause: () => this.togglePlayback(),
      previous: () => this.seek(this.currentIndex - 1),
      next: () => this.seek(this.currentIndex + 1),
      close: () => this.close(),
      rate: (rate) => this.send({ type: "rate", rate }),
      engine: (engine) => this.send({ type: "engine", engine }),
    });
    const noteScroll = (e: Event) => {
      if (e instanceof KeyboardEvent && !SCROLL_KEYS.has(e.key)) return;
      this.lastUserScroll = Date.now();
    };
    for (const type of ["wheel", "touchmove", "keydown"]) {
      window.addEventListener(type, noteScroll, { passive: true, capture: true });
    }
    doc.addEventListener("click", (e) => this.onAltClick(e), true);
  }

  handle(command: TabCommand): void {
    switch (command.type) {
      case "toggle": {
        const selection = currentSelectionRange(this.doc);
        const selectionIsNew =
          selection !== null &&
          (this.extraction?.scope !== "selection" || this.extraction.map.text.trim() !== selection.toString().replace(/\s+/g, " ").trim());
        if (selectionIsNew || !this.active) this.start(selection ? "selection" : "page", 0);
        else this.togglePlayback();
        break;
      }
      case "read":
        this.start(command.scope, 0);
        break;
      case "stop":
        this.close();
        break;
    }
  }

  private get active(): boolean {
    return this.extraction !== null && this.port !== null && this.state !== "idle" && this.state !== "error";
  }

  private start(scope: "page" | "selection" | "auto", fromIndex: number): void {
    this.highlighter?.clear();
    this.player.mount();
    const extraction = extract(this.doc, scope);
    if (!extraction) {
      this.extraction = null;
      this.player.setProgress(-1, 0, "");
      this.player.notice(
        scope === "selection" ? "Select some text first." : "Speakr couldn't find text to read on this page.",
        "error",
        true,
      );
      return;
    }
    this.begin(extraction, fromIndex);
  }

  private begin(extraction: Extraction, fromIndex: number): void {
    this.extraction = extraction;
    this.highlighter = new Highlighter(extraction.map);
    const start = Math.min(Math.max(fromIndex, 0), extraction.sentences.length - 1);
    this.currentIndex = start;
    this.player.setProgress(start, extraction.sentences.length, extraction.sentences[start]!.text);
    this.send({
      type: "start",
      sentences: extraction.sentences.map((s) => s.text),
      startIndex: start,
      title: extraction.title,
    });
    if (!this.tipShown && extraction.scope === "page") {
      this.tipShown = true;
      this.player.notice("Tip: Alt+click any sentence to read from there.", "info");
    }
  }

  private togglePlayback(): void {
    if (!this.extraction) {
      this.start("auto", 0);
      return;
    }
    if (this.state === "playing" || this.state === "loading") this.send({ type: "pause" });
    else if (this.state === "paused") this.send({ type: "resume" });
    else this.begin(this.extraction, this.state === "idle" && this.currentIndex >= this.extraction.sentences.length - 1 ? 0 : this.currentIndex);
  }

  private seek(index: number): void {
    if (!this.extraction || index < 0 || index >= this.extraction.sentences.length) return;
    if (this.active) {
      this.currentIndex = index;
      this.showSentence(index);
      this.send({ type: "seek", index });
    } else {
      this.begin(this.extraction, index);
    }
  }

  private close(): void {
    if (this.port) {
      this.port.postMessage({ type: "stop" } satisfies PageToWorker);
      this.port.disconnect();
      this.port = null;
    }
    this.highlighter?.clear();
    this.highlighter = null;
    this.extraction = null;
    this.state = "idle";
    this.player.unmount();
  }

  private send(message: PageToWorker): void {
    this.ensurePort().postMessage(message);
  }

  private ensurePort(): chrome.runtime.Port {
    if (this.port) return this.port;
    const port = chrome.runtime.connect({ name: PAGE_PORT });
    port.onMessage.addListener((m: WorkerToPage) => this.onWorkerMessage(m));
    port.onDisconnect.addListener(() => {
      if (this.port !== port) return;
      this.port = null;
      if (this.state === "playing" || this.state === "loading" || this.state === "paused") {
        this.state = "idle";
        this.player.setStatus("idle", this.engine, this.rate);
        this.player.notice("Playback stopped.", "info");
      }
    });
    this.port = port;
    return port;
  }

  private onWorkerMessage(m: WorkerToPage): void {
    switch (m.type) {
      case "close":
        this.close();
        break;
      case "status":
        this.state = m.state;
        this.engine = m.engine;
        this.rate = m.rate;
        this.autoScroll = m.autoScroll;
        this.player.setStatus(m.state, m.engine, m.rate);
        break;
      case "sentence":
        this.currentIndex = m.index;
        this.showSentence(m.index);
        break;
      case "word": {
        if (m.index !== this.currentIndex) {
          this.currentIndex = m.index;
          this.showSentence(m.index);
        }
        const s = this.extraction?.sentences[m.index];
        if (s && this.highlighter) this.highlighter.showWord(s.start + m.start, s.start + m.end);
        break;
      }
      case "finished":
        this.state = "idle";
        this.player.setStatus("idle", this.engine, this.rate);
        this.highlighter?.clear();
        this.player.notice("Finished reading.", "info");
        break;
      case "notice":
        this.player.notice(m.message, m.level, m.level === "error");
        break;
    }
  }

  private showSentence(index: number): void {
    const extraction = this.extraction;
    const s = extraction?.sentences[index];
    if (!extraction || !s) return;
    const range = this.highlighter?.showSentence(s.start, s.end) ?? null;
    this.player.setProgress(index, extraction.sentences.length, s.text);
    if (range) this.follow(range);
  }

  /** Keeps the spoken sentence on screen unless the reader is scrolling. */
  private follow(range: Range): void {
    if (!this.autoScroll || Date.now() - this.lastUserScroll < USER_SCROLL_GRACE_MS) return;
    const rect = range.getBoundingClientRect();
    if (rect.width === 0 && rect.height === 0) return;
    const vh = window.innerHeight;
    if (rect.top >= vh * 0.12 && rect.bottom <= vh * 0.72) return;
    const scroller = this.doc.scrollingElement;
    if (scroller && scroller.scrollHeight > vh + 10) {
      window.scrollBy({ top: rect.top - vh * 0.33, behavior: "smooth" });
    } else {
      range.startContainer.parentElement?.scrollIntoView({ block: "center", behavior: "smooth" });
    }
  }

  private onAltClick(e: MouseEvent): void {
    if (!e.altKey || !this.player.mounted || !this.extraction) return;
    if ((e.target as Element | null)?.closest?.(`#${PLAYER_HOST_ID}`)) return;
    const pos = caretAt(this.doc, e.clientX, e.clientY);
    if (!pos) return;
    const index = sentenceIndexAt(this.extraction.sentences, this.extraction.map.indexAt(pos.node, pos.offset));
    if (index < 0) return;
    e.preventDefault();
    e.stopPropagation();
    this.seek(index);
  }
}

function caretAt(doc: Document, x: number, y: number): { node: Node; offset: number } | null {
  const d = doc as Document & {
    caretPositionFromPoint?: (x: number, y: number) => { offsetNode: Node; offset: number } | null;
  };
  if (typeof d.caretPositionFromPoint === "function") {
    const pos = d.caretPositionFromPoint(x, y);
    return pos ? { node: pos.offsetNode, offset: pos.offset } : null;
  }
  const range = doc.caretRangeFromPoint?.(x, y);
  return range ? { node: range.startContainer, offset: range.startOffset } : null;
}

if (!window.__speakrContent) {
  window.__speakrContent = true;
  const reader = new PageReader(document);
  chrome.runtime.onMessage.addListener((command: TabCommand, _sender, sendResponse) => {
    reader.handle(command);
    sendResponse({ ok: true });
  });
}
