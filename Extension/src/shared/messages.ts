import type { EngineId } from "./settings";

export type PlayerState = "idle" | "loading" | "playing" | "paused" | "error";

/** Port name for the page <-> service worker connection. */
export const PAGE_PORT = "speakr-page";

export type PageToWorker =
  | { type: "start"; sentences: string[]; startIndex: number; title: string }
  | { type: "pause" }
  | { type: "resume" }
  | { type: "stop" }
  | { type: "seek"; index: number }
  | { type: "rate"; rate: number }
  | { type: "engine"; engine: EngineId };

export type WorkerToPage =
  | {
      type: "status";
      state: PlayerState;
      engine: EngineId;
      engineLabel: string;
      rate: number;
      autoScroll: boolean;
    }
  | { type: "sentence"; index: number }
  | { type: "word"; index: number; start: number; end: number }
  | { type: "finished" }
  /** The reader was stopped from outside the page (Speakr app, shortcut): close the player. */
  | { type: "close" }
  | { type: "notice"; message: string; level: "info" | "warning" | "error" };

/** One-off messages sent to a tab's content script. */
export type TabCommand = { type: "toggle" } | { type: "read"; scope: "page" | "selection" } | { type: "stop" };

/** Messages between the service worker and the offscreen audio document. */
export type ToOffscreen =
  | {
      target: "offscreen";
      type: "play";
      id: number;
      audioBase64: string;
      mime: string;
      rate: number;
      /** Word timings from the API; estimated from `text` when empty. */
      words: WordTiming[];
      text: string;
    }
  | { target: "offscreen"; type: "pause" }
  | { target: "offscreen"; type: "resume" }
  | { target: "offscreen"; type: "stop" }
  | { target: "offscreen"; type: "rate"; rate: number };

export type FromOffscreen =
  | { target: "worker"; type: "audio-word"; id: number; start: number; end: number }
  | { target: "worker"; type: "audio-ended"; id: number }
  | { target: "worker"; type: "audio-error"; id: number; message: string };

/** Messages from the options page to the service worker. */
export type OptionsRequest =
  | { type: "options:voices"; engine: EngineId }
  | { type: "options:test-speechify-key"; key: string }
  | { type: "options:speakr-status" };

export interface WordTiming {
  /** Character offsets into the sentence text. */
  start: number;
  end: number;
  startMs: number;
  endMs: number;
}

export interface VoiceOption {
  id: string;
  label: string;
  lang?: string;
}
