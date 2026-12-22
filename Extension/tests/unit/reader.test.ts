import { beforeEach, describe, expect, it } from "vitest";
import { Reader, type PageLink } from "../../src/background/reader";
import { EngineError, SequentialEngine, type VoiceEngine } from "../../src/background/engines/types";
import type { WorkerToPage } from "../../src/shared/messages";
import { DEFAULT_SETTINGS, type EngineId, type Settings } from "../../src/shared/settings";
import { ManualSpeaker } from "./fakes";

class FakePage implements PageLink {
  messages: WorkerToPage[] = [];
  post(message: WorkerToPage): void {
    this.messages.push(message);
  }
  of<T extends WorkerToPage["type"]>(type: T): Array<Extract<WorkerToPage, { type: T }>> {
    return this.messages.filter((m): m is Extract<WorkerToPage, { type: T }> => m.type === type);
  }
  get lastStatus() {
    return this.of("status").at(-1);
  }
}

const SENTENCES = ["First sentence.", "Second one.", "Third and last."];
const flush = () => new Promise((r) => setTimeout(r, 0));

describe("Reader with SequentialEngine", () => {
  let speakers: Record<EngineId, ManualSpeaker>;
  let engines: Record<EngineId, VoiceEngine>;
  let settings: Settings;
  let unavailable: Partial<Record<EngineId, string>>;
  let reader: Reader;
  let page: FakePage;

  beforeEach(() => {
    speakers = { browser: new ManualSpeaker(), speechify: new ManualSpeaker(), speakr: new ManualSpeaker() };
    const voices = () => Promise.resolve([]);
    engines = {
      browser: new SequentialEngine("browser", speakers.browser, voices),
      speechify: new SequentialEngine("speechify", speakers.speechify, voices),
      speakr: new SequentialEngine("speakr", speakers.speakr, voices),
    };
    settings = { ...DEFAULT_SETTINGS, browserVoice: "Samantha", speechifyVoice: "george" };
    unavailable = {};
    reader = new Reader({
      engines,
      settings: () => settings,
      saveSettings: (patch) => {
        settings = { ...settings, ...patch };
      },
      unavailableReason: (id) => Promise.resolve(unavailable[id] ?? null),
    });
    page = new FakePage();
  });

  it("reads every sentence in order and reports progress", async () => {
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    const sp = speakers.browser;
    expect(sp.spoken[0]).toEqual({ text: "First sentence.", rate: 1, voiceId: "Samantha" });
    expect(sp.prefetched[0]).toEqual(["Second one.", "Third and last."]);
    expect(page.lastStatus?.state).toBe("loading");
    sp.start();
    sp.word(0, 5);
    expect(page.lastStatus?.state).toBe("playing");
    expect(page.of("sentence")).toEqual([{ type: "sentence", index: 0 }]);
    expect(page.of("word")).toEqual([{ type: "word", index: 0, start: 0, end: 5 }]);
    sp.end();
    expect(sp.lastText).toBe("Second one.");
    sp.start();
    sp.end();
    sp.start();
    sp.end();
    expect(page.of("finished")).toHaveLength(1);
    expect(page.lastStatus?.state).toBe("idle");
    expect(reader.active).toBeNull();
  });

  it("starts from the requested sentence and seeks", async () => {
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 1, title: "T" });
    expect(speakers.browser.lastText).toBe("Second one.");
    await reader.handle(page, { type: "seek", index: 0 });
    expect(speakers.browser.lastText).toBe("First sentence.");
    // Events from the sentence that was seeked away from are dropped.
    speakers.browser.start();
    expect(page.of("sentence").at(-1)).toEqual({ type: "sentence", index: 0 });
  });

  it("pauses and resumes", async () => {
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    speakers.browser.start();
    await reader.handle(page, { type: "pause" });
    expect(page.lastStatus?.state).toBe("paused");
    expect(reader.togglePause()).toBe(true);
    expect(page.lastStatus?.state).toBe("playing");
    expect(speakers.browser.calls).toContain("pause");
    expect(speakers.browser.calls).toContain("resume");
  });

  it("saves rate changes and restarts the sentence when the speaker cannot change speed in place", async () => {
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    speakers.browser.start();
    await reader.handle(page, { type: "rate", rate: 1.5 });
    expect(settings.rate).toBe(1.5);
    expect(speakers.browser.spoken.at(-1)).toMatchObject({ text: "First sentence.", rate: 1.5 });
    expect(page.lastStatus?.rate).toBe(1.5);
    await reader.handle(page, { type: "rate", rate: 99 });
    expect(settings.rate).toBe(4.5);
  });

  it("keeps the sentence going when the speaker changes speed in place", async () => {
    speakers.browser.rateInPlace = true;
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    await reader.handle(page, { type: "rate", rate: 2 });
    expect(speakers.browser.spoken).toHaveLength(1);
    expect(speakers.browser.calls).toContain("rate:2");
  });

  it("uses the chosen engine and its voice", async () => {
    settings.engine = "speechify";
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    expect(speakers.speechify.spoken[0]).toMatchObject({ voiceId: "george" });
    expect(speakers.browser.spoken).toHaveLength(0);
    expect(page.lastStatus).toMatchObject({ engine: "speechify", engineLabel: "Speechify" });
  });

  it("falls back to Chrome voices up front when the engine is unavailable", async () => {
    settings.engine = "speakr";
    unavailable.speakr = "The Speakr app is not running.";
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    expect(page.of("notice")[0]).toMatchObject({ level: "warning", message: expect.stringContaining("Using Chrome voices") });
    expect(speakers.browser.spoken).toHaveLength(1);
    expect(speakers.speakr.spoken).toHaveLength(0);
  });

  it("switches to Chrome voices mid-session on a fatal error and resumes at the same sentence", async () => {
    settings.engine = "speechify";
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    speakers.speechify.start();
    speakers.speechify.end();
    speakers.speechify.fail(new EngineError("quota", "Your Speechify quota is used up."));
    expect(page.of("notice").at(-1)?.message).toBe("Your Speechify quota is used up. Switching to Chrome voices.");
    expect(speakers.browser.lastText).toBe("Second one.");
    expect(page.lastStatus?.engine).toBe("browser");
  });

  it("waits for resume before falling back from a paused read", async () => {
    settings.engine = "speakr";
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 1, title: "T" });
    speakers.speakr.start();
    await reader.handle(page, { type: "pause" });
    speakers.speakr.fail(new EngineError("unavailable", "Speakr was replaced."));
    expect(page.lastStatus).toMatchObject({ engine: "browser", state: "paused" });
    expect(speakers.browser.spoken).toHaveLength(0);
    await reader.handle(page, { type: "resume" });
    expect(speakers.browser.lastText).toBe("Second one.");
  });

  it("does not start a read if its tab closes during engine setup", async () => {
    const starting = reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    reader.pageGone(page);
    await starting;
    expect(speakers.browser.spoken).toHaveLength(0);
    expect(reader.active).toBeNull();
  });

  it("skips a sentence on a non-fatal error", async () => {
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    speakers.browser.fail(new EngineError("playback", "glitch", false));
    expect(speakers.browser.lastText).toBe("Second one.");
  });

  it("treats repeated skippable errors as a broken engine and falls back", async () => {
    settings.engine = "speechify";
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    speakers.speechify.fail(new EngineError("playback", "bad audio", false));
    expect(speakers.speechify.lastText).toBe("Second one.");
    speakers.speechify.fail(new EngineError("playback", "bad audio", false));
    expect(page.of("notice").at(-1)?.message).toBe("bad audio Switching to Chrome voices.");
    expect(speakers.browser.lastText).toBe("Second one.");
  });

  it("ends with an error when Chrome voices themselves fail", async () => {
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    speakers.browser.fail(new EngineError("no-voice", "No Chrome voices are installed."));
    expect(page.lastStatus?.state).toBe("error");
    expect(page.of("notice").at(-1)).toMatchObject({ level: "error" });
    expect(reader.active).toBeNull();
  });

  it("restarts at the current sentence when the engine is changed", async () => {
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    speakers.browser.start();
    speakers.browser.end();
    speakers.browser.start();
    await reader.handle(page, { type: "engine", engine: "speechify" });
    expect(settings.engine).toBe("speechify");
    expect(speakers.speechify.lastText).toBe("Second one.");
    // The old engine's late events are ignored.
    speakers.browser.end();
    expect(page.of("sentence").at(-1)).toEqual({ type: "sentence", index: 1 });
  });

  it("close stops the engine and tells the page to close its player", async () => {
    expect(reader.close()).toBe(false);
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    speakers.browser.start();
    expect(reader.close()).toBe(true);
    expect(page.messages.at(-1)).toEqual({ type: "close" });
    expect(reader.active).toBeNull();
    expect(speakers.browser.calls).toContain("cancel");
  });

  it("one session at a time: a second tab takes over and the first goes idle", async () => {
    await reader.handle(page, { type: "start", sentences: SENTENCES, startIndex: 0, title: "T" });
    const other = new FakePage();
    await reader.handle(other, { type: "start", sentences: ["Other tab."], startIndex: 0, title: "O" });
    expect(page.lastStatus?.state).toBe("idle");
    expect(speakers.browser.lastText).toBe("Other tab.");
    // Commands from the old page no longer reach the session.
    await reader.handle(page, { type: "seek", index: 2 });
    expect(speakers.browser.lastText).toBe("Other tab.");
    reader.pageGone(other);
    expect(reader.active).toBeNull();
    await flush();
  });
});
