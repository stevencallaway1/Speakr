/**
 * Messages exchanged with the Speakr app through the `speakr-bridge` native
 * messaging host. Mirrors Sources/SpeakrBridgeProtocol/BridgeMessage.swift;
 * bump BRIDGE_PROTOCOL_VERSION on both sides together.
 */
export const BRIDGE_HOST_NAME = "com.speakr.bridge";
export const BRIDGE_PROTOCOL_VERSION = 1;

export interface BridgeVoice {
  id: number;
  name: string;
}

export type ToApp =
  | { type: "hello"; protocol: number; client: string; version: string }
  | {
      type: "play";
      session: string;
      sentences: string[];
      startIndex: number;
      voiceId?: number;
      rate?: number;
      title?: string;
      /** Ask the host to open Speakr if it is not running. */
      launch?: boolean;
    }
  | { type: "pause"; session: string }
  | { type: "resume"; session: string }
  | { type: "stop"; session: string }
  | { type: "seek"; session: string; index: number }
  | { type: "rate"; session: string; rate: number }
  /** Reply to a `command`: whether the extension acted on it. */
  | { type: "command-result"; id: string; handled: boolean };

export type AppState = "preparing" | "playing" | "paused";

export type FromApp =
  | {
      type: "hello";
      protocol: number;
      app: string;
      version: string;
      voices: BridgeVoice[];
      defaultVoiceId: number;
      speed: number;
    }
  | { type: "sentence"; session: string; index: number; durationMs?: number }
  | { type: "state"; session: string; state: AppState }
  | { type: "finished"; session: string }
  | { type: "ended"; session: string; reason: "replaced" | "stopped" }
  | { type: "command"; id: string; name: "read-page" | "pause-resume" | "stop" }
  /** Sent by the host itself: whether it can currently reach the app. */
  | { type: "link"; app: "connected" | "unavailable" }
  | { type: "error"; session?: string; code: string; message: string; index?: number };
