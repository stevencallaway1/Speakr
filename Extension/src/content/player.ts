import type { PlayerState } from "../shared/messages";
import { ENGINE_LABELS, MAX_RATE, MIN_RATE, RATE_STEP, clampRate, type EngineId } from "../shared/settings";
import { PLAYER_HOST_ID } from "./extract";

export interface PlayerCallbacks {
  playPause(): void;
  previous(): void;
  next(): void;
  close(): void;
  rate(rate: number): void;
  engine(engine: EngineId): void;
}

const ICONS = {
  play: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.5v13a1 1 0 0 0 1.5.86l10.4-6.5a1 1 0 0 0 0-1.72L9.5 4.64A1 1 0 0 0 8 5.5Z"/></svg>',
  pause: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="6.5" y="5" width="4" height="14" rx="1.2"/><rect x="13.5" y="5" width="4" height="14" rx="1.2"/></svg>',
  prev: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="6" width="2.4" height="12" rx="1"/><path d="M19 6.9v10.2a.9.9 0 0 1-1.4.75L10 12.75a.9.9 0 0 1 0-1.5l7.6-5.1A.9.9 0 0 1 19 6.9Z"/></svg>',
  next: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="16.6" y="6" width="2.4" height="12" rx="1"/><path d="M5 6.9v10.2a.9.9 0 0 0 1.4.75L14 12.75a.9.9 0 0 0 0-1.5L6.4 6.15A.9.9 0 0 0 5 6.9Z"/></svg>',
  close: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.7 5.3 12 10.6l5.3-5.3 1.4 1.4-5.3 5.3 5.3 5.3-1.4 1.4-5.3-5.3-5.3 5.3-1.4-1.4 5.3-5.3-5.3-5.3Z"/></svg>',
  wave: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="2" y="9" width="2.6" height="6" rx="1.3"/><rect x="6.4" y="6" width="2.6" height="12" rx="1.3"/><rect x="10.8" y="3" width="2.6" height="18" rx="1.3"/><rect x="15.2" y="6" width="2.6" height="12" rx="1.3"/><rect x="19.6" y="9" width="2.6" height="6" rx="1.3"/></svg>',
};

const STYLES = `
:host { all: initial; }
.card {
  position: fixed; right: 20px; bottom: 20px; z-index: 2147483647;
  width: 340px; box-sizing: border-box; padding: 12px 14px 12px;
  font: 13px/1.35 -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
  color: #f4f3ff; background: rgba(28, 26, 46, 0.97);
  border: 1px solid rgba(255,255,255,0.08); border-radius: 16px;
  box-shadow: 0 12px 40px rgba(15, 12, 40, 0.35), 0 2px 8px rgba(0,0,0,0.2);
  user-select: none; -webkit-user-select: none;
}
.head { display: flex; align-items: center; gap: 8px; cursor: grab; }
.head.dragging { cursor: grabbing; }
.brand { display: flex; align-items: center; gap: 6px; font-weight: 650; letter-spacing: 0.01em; }
.brand svg { width: 16px; height: 16px; fill: #a99cff; }
.brand.speaking svg rect { animation: bounce 1s ease-in-out infinite; transform-origin: center; }
.brand.speaking svg rect:nth-child(2) { animation-delay: .15s } .brand.speaking svg rect:nth-child(3) { animation-delay: .3s }
.brand.speaking svg rect:nth-child(4) { animation-delay: .45s } .brand.speaking svg rect:nth-child(5) { animation-delay: .6s }
@keyframes bounce { 0%,100% { transform: scaleY(1) } 50% { transform: scaleY(.55) } }
.spacer { flex: 1; }
select.engine {
  font: inherit; font-size: 12px; color: #d9d5ff; background: rgba(255,255,255,0.07);
  border: 1px solid rgba(255,255,255,0.12); border-radius: 8px; padding: 3px 6px; max-width: 150px; cursor: pointer;
}
button { all: unset; box-sizing: border-box; cursor: pointer; display: inline-flex; align-items: center; justify-content: center; border-radius: 999px; color: #f4f3ff; }
button:focus-visible, select:focus-visible { outline: 2px solid #a99cff; outline-offset: 2px; }
button svg { width: 18px; height: 18px; fill: currentColor; }
.icon { width: 30px; height: 30px; }
.icon:hover { background: rgba(255,255,255,0.09); }
.close svg { width: 15px; height: 15px; }
.sentence {
  margin: 10px 0 8px; min-height: 36px; color: #cfcbea; font-size: 13px;
  display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden;
}
.bar { height: 4px; border-radius: 999px; background: rgba(255,255,255,0.1); overflow: hidden; }
.fill { height: 100%; width: 0; background: linear-gradient(90deg, #7c6cff, #b9a8ff); transition: width .25s ease; }
.row { display: flex; align-items: center; gap: 6px; margin-top: 10px; }
.count { font-size: 12px; color: #a7a2c9; min-width: 64px; font-variant-numeric: tabular-nums; }
.main { width: 44px; height: 44px; background: #7c6cff; box-shadow: 0 4px 14px rgba(124,108,255,.45); }
.main:hover { background: #8d7fff; }
.main svg { width: 22px; height: 22px; }
.main[data-state=loading] svg { opacity: .55; }
.speed { display: flex; align-items: center; gap: 2px; margin-left: auto; }
.speed .icon { width: 26px; height: 26px; font-size: 16px; font-weight: 600; }
.rate { min-width: 40px; text-align: center; font-variant-numeric: tabular-nums; font-weight: 600; }
.notice { margin-top: 8px; font-size: 12px; color: #ffd38a; display: none; }
.notice.show { display: block; }
.notice.error { color: #ff9c9c; }
.notice.info { color: #b8b3da; }
`;

