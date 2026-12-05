import type { WordTiming } from "../shared/messages";
import { wordIndexAt } from "../shared/timing";

/** Steps through word timings in real time, with pause and resume. */
export class WordClock {
  private timer: ReturnType<typeof setInterval> | undefined;
  private startedAt = 0;
  private elapsedBeforePause = 0;
  private running = false;
  private last = -1;

  constructor(
    private readonly timings: WordTiming[],
    private readonly onWord: (timing: WordTiming) => void,
    private readonly now: () => number = () => Date.now(),
  ) {}

  start(): void {
    this.elapsedBeforePause = 0;
    this.last = -1;
    this.resume();
  }

  pause(): void {
    if (!this.running) return;
    this.elapsedBeforePause = this.elapsed();
    this.running = false;
    clearInterval(this.timer);
  }

  resume(): void {
    if (this.running) return;
    this.running = true;
    this.startedAt = this.now();
    this.tick();
    if (this.running) this.timer = setInterval(() => this.tick(), 40);
  }

  stop(): void {
    this.running = false;
    clearInterval(this.timer);
  }

  private elapsed(): number {
    return this.elapsedBeforePause + (this.running ? this.now() - this.startedAt : 0);
  }

  private tick(): void {
    const i = wordIndexAt(this.timings, this.elapsed());
    if (i >= 0 && i !== this.last) {
      this.last = i;
      this.onWord(this.timings[i]!);
    }
    if (i === this.timings.length - 1) this.stop();
  }
}
