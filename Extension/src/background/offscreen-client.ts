import type { FromOffscreen, ToOffscreen, WordTiming } from "../shared/messages";

type Listener = (event: FromOffscreen) => void;

/**
 * Plays audio in an offscreen document (service workers cannot play audio)
 * and routes its events back by playback id.
 */
export class OffscreenAudio {
  private creating: Promise<void> | null = null;
  private readonly listeners = new Map<number, Listener>();
  private nextId = 1;

  constructor() {
    chrome.runtime.onMessage.addListener((message: FromOffscreen) => {
      if (message?.target !== "worker") return;
      this.listeners.get(message.id)?.(message);
    });
  }

  private async ensureDocument(): Promise<void> {
    const url = chrome.runtime.getURL("offscreen.html");
    const contexts = await chrome.runtime.getContexts({
      contextTypes: [chrome.runtime.ContextType.OFFSCREEN_DOCUMENT],
      documentUrls: [url],
    });
    if (contexts.length > 0) return;
    if (!this.creating) {
      this.creating = chrome.offscreen
        .createDocument({
          url: "offscreen.html",
          reasons: [chrome.offscreen.Reason.AUDIO_PLAYBACK],
          justification: "Play Speechify voice audio for the page being read aloud.",
        })
        .finally(() => {
          this.creating = null;
        });
    }
    await this.creating;
  }

  async play(
    audio: { audioBase64: string; mime: string; words: WordTiming[] },
    text: string,
    rate: number,
    onEvent: Listener,
  ): Promise<number> {
    await this.ensureDocument();
    const id = this.nextId++;
    this.listeners.clear();
    this.listeners.set(id, (event) => {
      if (event.type !== "audio-word") this.listeners.delete(id);
      onEvent(event);
    });
    await this.send({ target: "offscreen", type: "play", id, ...audio, text, rate });
    return id;
  }

  pause(): void {
    void this.send({ target: "offscreen", type: "pause" });
  }

  resume(): void {
    void this.send({ target: "offscreen", type: "resume" });
  }

  stop(): void {
    this.listeners.clear();
    void this.send({ target: "offscreen", type: "stop" });
  }

  setRate(rate: number): void {
    void this.send({ target: "offscreen", type: "rate", rate });
  }

  private async send(message: ToOffscreen): Promise<void> {
    try {
      await chrome.runtime.sendMessage(message);
    } catch {
      // No offscreen document yet (nothing is playing): nothing to control.
    }
  }
}
