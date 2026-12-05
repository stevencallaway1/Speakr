export type EngineId = "browser" | "speakr" | "speechify";

export const ENGINE_LABELS: Record<EngineId, string> = {
  browser: "Chrome voices",
  speakr: "Speakr app (local)",
  speechify: "Speechify",
};

export const SPEECHIFY_MODELS = ["simba-3.5", "simba-3.2", "simba-3.0"] as const;
export type SpeechifyModel = (typeof SPEECHIFY_MODELS)[number];

export interface Settings {
  engine: EngineId;
  rate: number;
  browserVoice: string | null;
  speakrVoice: number | null;
  speechifyVoice: string | null;
  speechifyModel: SpeechifyModel;
  autoScroll: boolean;
  /** Keep a native-messaging link to the Speakr app open so its voices and
   * its Read This hotkey work from the browser. */
  speakrLink: boolean;
}

export const DEFAULT_SETTINGS: Settings = {
  engine: "browser",
  rate: 1,
  browserVoice: null,
  speakrVoice: null,
  speechifyVoice: null,
  speechifyModel: "simba-3.5",
  autoScroll: true,
  speakrLink: true,
};

export const MIN_RATE = 0.5;
export const MAX_RATE = 4.5;
export const RATE_STEP = 0.1;

export function clampRate(rate: number): number {
  if (!Number.isFinite(rate)) return 1;
  const clamped = Math.min(MAX_RATE, Math.max(MIN_RATE, rate));
  return Math.round(clamped * 10) / 10;
}

const ENGINE_IDS: readonly EngineId[] = ["browser", "speakr", "speechify"];

export function normalizeSettings(raw: unknown): Settings {
  const s = (raw && typeof raw === "object" ? raw : {}) as Partial<Record<keyof Settings, unknown>>;
  const str = (v: unknown) => (typeof v === "string" && v.length > 0 ? v : null);
  return {
    engine: ENGINE_IDS.includes(s.engine as EngineId) ? (s.engine as EngineId) : DEFAULT_SETTINGS.engine,
    rate: clampRate(typeof s.rate === "number" ? s.rate : DEFAULT_SETTINGS.rate),
    browserVoice: str(s.browserVoice),
    speakrVoice: typeof s.speakrVoice === "number" && Number.isInteger(s.speakrVoice) ? s.speakrVoice : null,
    speechifyVoice: str(s.speechifyVoice),
    speechifyModel: SPEECHIFY_MODELS.includes(s.speechifyModel as SpeechifyModel)
      ? (s.speechifyModel as SpeechifyModel)
      : DEFAULT_SETTINGS.speechifyModel,
    autoScroll: typeof s.autoScroll === "boolean" ? s.autoScroll : DEFAULT_SETTINGS.autoScroll,
    speakrLink: typeof s.speakrLink === "boolean" ? s.speakrLink : DEFAULT_SETTINGS.speakrLink,
  };
}

/** Storage keys. The Speechify key is stored on its own so settings can be
 * sent to pages without it. */
export const STORAGE = {
  settings: "settings",
  speechifyKey: "speechifyKey",
  speechifyBaseUrl: "speechifyBaseUrl",
} as const;

export const SPEECHIFY_DEFAULT_BASE_URL = "https://api.speechify.ai";
