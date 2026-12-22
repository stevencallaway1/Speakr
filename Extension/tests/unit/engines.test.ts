import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ChromeTtsSpeaker, listBrowserVoices } from "../../src/background/engines/browser-engine";
import { SpeakrEngine, unavailableMessage } from "../../src/background/engines/speakr-engine";
import {
  SpeechifyClient,
  SpeechifySpeaker,
  pickDefaultVoice,
  speechMarksToWords,
  voiceLabel,
  type SpeechifyConfig,
} from "../../src/background/engines/speechify-engine";
import { EngineError, type EngineCallbacks } from "../../src/background/engines/types";
import { NativeLink, type LinkStatus } from "../../src/background/native-link";
import type { OffscreenAudio } from "../../src/background/offscreen-client";
import type { FromApp, ToApp } from "../../src/shared/bridge";
import type { FromOffscreen } from "../../src/shared/messages";

function recorder() {
  const log: string[] = [];
  const events = {
    started: () => log.push("started"),
    word: (s: number, e: number) => log.push(`word:${s}-${e}`),
    end: () => log.push("end"),
    error: (err: EngineError) => log.push(`error:${err.kind}:${err.fatal}`),
  };
  return { log, events };
}

const flush = async () => {
  for (let i = 0; i < 10; i++) await Promise.resolve();
};

describe("ChromeTtsSpeaker", () => {
  let onEvent: ((e: chrome.tts.TtsEvent) => void) | undefined;
  let speakOptions: chrome.tts.TtsOptions | undefined;
  let lastError: { message: string } | undefined;
  let voices: chrome.tts.TtsVoice[];

  beforeEach(() => {
    onEvent = undefined;
    speakOptions = undefined;
    lastError = undefined;
    voices = [
      { voiceName: "Samantha", lang: "en-US", remote: false },
      { voiceName: "Google UK English Female", lang: "en-GB", remote: true },
      { lang: "xx" },
    ];
    vi.stubGlobal("chrome", {
      runtime: {
        get lastError() {
          return lastError;
        },
      },
      tts: {
        speak: vi.fn((_text: string, options: chrome.tts.TtsOptions, cb?: () => void) => {
          speakOptions = options;
          onEvent = options.onEvent;
          cb?.();
        }),
        stop: vi.fn(),
        pause: vi.fn(),
        resume: vi.fn(),
        getVoices: (cb: (v: chrome.tts.TtsVoice[]) => void) => cb(voices),
      },
    });
  });
  afterEach(() => vi.unstubAllGlobals());

  it("passes voice and rate and relays word boundaries", async () => {
    const { log, events } = recorder();
    const speaker = new ChromeTtsSpeaker();
    speaker.speak("Hello brave world", { voiceId: "Samantha", rate: 1.4 }, events);
    await flush();
    expect(speakOptions).toMatchObject({ voiceName: "Samantha", rate: 1.4, enqueue: false });
    onEvent!({ type: "start", charIndex: 0 });
    onEvent!({ type: "word", charIndex: 6, length: 5 } as chrome.tts.TtsEvent);
    // Without a length, the word is measured from the text.
    onEvent!({ type: "word", charIndex: 12, length: -1 });
    onEvent!({ type: "end", charIndex: 17 });
    expect(log).toEqual(["started", "word:6-11", "word:12-17", "end"]);
  });

  it("ignores events from a cancelled utterance", async () => {
    const { log, events } = recorder();
    const speaker = new ChromeTtsSpeaker();
    speaker.speak("One", { voiceId: null, rate: 1 }, events);
    await flush();
    const stale = onEvent!;
    speaker.cancel();
    stale({ type: "end" });
    expect(log).toEqual([]);
    expect(chrome.tts.stop).toHaveBeenCalled();
  });

  it("an error before any audio is fatal, an error mid-sentence is not", async () => {
    const a = recorder();
    const speaker = new ChromeTtsSpeaker();
    speaker.speak("One", { voiceId: null, rate: 1 }, a.events);
    await flush();
    onEvent!({ type: "error", errorMessage: "no voice" });
    const b = recorder();
    speaker.speak("Two", { voiceId: null, rate: 1 }, b.events);
    await flush();
    onEvent!({ type: "start" });
    onEvent!({ type: "error", errorMessage: "interrupted" });
    expect(a.log).toEqual(["error:playback:true"]);
    expect(b.log).toEqual(["started", "error:playback:false"]);
  });

  it("reports chrome.runtime.lastError from speak as no-voice", async () => {
    lastError = { message: "Voice not found" };
    const { log, events } = recorder();
    new ChromeTtsSpeaker().speak("One", { voiceId: "Gone", rate: 1 }, events);
    await flush();
    expect(log).toEqual(["error:no-voice:true"]);
  });

  it("lists offline voices and picks a local voice when the saved choice is online", async () => {
    expect(await listBrowserVoices()).toEqual([{ id: "Samantha", label: "Samantha (en-US)", lang: "en-US" }]);
    new ChromeTtsSpeaker().speak("One", { voiceId: "Google UK English Female", rate: 1 }, recorder().events);
    await flush();
    expect(speakOptions?.voiceName).toBe("Samantha");
  });

  it("never sends text to Chrome if there is no unambiguous offline voice", async () => {
    voices.push({ voiceName: "Samantha", remote: true, extensionId: "remote-engine" });
    const { log, events } = recorder();
    const speaker = new ChromeTtsSpeaker();
    speaker.speak("Work text", { voiceId: null, rate: 1 }, events);
    await flush();
    expect(chrome.tts.speak).not.toHaveBeenCalled();
    expect(log).toEqual(["error:no-voice:true"]);
  });

  it("drops an utterance cancelled before the voice lookup comes back", async () => {
    const speaker = new ChromeTtsSpeaker();
    speaker.speak("Cancelled", { voiceId: null, rate: 1 }, recorder().events);
    speaker.cancel();
    await flush();
    expect(chrome.tts.speak).not.toHaveBeenCalled();
  });
});

