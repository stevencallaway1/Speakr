import type { VoiceOption, WordTiming } from "../../shared/messages";
import type { SpeechifyModel } from "../../shared/settings";
import type { OffscreenAudio } from "../offscreen-client";
import { EngineError, SequentialEngine, type SentenceSpeaker } from "./types";

/** Speechify's per-request limit for /v1/audio/speech. */
export const SPEECHIFY_MAX_INPUT = 2000;

export interface SpeechifyAudio {
  audioBase64: string;
  mime: string;
  words: WordTiming[];
}

export interface SpeechifyConfig {
  key(): Promise<string | null>;
  baseUrl(): Promise<string>;
  model(): SpeechifyModel;
}

interface RawVoice {
  id?: string;
  display_name?: string;
  name?: string;
  locale?: string;
  gender?: string;
  type?: string;
}

const MIME: Record<string, string> = {
  mp3: "audio/mpeg",
  wav: "audio/wav",
  ogg: "audio/ogg",
  aac: "audio/aac",
};

/**
 * Converts Speechify speech marks (a sentence object whose `chunks` are
 * words with character offsets and millisecond times) into word timings,
 * re-anchoring offsets on the word text when they drift.
 */
export function speechMarksToWords(marks: unknown, text: string): WordTiming[] {
  const raw: Array<{ start: number; end: number; startMs: number; endMs: number; value?: string }> = [];
  const visit = (m: unknown): void => {
    if (Array.isArray(m)) {
      m.forEach(visit);
      return;
    }
    if (!m || typeof m !== "object") return;
    const o = m as Record<string, unknown>;
    if (Array.isArray(o.chunks) && o.chunks.length > 0) {
      o.chunks.forEach(visit);
      return;
    }
    if (typeof o.start === "number" && typeof o.end === "number" && typeof o.start_time === "number") {
      raw.push({
        start: o.start,
        end: o.end,
        startMs: o.start_time,
        endMs: typeof o.end_time === "number" ? o.end_time : o.start_time,
        value: typeof o.value === "string" ? o.value : undefined,
      });
    }
  };
  visit(marks);
  raw.sort((a, b) => a.startMs - b.startMs);
  const words: WordTiming[] = [];
  let cursor = 0;
  for (const w of raw) {
    let { start, end } = w;
    if (w.value && text.slice(start, end) !== w.value) {
      const found = text.indexOf(w.value, cursor);
      if (found >= 0) {
        start = found;
        end = found + w.value.length;
      }
    }
    if (end <= start || start < 0 || end > text.length) continue;
    words.push({ start, end, startMs: w.startMs, endMs: w.endMs });
    cursor = end;
  }
  return words;
}

export class SpeechifyClient {
  constructor(private readonly config: SpeechifyConfig) {}

  private async request(path: string, init: RequestInit, key?: string | null): Promise<Response> {
    const apiKey = key ?? (await this.config.key());
    if (!apiKey) throw new EngineError("auth", "Add your Speechify API key in Speakr's options to use Speechify voices.");
    const base = (await this.config.baseUrl()).replace(/\/+$/, "");
    for (let attempt = 0; ; attempt++) {
      let res: Response;
      try {
        res = await fetch(`${base}${path}`, {
          ...init,
          headers: {
            Authorization: `Bearer ${apiKey}`,
            Accept: "application/json",
            ...(init.body ? { "Content-Type": "application/json" } : {}),
          },
        });
      } catch {
        throw new EngineError("network", "Couldn't reach Speechify. Check your connection.");
      }
      if (res.ok) return res;
      if ((res.status === 429 || res.status >= 500) && attempt === 0) {
        await new Promise((r) => setTimeout(r, 1500));
        continue;
      }
      const detail = await res.text().catch(() => "");
      throw errorForStatus(res.status, detail);
    }
  }

  async synthesize(text: string, voiceId: string, model: SpeechifyModel): Promise<SpeechifyAudio> {
    const res = await this.request("/v1/audio/speech", {
      method: "POST",
      body: JSON.stringify({ input: text.slice(0, SPEECHIFY_MAX_INPUT), voice_id: voiceId, model, audio_format: "mp3" }),
    });
    const body = (await res.json()) as { audio_data?: string; audio_format?: string; speech_marks?: unknown };
    if (!body.audio_data) throw new EngineError("playback", "Speechify returned no audio.", false);
    return {
      audioBase64: body.audio_data,
      mime: MIME[body.audio_format ?? "mp3"] ?? "audio/mpeg",
      words: speechMarksToWords(body.speech_marks, text),
    };
  }

  async listVoices(key?: string | null): Promise<RawVoice[]> {
    const res = await this.request("/v1/voices", { method: "GET" }, key);
    const body = (await res.json()) as RawVoice[] | { voices?: RawVoice[] };
    return Array.isArray(body) ? body : (body.voices ?? []);
  }
}

