import { afterEach, describe, expect, it, vi } from "vitest";
import { WordClock } from "../../src/background/word-clock";
import { estimateDurationMs, estimateWordTimings, wordIndexAt, wordSpans } from "../../src/shared/timing";

describe("wordSpans", () => {
  it("finds words without surrounding punctuation", () => {
    const text = "\u201cDon't stop,\u201d she said \u2014 e.g. 3.5 times.";
    expect(wordSpans(text).map((w) => text.slice(w.start, w.end))).toEqual([
      "Don't", "stop", "she", "said", "e.g", "3.5", "times",
    ]);
  });
});

describe("estimateWordTimings", () => {
  it("covers the whole duration in order, longer words taking longer", () => {
    const text = "I understand everything, mostly.";
    const timings = estimateWordTimings(text, 2000);
    expect(timings).toHaveLength(4);
    expect(timings[0]!.startMs).toBe(0);
    expect(timings[timings.length - 1]!.endMs).toBeCloseTo(2000);
    for (let i = 1; i < timings.length; i++) expect(timings[i]!.startMs).toBeCloseTo(timings[i - 1]!.endMs);
    const dur = (i: number) => timings[i]!.endMs - timings[i]!.startMs;
    expect(dur(1)).toBeGreaterThan(dur(0));
    // "everything," carries a comma pause, so it outlasts "understand".
    expect(dur(2)).toBeGreaterThan(dur(1));
  });

  it("returns nothing for empty text or zero duration", () => {
    expect(estimateWordTimings("...", 1000)).toEqual([]);
    expect(estimateWordTimings("word", 0)).toEqual([]);
  });
});

describe("wordIndexAt", () => {
  const timings = estimateWordTimings("one two three", 900);
  it("finds the word at a time", () => {
    expect(wordIndexAt(timings, -1)).toBe(-1);
    expect(wordIndexAt(timings, 0)).toBe(0);
    expect(wordIndexAt(timings, timings[1]!.startMs + 1)).toBe(1);
    expect(wordIndexAt(timings, 10_000)).toBe(2);
  });
});

describe("estimateDurationMs", () => {
  it("scales with rate and has a floor", () => {
    const text = "A sentence of moderate length for the estimator.";
    expect(estimateDurationMs(text, 2)).toBeLessThan(estimateDurationMs(text, 1));
    expect(estimateDurationMs("Hi.", 1)).toBe(600);
  });
});

describe("WordClock", () => {
  afterEach(() => vi.useRealTimers());

  it("emits each word once, pauses and resumes", () => {
    vi.useFakeTimers();
    const timings = estimateWordTimings("alpha beta gamma delta", 1000);
    const seen: number[] = [];
    const clock = new WordClock(timings, (w) => seen.push(w.start));
    clock.start();
    expect(seen).toEqual([0]);
    vi.advanceTimersByTime(timings[1]!.startMs + 45);
    expect(seen).toEqual([0, 6]);
    clock.pause();
    vi.advanceTimersByTime(5000);
    expect(seen).toEqual([0, 6]);
    clock.resume();
    vi.advanceTimersByTime(2000);
    expect(seen).toEqual([0, 6, 11, 17]);
    expect(vi.getTimerCount()).toBe(0);
  });
});