describe("speechMarksToWords", () => {
  it("reads Speechify's nested speech marks", () => {
    const text = "Hello brave world.";
    const marks = {
      type: "sentence", start: 0, end: 18, start_time: 0, end_time: 1200, value: text,
      chunks: [
        { type: "word", start: 0, end: 5, start_time: 0, end_time: 400, value: "Hello" },
        { type: "word", start: 6, end: 11, start_time: 400, end_time: 800, value: "brave" },
        { type: "word", start: 12, end: 17, start_time: 800, end_time: 1200, value: "world" },
      ],
    };
    expect(speechMarksToWords(marks, text)).toEqual([
      { start: 0, end: 5, startMs: 0, endMs: 400 },
      { start: 6, end: 11, startMs: 400, endMs: 800 },
      { start: 12, end: 17, startMs: 800, endMs: 1200 },
    ]);
  });

  it("re-anchors offsets that drifted (for example after the API normalised whitespace)", () => {
    const text = "Wait \u2014 what?";
    const marks = { chunks: [
      { start: 0, end: 4, start_time: 0, end_time: 300, value: "Wait" },
      { start: 6, end: 10, start_time: 400, end_time: 700, value: "what" },
    ] };
    expect(speechMarksToWords(marks, text).map((w) => text.slice(w.start, w.end))).toEqual(["Wait", "what"]);
  });

  it("tolerates missing or malformed marks", () => {
    expect(speechMarksToWords(undefined, "x")).toEqual([]);
    expect(speechMarksToWords({ chunks: [{ start: 0, end: 99, start_time: 0 }] }, "short")).toEqual([]);
  });
});

describe("voices", () => {
  const voices = [
    { id: "mine", display_name: "My clone", locale: "en-US", type: "personal" },
    { id: "henri", display_name: "Henri", locale: "fr-FR" },
    { id: "lisa", display_name: "Lisa", locale: "en-GB", gender: "female" },
    { id: "george", display_name: "George", locale: "en-US", gender: "male" },
  ];
  it("prefers a shared voice in the exact locale, then the language", () => {
    expect(pickDefaultVoice(voices, "en-US")).toBe("george");
    expect(pickDefaultVoice(voices, "en-AU")).toBe("lisa");
    expect(pickDefaultVoice([], "en-US")).toBeNull();
  });
  it("labels voices", () => {
    expect(voiceLabel(voices[2]!)).toBe("Lisa (en-GB, female)");
    expect(voiceLabel({ id: "x" })).toBe("x");
  });
});