function errorForStatus(status: number, detail: string): EngineError {
  const suffix = detail ? ` (${detail.slice(0, 160)})` : "";
  if (status === 401 || status === 403) return new EngineError("auth", "Speechify rejected the API key. Check it in Speakr's options.");
  if (status === 402) return new EngineError("quota", "Your Speechify plan is out of characters for this month.");
  if (status === 429) return new EngineError("rate-limit", "Speechify is rate limiting requests. Try again in a moment.");
  if (status >= 500) return new EngineError("playback", `Speechify had a server error ${status}.`, false);
  return new EngineError("playback", `Speechify could not read this text: HTTP ${status}${suffix}`);
}

export function voiceLabel(v: RawVoice): string {
  const name = v.display_name || v.name || v.id || "Voice";
  const details = [v.locale, v.gender].filter(Boolean).join(", ");
  return details ? `${name} (${details})` : name;
}

export function pickDefaultVoice(voices: RawVoice[], lang = "en-US"): string | null {
  const withId = voices.filter((v) => v.id);
  const exact = withId.find((v) => v.locale === lang && v.type !== "personal");
  const sameLanguage = withId.find((v) => v.locale?.split("-")[0] === lang.split("-")[0] && v.type !== "personal");
  return (exact ?? sameLanguage ?? withId[0])?.id ?? null;
}

const CACHE_SIZE = 40;

/** Fetches Speechify audio (with prefetch and a small cache) and plays it offscreen. */
export class SpeechifySpeaker implements SentenceSpeaker {
  private readonly cache = new Map<string, Promise<SpeechifyAudio>>();
  private token = 0;
  private defaultVoice: string | null = null;

  constructor(
    private readonly client: SpeechifyClient,
    private readonly config: SpeechifyConfig,
    private readonly audio: OffscreenAudio,
  ) {}

  private async voiceFor(voiceId: string | null): Promise<string> {
    if (voiceId) return voiceId;
    if (!this.defaultVoice) {
      this.defaultVoice = pickDefaultVoice(await this.client.listVoices());
    }
    if (!this.defaultVoice) throw new EngineError("no-voice", "Speechify returned no voices for this key.");
    return this.defaultVoice;
  }

  private fetchAudio(text: string, voiceId: string): Promise<SpeechifyAudio> {
    const model = this.config.model();
    const key = `${model}|${voiceId}|${text}`;
    let entry = this.cache.get(key);
    if (entry) {
      this.cache.delete(key);
    } else {
      entry = this.client.synthesize(text, voiceId, model);
      entry.catch(() => this.cache.delete(key));
    }
    this.cache.set(key, entry);
    while (this.cache.size > CACHE_SIZE) this.cache.delete(this.cache.keys().next().value!);
    return entry;
  }

  prefetch(texts: string[], options: { voiceId: string | null }): void {
    void this.voiceFor(options.voiceId)
      .then((voice) => texts.forEach((t) => this.fetchAudio(t, voice).catch(() => {})))
      .catch(() => {});
  }

  speak(
    text: string,
    options: { voiceId: string | null; rate: number },
    events: Parameters<SentenceSpeaker["speak"]>[2],
  ): void {
    const token = ++this.token;
    void (async () => {
      try {
        const voice = await this.voiceFor(options.voiceId);
        const audio = await this.fetchAudio(text, voice);
        if (token !== this.token) return;
        let started = false;
        await this.audio.play(audio, text, options.rate, (event) => {
          if (token !== this.token) return;
          if (!started) {
            started = true;
            events.started();
          }
          if (event.type === "audio-word") events.word(event.start, event.end);
          else if (event.type === "audio-ended") events.end();
          else events.error(new EngineError("playback", event.message, false));
        });
        // Audio with no words still needs the sentence marked as started.
        setTimeout(() => {
          if (token === this.token && !started) {
            started = true;
            events.started();
          }
        }, 150);
      } catch (err) {
        if (token !== this.token) return;
        events.error(err instanceof EngineError ? err : new EngineError("playback", String(err)));
      }
    })();
  }

  pause(): void {
    this.audio.pause();
  }

  resume(): void {
    this.audio.resume();
  }

  cancel(): void {
    this.token++;
    this.audio.stop();
  }

  setRate(rate: number): boolean {
    this.audio.setRate(rate);
    return true;
  }
}

export function createSpeechifyEngine(config: SpeechifyConfig, audio: OffscreenAudio): SequentialEngine {
  const client = new SpeechifyClient(config);
  const speaker = new SpeechifySpeaker(client, config, audio);
  const voices = async (): Promise<VoiceOption[]> =>
    (await client.listVoices()).filter((v) => v.id).map((v) => ({ id: v.id!, label: voiceLabel(v), lang: v.locale }));
  return new SequentialEngine("speechify", speaker, voices);
}