export class Player {
  private host: HTMLElement | null = null;
  private els!: {
    card: HTMLElement;
    head: HTMLElement;
    brand: HTMLElement;
    engine: HTMLSelectElement;
    sentence: HTMLElement;
    fill: HTMLElement;
    count: HTMLElement;
    main: HTMLButtonElement;
    rate: HTMLElement;
    notice: HTMLElement;
  };
  private state: PlayerState = "idle";
  private rate = 1;
  private noticeTimer: ReturnType<typeof setTimeout> | undefined;

  constructor(
    private readonly doc: Document,
    private readonly cb: PlayerCallbacks,
  ) {}

  get mounted(): boolean {
    return this.host?.isConnected ?? false;
  }

  mount(): void {
    if (this.mounted) return;
    const host = this.doc.createElement("div");
    host.id = PLAYER_HOST_ID;
    const shadow = host.attachShadow({ mode: "open" });
    // Constructed stylesheets are not subject to the page's style-src CSP.
    const sheet = new CSSStyleSheet();
    sheet.replaceSync(STYLES);
    shadow.adoptedStyleSheets = [sheet];

    const card = this.doc.createElement("div");
    card.className = "card";
    card.setAttribute("role", "region");
    card.setAttribute("aria-label", "Speakr player");
    card.innerHTML = `
      <div class="head" part="head">
        <span class="brand">${ICONS.wave}<span>Speakr</span></span>
        <span class="spacer"></span>
        <select class="engine" aria-label="Voice source">
          ${(Object.keys(ENGINE_LABELS) as EngineId[]).map((id) => `<option value="${id}">${ENGINE_LABELS[id]}</option>`).join("")}
        </select>
        <button class="icon close" data-action="close" aria-label="Close player" title="Close">${ICONS.close}</button>
      </div>
      <div class="sentence" aria-live="off"></div>
      <div class="bar"><div class="fill"></div></div>
      <div class="row">
        <span class="count"></span>
        <button class="icon" data-action="previous" aria-label="Previous sentence" title="Previous sentence">${ICONS.prev}</button>
        <button class="main" data-action="playPause" aria-label="Play" title="Play">${ICONS.play}</button>
        <button class="icon" data-action="next" aria-label="Next sentence" title="Next sentence">${ICONS.next}</button>
        <span class="speed">
          <button class="icon" data-action="slower" aria-label="Slower" title="Slower">&minus;</button>
          <span class="rate" aria-live="polite">1.0&times;</span>
          <button class="icon" data-action="faster" aria-label="Faster" title="Faster">+</button>
        </span>
      </div>
      <div class="notice" role="status"></div>`;
    shadow.append(card);
    const q = <T extends Element>(sel: string) => card.querySelector(sel) as T;
    this.els = {
      card,
      head: q(".head"),
      brand: q(".brand"),
      engine: q(".engine"),
      sentence: q(".sentence"),
      fill: q(".fill"),
      count: q(".count"),
      main: q(".main"),
      rate: q(".rate"),
      notice: q(".notice"),
    };
    card.addEventListener("click", (e) => {
      const action = (e.target as Element).closest("button")?.dataset.action;
      if (!action) return;
      e.stopPropagation();
      if (action === "slower") this.cb.rate(clampRate(this.rate - RATE_STEP));
      else if (action === "faster") this.cb.rate(clampRate(this.rate + RATE_STEP));
      else (this.cb[action as "playPause" | "previous" | "next" | "close"])();
    });
    this.els.engine.addEventListener("change", () => this.cb.engine(this.els.engine.value as EngineId));
    this.enableDrag();
    (this.doc.body ?? this.doc.documentElement).append(host);
    this.host = host;
    this.render();
  }