describe("SpeechifyClient", () => {
  let key: string | null;
  const config: SpeechifyConfig = {
    key: () => Promise.resolve(key),
    baseUrl: () => Promise.resolve("https://mock.example/"),
    model: () => "simba-3.5",
  };
  beforeEach(() => {
    key = "sk-test";
    vi.useFakeTimers();
  });
  afterEach(() => {
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });

  it("posts the documented request and decodes the response", async () => {
    const fetchMock = vi.fn().mockResolvedValue(json({ audio_data: "QUJD", audio_format: "mp3", speech_marks: { chunks: [] } }));
    vi.stubGlobal("fetch", fetchMock);
    const audio = await new SpeechifyClient(config).synthesize("Hi there.", "george", "simba-3.5");
    expect(audio).toEqual({ audioBase64: "QUJD", mime: "audio/mpeg", words: [] });
    const [url, init] = fetchMock.mock.calls[0]!;
    expect(url).toBe("https://mock.example/v1/audio/speech");
    expect(init.headers.Authorization).toBe("Bearer sk-test");
    expect(JSON.parse(init.body)).toEqual({ input: "Hi there.", voice_id: "george", model: "simba-3.5", audio_format: "mp3" });
  });

  it("caps input at 2000 characters", async () => {
    const fetchMock = vi.fn().mockResolvedValue(json({ audio_data: "QQ==" }));
    vi.stubGlobal("fetch", fetchMock);
    await new SpeechifyClient(config).synthesize("a".repeat(2500), "v", "simba-3.5");
    expect(JSON.parse(fetchMock.mock.calls[0]![1].body).input).toHaveLength(2000);
  });

  it("maps HTTP errors to clear messages", async () => {
    const client = new SpeechifyClient(config);
    for (const [status, kind] of [[401, "auth"], [403, "auth"], [402, "quota"], [400, "playback"]] as const) {
      vi.stubGlobal("fetch", vi.fn().mockResolvedValue(new Response("nope", { status })));
      await expect(client.synthesize("x", "v", "simba-3.5")).rejects.toMatchObject({ kind });
    }
  });

  it("retries once on 429 and 5xx", async () => {
    const fetchMock = vi.fn()
      .mockResolvedValueOnce(new Response("busy", { status: 503 }))
      .mockResolvedValueOnce(json({ audio_data: "QQ==" }));
    vi.stubGlobal("fetch", fetchMock);
    const pending = new SpeechifyClient(config).synthesize("x", "v", "simba-3.5");
    await vi.advanceTimersByTimeAsync(1500);
    await expect(pending).resolves.toMatchObject({ audioBase64: "QQ==" });
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("asks for a key before making any request", async () => {
    key = null;
    const fetchMock = vi.fn();
    vi.stubGlobal("fetch", fetchMock);
    await expect(new SpeechifyClient(config).listVoices()).rejects.toMatchObject({ kind: "auth" });
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("reports network failures", async () => {
    vi.stubGlobal("fetch", vi.fn().mockRejectedValue(new TypeError("Failed to fetch")));
    await expect(new SpeechifyClient(config).listVoices()).rejects.toMatchObject({ kind: "network" });
  });

  it("accepts both voice list shapes", async () => {
    vi.stubGlobal("fetch", vi.fn().mockResolvedValueOnce(json([{ id: "a" }])).mockResolvedValueOnce(json({ voices: [{ id: "b" }] })));
    const client = new SpeechifyClient(config);
    expect(await client.listVoices()).toEqual([{ id: "a" }]);
    expect(await client.listVoices()).toEqual([{ id: "b" }]);
  });
});

describe("SpeechifySpeaker", () => {
  class FakeAudio {
    played: Array<{ text: string; rate: number }> = [];
    emit: ((e: FromOffscreen) => void) | null = null;
    calls: string[] = [];
    play(_audio: unknown, text: string, rate: number, onEvent: (e: FromOffscreen) => void) {
      this.played.push({ text, rate });
      this.emit = onEvent;
      return Promise.resolve(1);
    }
    pause() { this.calls.push("pause"); }
    resume() { this.calls.push("resume"); }
    stop() { this.calls.push("stop"); }
    setRate(rate: number) { this.calls.push(`rate:${rate}`); }
  }
  const config: SpeechifyConfig = {
    key: () => Promise.resolve("k"),
    baseUrl: () => Promise.resolve("https://mock.example"),
    model: () => "simba-3.5",
  };

  function setup() {
    const synth = vi.fn((text: string) =>
      Promise.resolve({ audioBase64: "QQ==", mime: "audio/mpeg", words: [{ start: 0, end: text.length, startMs: 0, endMs: 100 }] }));
    const client = { synthesize: synth, listVoices: vi.fn().mockResolvedValue([{ id: "george", locale: "en-US" }]) } as unknown as SpeechifyClient;
    const audio = new FakeAudio();
    const speaker = new SpeechifySpeaker(client, config, audio as unknown as OffscreenAudio);
    return { synth, client, audio, speaker };
  }

  it("plays fetched audio and relays offscreen events, using the default voice when none is set", async () => {
    const { synth, audio, speaker } = setup();
    const { log, events } = recorder();
    speaker.speak("Hello.", { voiceId: null, rate: 1.2 }, events);
    await flush();
    expect(synth).toHaveBeenCalledWith("Hello.", "george", "simba-3.5");
    expect(audio.played).toEqual([{ text: "Hello.", rate: 1.2 }]);
    audio.emit!({ target: "worker", type: "audio-word", id: 1, start: 0, end: 5 });
    audio.emit!({ target: "worker", type: "audio-ended", id: 1 });
    expect(log).toEqual(["started", "word:0-5", "end"]);
  });

  it("prefetches upcoming sentences once and serves them from the cache", async () => {
    const { synth, speaker } = setup();
    speaker.prefetch(["Next one.", "And another."], { voiceId: "george" });
    await flush();
    expect(synth).toHaveBeenCalledTimes(2);
    speaker.speak("Next one.", { voiceId: "george", rate: 1 }, recorder().events);
    await flush();
    expect(synth).toHaveBeenCalledTimes(2);
  });

  it("changes speed in place", () => {
    const { audio, speaker } = setup();
    expect(speaker.setRate(2)).toBe(true);
    expect(audio.calls).toContain("rate:2");
  });

  it("surfaces API errors with their kind", async () => {
    const { synth, speaker } = setup();
    synth.mockRejectedValueOnce(new EngineError("quota", "out"));
    const { log, events } = recorder();
    speaker.speak("x", { voiceId: "george", rate: 1 }, events);
    await flush();
    expect(log).toEqual(["error:quota:true"]);
  });

  it("drops results for a cancelled sentence", async () => {
    const { audio, speaker } = setup();
    const { log, events } = recorder();
    speaker.speak("x", { voiceId: "george", rate: 1 }, events);
    speaker.cancel();
    await flush();
    expect(audio.played).toEqual([]);
    expect(log).toEqual([]);
  });
});

class FakeLink {
  status: LinkStatus = "connected";
  get hello() { return this.status === "connected" ? { type: "hello" } : null; }
  sent: ToApp[] = [];
  accept = true;
  private listeners = new Set<(m: FromApp) => void>();
  private statusListeners = new Set<(s: LinkStatus) => void>();
  connect = vi.fn();
  send(m: ToApp): boolean {
    if (!this.accept) return false;
    this.sent.push(m);
    return true;
  }
  onMessage(l: (m: FromApp) => void) {
    this.listeners.add(l);
    return () => this.listeners.delete(l);
  }
  onStatus(l: (s: LinkStatus) => void) {
    this.statusListeners.add(l);
    return () => this.statusListeners.delete(l);
  }
  ready() {
    return Promise.resolve({ type: "hello", protocol: 1, app: "Speakr", version: "1.3.0", voices: [{ id: 3, name: "Heart" }], defaultVoiceId: 3, speed: 1 } as const);
  }
  emit(m: FromApp) {
    for (const l of [...this.listeners]) l(m);
  }
  setStatus(s: LinkStatus) {
    this.status = s;
    for (const l of [...this.statusListeners]) l(s);
  }
}

describe("SpeakrEngine", () => {
  let link: FakeLink;
  let engine: SpeakrEngine;
  let log: string[];
  let callbacks: EngineCallbacks;

  beforeEach(() => {
    vi.useFakeTimers();
    link = new FakeLink();
    engine = new SpeakrEngine(link as unknown as NativeLink);
    log = [];
    callbacks = {
      sentence: (i) => log.push(`sentence:${i}`),
      word: (i, s, e) => log.push(`word:${i}:${s}-${e}`),
      state: (s) => log.push(`state:${s}`),
      finished: () => log.push("finished"),
      stoppedExternally: () => log.push("external"),
      error: (e) => log.push(`error:${e.message}`),
    };
  });
  afterEach(() => vi.useRealTimers());

  const session = () => (link.sent[0] as Extract<ToApp, { type: "play" }>).session;

  it("sends the page's sentences to the app, launching it if needed", () => {
    engine.start(["One two.", "Three."], 1, { voiceId: "3", rate: 1.5, title: "Doc" }, callbacks);
    expect(link.connect).toHaveBeenCalledWith(true);
    expect(link.sent[0]).toMatchObject({ type: "play", sentences: ["One two.", "Three."], startIndex: 1, voiceId: 3, rate: 1.5, title: "Doc", launch: true });
    expect(log).toEqual(["state:loading"]);
  });

  it("maps app events and estimates word highlights from the sentence duration", () => {
    engine.start(["One two.", "Three."], 0, { voiceId: null, rate: 1, title: "" }, callbacks);
    expect(link.sent[0]).toMatchObject({ voiceId: undefined });
    const id = session();
    link.emit({ type: "state", session: id, state: "preparing" });
    link.emit({ type: "state", session: id, state: "playing" });
    link.emit({ type: "sentence", session: id, index: 0, durationMs: 1000 });
    vi.advanceTimersByTime(1000);
    link.emit({ type: "sentence", session: id, index: 1 });
    link.emit({ type: "sentence", session: "someone-else", index: 0 });
    link.emit({ type: "finished", session: id });
    expect(log).toEqual([
      "state:loading", "state:loading", "state:playing",
      "sentence:0", "word:0:0-3", "word:0:4-7",
      "sentence:1", "word:1:0-5",
      "finished",
    ]);
  });

  it("forwards controls with the session id", () => {
    engine.start(["A.", "B."], 0, { voiceId: null, rate: 1, title: "" }, callbacks);
    engine.pause();
    engine.resume();
    engine.seek(1);
    engine.seek(5);
    engine.setRate(2);
    engine.stop();
    const id = session();
    expect(link.sent.slice(1)).toEqual([
      { type: "pause", session: id },
      { type: "resume", session: id },
      { type: "seek", session: id, index: 1 },
      { type: "rate", session: id, rate: 2 },
      { type: "stop", session: id },
    ]);
  });

  it("reports playback stopped or replaced in the app", () => {
    engine.start(["A."], 0, { voiceId: null, rate: 1, title: "" }, callbacks);
    link.emit({ type: "ended", session: session(), reason: "replaced" });
    expect(log.at(-1)).toBe("external");
  });

  it("fails clearly when the host is missing, the app never answers, or the link drops", () => {
    link.accept = false;
    link.status = "not-installed";
    engine.start(["A."], 0, { voiceId: null, rate: 1, title: "" }, callbacks);
    expect(log.at(-1)).toBe(`error:${unavailableMessage("not-installed")}`);

    link.accept = true;
    engine.start(["A."], 0, { voiceId: null, rate: 1, title: "" }, callbacks);
    link.emit({ type: "state", session: (link.sent.at(-1) as Extract<ToApp, { type: "play" }>).session, state: "preparing" });
    vi.advanceTimersByTime(45_000);
    expect(log.at(-1)).toBe("error:The Speakr app didn't start playback.");

    engine.start(["A."], 0, { voiceId: null, rate: 1, title: "" }, callbacks);
    link.setStatus("error");
    expect(log.at(-1)).toBe("error:Lost the connection to the Speakr app.");

    engine.start(["A."], 0, { voiceId: null, rate: 1, title: "" }, callbacks);
    link.emit({ type: "error", code: "app-unavailable", message: "Speakr didn't start." });
    expect(log.at(-1)).toBe("error:Speakr didn't start.");
  });

  it("lists the app's voices", async () => {
    vi.useRealTimers();
    expect(await engine.listVoices()).toEqual([{ id: "3", label: "Heart" }]);
  });
});

describe("NativeLink", () => {
  let port: {
    postMessage: ReturnType<typeof vi.fn>;
    disconnect: ReturnType<typeof vi.fn>;
    message?: (m: FromApp) => void;
    disconnected?: () => void;
  };
  let lastError: { message: string } | undefined;

  beforeEach(() => {
    vi.useFakeTimers();
    lastError = undefined;
    vi.stubGlobal("chrome", {
      runtime: {
        get lastError() {
          return lastError;
        },
        connectNative: vi.fn(() => {
          port = { postMessage: vi.fn(), disconnect: vi.fn() };
          return {
            postMessage: port.postMessage,
            disconnect: port.disconnect,
            onMessage: { addListener: (l: (m: FromApp) => void) => (port.message = l) },
            onDisconnect: { addListener: (l: () => void) => (port.disconnected = l) },
          };
        }),
      },
    });
  });
  afterEach(() => {
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  it("says hello on connect and becomes connected when the app answers", () => {
    const link = new NativeLink("1.3.0");
    const seen: LinkStatus[] = [];
    link.onStatus((s) => seen.push(s));
    link.setEnabled(true);
    expect(chrome.runtime.connectNative).toHaveBeenCalledWith("com.speakr.bridge");
    expect(port.postMessage).toHaveBeenCalledWith({ type: "hello", protocol: 1, client: "speakr-extension", version: "1.3.0" });
    port.message!({ type: "link", app: "connected" });
    port.message!({ type: "hello", protocol: 1, app: "Speakr", version: "1.3.0", voices: [], defaultVoiceId: 3, speed: 1 });
    expect(link.status).toBe("connected");
    port.message!({ type: "link", app: "unavailable" });
    expect(link.hello).toBeNull();
    expect(seen).toEqual(["connecting", "connected", "app-unavailable"]);
  });

  it("recognises a missing host", () => {
    const link = new NativeLink("1.3.0");
    link.setEnabled(true);
    lastError = { message: "Specified native messaging host not found." };
    port.disconnected!();
    expect(link.status).toBe("not-installed");
    expect(link.send({ type: "stop", session: "s" })).toBe(false);
  });

  it("ready() resolves with the hello, or null when the link fails", async () => {
    const link = new NativeLink("1.3.0");
    link.setEnabled(true);
    const pending = link.ready(1000);
    port.message!({ type: "hello", protocol: 1, app: "Speakr", version: "1.3.0", voices: [], defaultVoiceId: 3, speed: 1 });
    await expect(pending).resolves.toMatchObject({ app: "Speakr" });
    link.setEnabled(false);
    await expect(link.ready(1000)).resolves.toBeNull();
    link.setEnabled(true);
    const failing = link.ready(1000);
    lastError = { message: "Access to the specified native messaging host is forbidden." };
    port.disconnected!();
    await expect(failing).resolves.toBeNull();
  });

  it("reopens a failed native port and cancels retries when disabled", () => {
    const link = new NativeLink("1.3.0");
    link.setEnabled(true);
    const dead = port;
    dead.disconnected!();
    vi.advanceTimersByTime(500);
    expect(chrome.runtime.connectNative).toHaveBeenCalledTimes(2);
    expect(port).not.toBe(dead);
    expect(port.postMessage).toHaveBeenCalledWith(expect.objectContaining({ type: "hello" }));
    port.disconnected!();
    link.setEnabled(false);
    vi.advanceTimersByTime(30_000);
    expect(chrome.runtime.connectNative).toHaveBeenCalledTimes(2);
  });

  it("replaces a stuck host and ignores messages from its old port", () => {
    const link = new NativeLink("1.3.0");
    link.setEnabled(true);
    const stale = port;
    vi.advanceTimersByTime(5_500);
    expect(stale.disconnect).toHaveBeenCalledOnce();
    expect(port).not.toBe(stale);
    stale.message!({ type: "hello", protocol: 1, app: "Speakr", version: "old", voices: [], defaultVoiceId: 3, speed: 1 });
    expect(link.hello).toBeNull();
    expect(link.status).toBe("connecting");
  });

  it("allows an on-demand read without retrying while automatic connection is off", () => {
    const link = new NativeLink("1.3.0");
    link.connect(true);
    expect(chrome.runtime.connectNative).toHaveBeenCalledOnce();
    port.disconnected!();
    vi.advanceTimersByTime(10_000);
    expect(chrome.runtime.connectNative).toHaveBeenCalledOnce();
  });

  it("does not connect while turned off", () => {
    const link = new NativeLink("1.3.0");
    link.connect();
    expect(chrome.runtime.connectNative).not.toHaveBeenCalled();
    expect(link.status).toBe("off");
  });
});
