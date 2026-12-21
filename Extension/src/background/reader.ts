import type { PageToWorker, PlayerState, WorkerToPage } from "../shared/messages";
import { ENGINE_LABELS, clampRate, type EngineId, type Settings } from "../shared/settings";
import { EngineError, type EngineCallbacks, type VoiceEngine } from "./engines/types";

/** The page end of a reading session (a chrome.runtime.Port in the extension). */
export interface PageLink {
  post(message: WorkerToPage): void;
}

export interface ReaderDeps {
  engines: Record<EngineId, VoiceEngine>;
  settings(): Settings;
  saveSettings(patch: Partial<Settings>): void;
  /** Why an engine cannot be used right now, or null if it can. */
  unavailableReason(engine: EngineId): Promise<string | null>;
}

interface Session {
  page: PageLink;
  sentences: string[];
  title: string;
  index: number;
  engine: VoiceEngine;
  state: PlayerState;
  startOnResume: boolean;
  /** Bumped whenever the engine is (re)started, to drop stale callbacks. */
  generation: number;
}

/**
 * Owns the single active reading session: picks the engine, relays progress
 * to the page, and falls back to Chrome voices when another engine fails.
 */
export class Reader {
  private session: Session | null = null;

  constructor(private readonly deps: ReaderDeps) {}

  get active(): Session | null {
    return this.session;
  }

  async handle(page: PageLink, message: PageToWorker): Promise<void> {
    const s = this.session;
    if (message.type === "start") {
      await this.start(page, message.sentences, message.startIndex, message.title);
      return;
    }
    if (message.type === "rate") {
      const rate = clampRate(message.rate);
      this.deps.saveSettings({ rate });
      if (s && s.page === page) {
        s.engine.setRate(rate);
        this.postStatus(s);
      } else {
        page.post(this.statusMessage("idle", this.deps.settings().engine));
      }
      return;
    }
    if (message.type === "engine") {
      this.deps.saveSettings({ engine: message.engine });
      if (s && s.page === page && s.state !== "idle") {
        await this.start(page, s.sentences, s.index, s.title);
      } else {
        page.post(this.statusMessage("idle", message.engine));
      }
      return;
    }
    if (!s || s.page !== page) return;
    switch (message.type) {
      case "pause":
        s.engine.pause();
        break;
      case "resume":
        this.resume(s);
        break;
      case "seek":
        if (message.index < 0 || message.index >= s.sentences.length) break;
        s.index = message.index;
        if (!s.startOnResume) s.engine.seek(message.index);
        break;
      case "stop":
        this.stop();
        break;
    }
  }

  /** The page went away (tab closed, navigated or the player was closed). */
  pageGone(page: PageLink): void {
    if (this.session?.page === page) this.stop();
  }

  stop(): void {
    const s = this.session;
    if (!s) return;
    this.session = null;
    s.generation++;
    s.engine.stop();
  }

  /** Stops reading and closes the player in its page. False if nothing was being read. */
  close(): boolean {
    const s = this.session;
    if (!s) return false;
    this.stop();
    s.page.post({ type: "close" });
    return true;
  }

  togglePause(): boolean {
    const s = this.session;
    if (!s) return false;
    if (s.state === "paused") this.resume(s);
    else s.engine.pause();
    return true;
  }

  private async start(page: PageLink, sentences: string[], startIndex: number, title: string): Promise<void> {
    const previous = this.session;
    if (previous) {
      this.stop();
      if (previous.page !== page) previous.page.post(this.statusMessage("idle", previous.engine.id));
    }
    const settings = this.deps.settings();
    const engineId = settings.engine;
    const session: Session = {
      page,
      sentences,
      title,
      index: startIndex,
      engine: this.deps.engines[engineId],
      state: "loading",
      startOnResume: false,
      generation: 0,
    };
    this.session = session;
    const reason = await this.deps.unavailableReason(engineId);
    // The tab can close or start a different read while settings are loading.
    if (this.session !== session) return;
    if (reason && engineId !== "browser") {
      page.post({ type: "notice", level: "warning", message: `${reason} Using Chrome voices instead.` });
      session.engine = this.deps.engines.browser;
    }
    this.run(session, session.index);
  }

  private resume(s: Session): void {
    if (s.startOnResume) this.run(s, s.index);
    else s.engine.resume();
  }

  private run(s: Session, fromIndex: number): void {
    s.startOnResume = false;
    const gen = ++s.generation;
    const settings = this.deps.settings();
    const current = () => this.session === s && s.generation === gen;
    const voiceId =
      s.engine.id === "browser" ? settings.browserVoice
      : s.engine.id === "speechify" ? settings.speechifyVoice
      : settings.speakrVoice !== null ? String(settings.speakrVoice) : null;
    const callbacks: EngineCallbacks = {
      sentence: (index) => {
        if (!current()) return;
        s.index = index;
        s.page.post({ type: "sentence", index });
      },
      word: (index, start, end) => {
        if (!current()) return;
        if (s.index === index) s.page.post({ type: "word", index, start, end });
      },
      state: (state) => {
        if (!current()) return;
        s.state = state;
        this.postStatus(s);
      },
      finished: () => {
        if (!current()) return;
        this.session = null;
        s.state = "idle";
        this.postStatus(s);
        s.page.post({ type: "finished" });
      },
      stoppedExternally: () => {
        if (!current()) return;
        this.session = null;
        s.state = "idle";
        this.postStatus(s);
        s.page.post({ type: "notice", level: "info", message: "Stopped in the Speakr app." });
      },
      error: (error: EngineError, index?: number) => {
        if (!current()) return;
        if (index !== undefined && index >= 0 && index < s.sentences.length) s.index = index;
        this.fallBack(s, error);
      },
    };
    s.state = "loading";
    this.postStatus(s);
    s.engine.start(s.sentences, fromIndex, { voiceId, rate: settings.rate, title: s.title }, callbacks);
  }

  private fallBack(s: Session, error: EngineError): void {
    s.engine.stop();
    if (s.engine.id === "browser") {
      this.session = null;
      s.state = "error";
      this.postStatus(s);
      s.page.post({ type: "notice", level: "error", message: error.message });
      return;
    }
    s.page.post({ type: "notice", level: "warning", message: `${error.message} Switching to Chrome voices.` });
    s.engine = this.deps.engines.browser;
    if (s.state === "paused") {
      s.startOnResume = true;
      this.postStatus(s);
    } else {
      this.run(s, s.index);
    }
  }

  private postStatus(s: Session): void {
    s.page.post(this.statusMessage(s.state, s.engine.id));
  }

  private statusMessage(state: PlayerState, engine: EngineId): WorkerToPage {
    const settings = this.deps.settings();
    return {
      type: "status",
      state,
      engine,
      engineLabel: ENGINE_LABELS[engine],
      rate: settings.rate,
      autoScroll: settings.autoScroll,
    };
  }
}
