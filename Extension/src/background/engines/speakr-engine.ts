import type { FromApp } from "../../shared/bridge";
import type { VoiceOption } from "../../shared/messages";
import { estimateDurationMs, estimateWordTimings } from "../../shared/timing";
import type { NativeLink } from "../native-link";
import { WordClock } from "../word-clock";
import { EngineError, type EngineCallbacks, type StartOptions, type VoiceEngine } from "./types";

const FIRST_AUDIO_TIMEOUT_MS = 45_000;

/**
 * Reads with the Speakr app's local voices (Kokoro, Apple, Chatterbox). The
 * app plays the audio through its own pipeline, so its floating controller,
 * media keys and Now Playing stay in sync; it reports each sentence as it
 * starts. Kokoro gives no word timings, so word highlighting is estimated
 * from the sentence's audio duration.
 */
export class SpeakrEngine implements VoiceEngine {
  readonly id = "speakr" as const;
  private session: string | null = null;
  private sentences: string[] = [];
  private rate = 1;
  private callbacks: EngineCallbacks | null = null;
  private clock: WordClock | null = null;
  private paused = false;
  private unsubscribe: (() => void) | null = null;
  private watchdog: ReturnType<typeof setTimeout> | undefined;

  constructor(private readonly link: NativeLink) {}

  async listVoices(): Promise<VoiceOption[]> {
    const hello = await this.link.ready(4000, true);
    return (hello?.voices ?? []).map((v) => ({ id: String(v.id), label: v.name }));
  }

  start(sentences: string[], fromIndex: number, options: StartOptions, callbacks: EngineCallbacks): void {
    this.stop();
    const session = crypto.randomUUID();
    this.session = session;
    this.sentences = sentences;
    this.rate = options.rate;
    this.callbacks = callbacks;
    callbacks.state("loading");

    let reachedApp = this.link.hello !== null;
    const offMessage = this.link.onMessage((m) => this.handle(session, m));
    const offStatus = this.link.onStatus((status) => {
      if (status === "connected") reachedApp = true;
      if (status === "not-installed" || status === "error" || status === "off"
          || (status === "app-unavailable" && reachedApp)) {
        this.fail(session, status === "error" ? "Lost the connection to the Speakr app." : unavailableMessage(status));
      }
    });
    this.unsubscribe = () => {
      offMessage();
      offStatus();
    };
    const voiceId = options.voiceId !== null && /^-?\d+$/.test(options.voiceId) ? Number(options.voiceId) : undefined;
    this.link.connect(true);
    const sent = this.link.send({
      type: "play",
      session,
      sentences,
      startIndex: fromIndex,
      voiceId,
      rate: options.rate,
      title: options.title,
      launch: true,
    });
    if (!sent) {
      this.fail(session, unavailableMessage(this.link.status));
      return;
    }
    if (this.session === session) {
      this.watchdog = setTimeout(() => this.fail(session, "The Speakr app didn't start playback."), FIRST_AUDIO_TIMEOUT_MS);
    }
  }

  pause(): void {
    if (!this.session) return;
    this.link.send({ type: "pause", session: this.session });
  }

  resume(): void {
    if (!this.session) return;
    this.link.send({ type: "resume", session: this.session });
  }

  stop(): void {
    if (this.session) this.link.send({ type: "stop", session: this.session });
    this.cleanup();
  }

  seek(index: number): void {
    if (!this.session || index < 0 || index >= this.sentences.length) return;
    this.clock?.stop();
    this.link.send({ type: "seek", session: this.session, index });
  }

  setRate(rate: number): void {
    this.rate = rate;
    if (this.session) this.link.send({ type: "rate", session: this.session, rate });
  }

  private handle(session: string, m: FromApp): void {
    if (this.session !== session || !this.callbacks) return;
    const cb = this.callbacks;
    if ("session" in m && m.session !== undefined && m.session !== session) return;
    switch (m.type) {
      case "sentence": {
        clearTimeout(this.watchdog);
        cb.sentence(m.index);
        const text = this.sentences[m.index] ?? "";
        const duration = m.durationMs && m.durationMs > 0 ? m.durationMs : estimateDurationMs(text, this.rate);
        this.clock?.stop();
        this.clock = new WordClock(estimateWordTimings(text, duration), (w) => cb.word(m.index, w.start, w.end));
        this.clock.start();
        if (this.paused) this.clock.pause();
        break;
      }
      case "state":
        this.paused = m.state === "paused";
        if (m.state === "preparing") this.clock?.stop();
        else if (m.state === "paused") this.clock?.pause();
        else this.clock?.resume();
        cb.state(m.state === "preparing" ? "loading" : m.state);
        break;
      case "finished":
        this.cleanup();
        cb.finished();
        break;
      case "ended":
        this.cleanup();
        cb.stoppedExternally();
        break;
      case "error":
        if (m.session === session || m.code === "app-unavailable") this.fail(session, m.message, m.index);
        break;
      default:
        break;
    }
  }

  private fail(session: string, message: string, index?: number): void {
    if (this.session !== session) return;
    const cb = this.callbacks;
    this.cleanup();
    this.link.send({ type: "stop", session });
    cb?.error(new EngineError("unavailable", message), index);
  }

  private cleanup(): void {
    clearTimeout(this.watchdog);
    this.clock?.stop();
    this.clock = null;
    this.unsubscribe?.();
    this.unsubscribe = null;
    this.session = null;
    this.callbacks = null;
    this.paused = false;
  }
}

export function unavailableMessage(status: string): string {
  switch (status) {
    case "not-installed":
      return "Speakr's browser companion isn't set up. In the Speakr app, open Settings and turn on Browser companion.";
    case "app-unavailable":
      return "The Speakr app isn't running, or Browser companion is off in its Settings.";
    case "off":
      return "The link to the Speakr app is turned off in these options.";
    case "connecting":
      return "Connecting to the Speakr app\u2026";
    default:
      return "Couldn't reach the Speakr app.";
  }
}