  unmount(): void {
    this.host?.remove();
    this.host = null;
  }

  setStatus(state: PlayerState, engine: EngineId, rate: number): void {
    this.state = state;
    this.rate = rate;
    if (this.mounted) {
      this.els.engine.value = engine;
      this.render();
    }
  }

  setProgress(index: number, total: number, sentence: string): void {
    if (!this.mounted) return;
    this.els.sentence.textContent = sentence;
    this.els.count.textContent = total > 0 ? `${index + 1} / ${total}` : "";
    this.els.fill.style.width = total > 0 ? `${((index + 1) / total) * 100}%` : "0";
  }

  notice(message: string, level: "info" | "warning" | "error" = "warning", sticky = false): void {
    if (!this.mounted) return;
    clearTimeout(this.noticeTimer);
    const n = this.els.notice;
    n.textContent = message;
    n.className = `notice show ${level}`;
    if (!sticky) this.noticeTimer = setTimeout(() => (n.className = "notice"), 8000);
  }

  private render(): void {
    const playing = this.state === "playing" || this.state === "loading";
    const { main, rate, brand } = this.els;
    main.innerHTML = playing ? ICONS.pause : ICONS.play;
    main.dataset.state = this.state;
    const label = playing ? "Pause" : this.state === "paused" ? "Resume" : "Play";
    main.setAttribute("aria-label", label);
    main.title = label;
    rate.textContent = `${this.rate.toFixed(1)}\u00d7`;
    brand.classList.toggle("speaking", this.state === "playing");
    (this.els.card.querySelector('[data-action="slower"]') as HTMLButtonElement).toggleAttribute("disabled", this.rate <= MIN_RATE);
    (this.els.card.querySelector('[data-action="faster"]') as HTMLButtonElement).toggleAttribute("disabled", this.rate >= MAX_RATE);
  }

  private enableDrag(): void {
    const { head, card } = this.els;
    let startX = 0;
    let startY = 0;
    let originRight = 0;
    let originBottom = 0;
    const move = (e: PointerEvent) => {
      const right = Math.max(0, originRight - (e.clientX - startX));
      const bottom = Math.max(0, originBottom - (e.clientY - startY));
      card.style.right = `${Math.min(right, window.innerWidth - card.offsetWidth)}px`;
      card.style.bottom = `${Math.min(bottom, window.innerHeight - card.offsetHeight)}px`;
    };
    const up = () => {
      head.classList.remove("dragging");
      window.removeEventListener("pointermove", move);
      window.removeEventListener("pointerup", up);
    };
    head.addEventListener("pointerdown", (e) => {
      if ((e.target as Element).closest("button, select")) return;
      startX = e.clientX;
      startY = e.clientY;
      const rect = card.getBoundingClientRect();
      originRight = window.innerWidth - rect.right;
      originBottom = window.innerHeight - rect.bottom;
      head.classList.add("dragging");
      window.addEventListener("pointermove", move);
      window.addEventListener("pointerup", up);
    });
  }
}
