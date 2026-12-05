import { describe, expect, it } from "vitest";
import { MAX_SENTENCE_LENGTH, splitSentences } from "../../src/shared/segment";

describe("splitSentences", () => {
  it("splits sentences and keeps offsets into the source text", () => {
    const text = "Hello there. How are you today? I am fine!";
    const spans = splitSentences(text, "en");
    expect(spans.map((s) => s.text)).toEqual(["Hello there.", "How are you today?", "I am fine!"]);
    for (const s of spans) expect(text.slice(s.start, s.end)).toBe(s.text);
  });

  it("always breaks at newlines (block boundaries)", () => {
    const text = "A heading\nThe first paragraph has no full stop\nSecond one.";
    expect(splitSentences(text, "en").map((s) => s.text)).toEqual([
      "A heading",
      "The first paragraph has no full stop",
      "Second one.",
    ]);
  });

  it("drops pieces with nothing speakable", () => {
    const text = "Item one.\n\u2022\n|\nItem two.";
    expect(splitSentences(text, "en").map((s) => s.text)).toEqual(["Item one.", "Item two."]);
  });

  it("chunks very long sentences under the limit, preferring commas", () => {
    const clause = "this clause keeps going with more and more words to read aloud";
    const text = Array.from({ length: 14 }, () => clause).join(", ") + ".";
    const spans = splitSentences(text, "en");
    expect(spans.length).toBeGreaterThan(1);
    for (const s of spans) {
      expect(s.text.length).toBeLessThanOrEqual(MAX_SENTENCE_LENGTH);
      expect(text.slice(s.start, s.end)).toBe(s.text);
    }
    expect(spans[0]!.text.endsWith(",")).toBe(true);
    expect(spans.map((s) => s.text).join(" ")).toBe(text);
  });

  it("handles text without spaces by hard-cutting", () => {
    const text = "x".repeat(1000);
    const spans = splitSentences(text, "en");
    expect(spans.map((s) => s.text).join("")).toBe(text);
    for (const s of spans) expect(s.text.length).toBeLessThanOrEqual(MAX_SENTENCE_LENGTH);
  });
});
