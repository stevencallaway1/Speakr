import type { VoiceOption } from "../../shared/messages";
import type { EngineId } from "../../shared/settings";

export type EngineErrorKind = "auth" | "quota" | "rate-limit" | "network" | "unavailable" | "playback" | "no-voice";

export class EngineError extends Error {
  constructor(
    readonly kind: EngineErrorKind,
    message: string,
    /** True when the session should switch to another engine. */
    readonly fatal = true,
  ) {
    super(message);
    this.name = "EngineError";
  }
}

export interface EngineCallbacks {
  /** Sentence `index` has started playing. */
  sentence(index: number): void;
  /** A word in sentence `index` is being spoken; offsets are into that sentence. */
  word(index: number, start: number, end: number): void;
  /** Loading, playing and paused, as heard. */
  state(state: "loading" | "playing" | "paused"): void;
  /** The last sentence finished. */
  finished(): void;
  /** Playback was stopped outside the browser (for example in the Speakr app). */
  stoppedExternally(): void;
  /** `index` is the sentence that failed, when known; a fallback resumes there. */
  error(error: EngineError, index?: number): void;
}

export interface StartOptions {
  voiceId: string | null;
  rate: number;
  title: string;
}

/**
 * A voice source. Engines own the reading queue once started, so an engine
 * that plays audio elsewhere (the Speakr app) can keep playback gapless and
 * report progress back.
 */
export interface VoiceEngine {
  readonly id: EngineId;
  listVoices(): Promise<VoiceOption[]>;
  start(sentences: string[], fromIndex: number, options: StartOptions, callbacks: EngineCallbacks): void;
  pause(): void;
  resume(): void;
  stop(): void;
  seek(index: number): void;
  setRate(rate: number): void;
}

/** One sentence at a time, for engines that cannot queue on their own. */
export interface SentenceSpeaker {
  speak(
    text: string,
    options: { voiceId: string | null; rate: number },
    events: {
      word(start: number, end: number): void;
      started(): void;
      end(): void;
      error(error: EngineError): void;
    },
  ): void;
  pause(): void;
  resume(): void;
  /** Stops the current sentence; no further events for it. */
  cancel(): void;
  /** Change speed in place; return false to have the sentence restarted. */
  setRate?(rate: number): boolean;
  /** Called with the upcoming sentences so audio can be fetched early. */
  prefetch?(texts: string[], options: { voiceId: string | null; rate: number }): void;
}

const MAX_CONSECUTIVE_ERRORS = 2;

/** Drives a SentenceSpeaker through a list of sentences. */
export class SequentialEngine implements VoiceEngine {
  private sentences: string[] = [];
  private index = 0;
  private options: StartOptions = { voiceId: null, rate: 1, title: "" };
  private callbacks: EngineCallbacks | null = null;
  private paused = false;
  private generation = 0;
  /** Skippable errors in a row; a run of them means the engine is broken, not the sentence. */
  private consecutiveErrors = 0;

  constructor(
    readonly id: EngineId,
    private readonly speaker: SentenceSpeaker,
    private readonly voices: () => Promise<VoiceOption[]>,
  ) {}

  listVoices(): Promise<VoiceOption[]> {
    return this.voices();
  }

  start(sentences: string[], fromIndex: number, options: StartOptions, callbacks: EngineCallbacks): void {
    this.stop();
    this.sentences = sentences;
    this.options = options;
    this.callbacks = callbacks;
    this.consecutiveErrors = 0;
    this.playFrom(fromIndex);
  }

  pause(): void {
    if (!this.callbacks || this.paused) return;
    this.paused = true;
    this.speaker.pause();
    this.callbacks.state("paused");
  }

  resume(): void {
    if (!this.callbacks || !this.paused) return;
    this.paused = false;
    this.speaker.resume();
    this.callbacks.state("playing");
  }

  stop(): void {
    this.generation++;
    this.speaker.cancel();
    this.callbacks = null;
    this.paused = false;
  }

  seek(index: number): void {
    if (!this.callbacks || index < 0 || index >= this.sentences.length) return;
    this.consecutiveErrors = 0;
    this.playFrom(index);
  }

  setRate(rate: number): void {
    this.options = { ...this.options, rate };
    if (!this.callbacks) return;
    if (this.speaker.setRate?.(rate)) return;
    if (!this.paused) this.playFrom(this.index);
  }

  private playFrom(index: number): void {
    const callbacks = this.callbacks;
    if (!callbacks) return;
    const gen = ++this.generation;
    this.speaker.cancel();
    this.paused = false;
    this.index = index;
    const text = this.sentences[index];
    if (text === undefined) {
      callbacks.finished();
      return;
    }
    callbacks.state("loading");
    const voice = { voiceId: this.options.voiceId, rate: this.options.rate };
    this.speaker.speak(text, voice, {
      started: () => {
        if (gen !== this.generation) return;
        callbacks.sentence(index);
        callbacks.state(this.paused ? "paused" : "playing");
      },
      word: (start, end) => {
        if (gen === this.generation) callbacks.word(index, start, end);
      },
      end: () => {
        if (gen !== this.generation) return;
        this.consecutiveErrors = 0;
        if (index + 1 >= this.sentences.length) {
          this.generation++;
          this.callbacks = null;
          callbacks.finished();
        } else {
          this.playFrom(index + 1);
        }
      },
      error: (error) => {
        if (gen !== this.generation) return;
        this.consecutiveErrors++;
        if (error.fatal || this.consecutiveErrors >= MAX_CONSECUTIVE_ERRORS) {
          this.generation++;
          callbacks.error(error.fatal ? error : new EngineError(error.kind, error.message), index);
        } else if (index + 1 < this.sentences.length) {
          this.playFrom(index + 1);
        } else {
          callbacks.finished();
        }
      },
    });
    // After speak(), so the current sentence's request goes out first.
    if (gen === this.generation) this.speaker.prefetch?.(this.sentences.slice(index + 1, index + 3), voice);
  }
}
