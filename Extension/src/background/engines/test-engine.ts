import { estimateDurationMs, estimateWordTimings } from "../../shared/timing";
import { WordClock } from "../word-clock";
import { SequentialEngine, type SentenceSpeaker } from "./types";

/** Records what the test engine was asked to speak, for Playwright. */
export const testLog: Array<{ event: string; text?: string; rate?: number }> = [];

/**
 * Test build only: "speaks" silently in real time with estimated word
 * timings, standing in for chrome.tts, which has no voices on headless Linux.
 */
class SilentSpeaker implements SentenceSpeaker {
  private clock: WordClock | null = null;
  private endTimer: ReturnType<typeof setTimeout> | undefined;
  private remainingMs = 0;
  private resumedAt = 0;
  private onEnd: (() => void) | null = null;

  speak(text: string, options: { rate: number }, events: Parameters<SentenceSpeaker["speak"]>[2]): void {
    this.cancel();
    testLog.push({ event: "speak", text, rate: options.rate });
    const duration = estimateDurationMs(text, options.rate);
    this.clock = new WordClock(estimateWordTimings(text, duration), (w) => events.word(w.start, w.end));
    this.onEnd = () => {
      this.clock?.stop();
      events.end();
    };
    events.started();
    this.clock.start();
    this.remainingMs = duration;
    this.resumedAt = Date.now();
    this.endTimer = setTimeout(() => this.onEnd?.(), duration);
  }

  pause(): void {
    testLog.push({ event: "pause" });
    clearTimeout(this.endTimer);
    this.remainingMs -= Date.now() - this.resumedAt;
    this.clock?.pause();
  }

  resume(): void {
    testLog.push({ event: "resume" });
    this.resumedAt = Date.now();
    this.clock?.resume();
    this.endTimer = setTimeout(() => this.onEnd?.(), Math.max(0, this.remainingMs));
  }

  cancel(): void {
    clearTimeout(this.endTimer);
    this.clock?.stop();
    this.clock = null;
    this.onEnd = null;
  }
}

export function createTestEngine(): SequentialEngine {
  return new SequentialEngine("browser", new SilentSpeaker(), async () => [{ id: "silent", label: "Silent test voice" }]);
}
