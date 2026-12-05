import type { EngineError, SentenceSpeaker } from "../../src/background/engines/types";

type Events = Parameters<SentenceSpeaker["speak"]>[2];

/** A speaker the test drives by hand: nothing happens until it calls start/word/end/fail. */
export class ManualSpeaker implements SentenceSpeaker {
  spoken: Array<{ text: string; rate: number; voiceId: string | null }> = [];
  calls: string[] = [];
  prefetched: string[][] = [];
  rateInPlace = false;
  private events: Events | null = null;

  speak(text: string, options: { voiceId: string | null; rate: number }, events: Events): void {
    this.spoken.push({ text, ...options });
    this.events = events;
  }
  pause(): void {
    this.calls.push("pause");
  }
  resume(): void {
    this.calls.push("resume");
  }
  cancel(): void {
    this.calls.push("cancel");
  }
  setRate(rate: number): boolean {
    this.calls.push(`rate:${rate}`);
    return this.rateInPlace;
  }
  prefetch(texts: string[]): void {
    this.prefetched.push(texts);
  }

  get current(): Events {
    if (!this.events) throw new Error("nothing is being spoken");
    return this.events;
  }
  start(): void {
    this.current.started();
  }
  word(start: number, end: number): void {
    this.current.word(start, end);
  }
  end(): void {
    this.current.end();
  }
  fail(error: EngineError): void {
    this.current.error(error);
  }
  get lastText(): string | undefined {
    return this.spoken[this.spoken.length - 1]?.text;
  }
}
