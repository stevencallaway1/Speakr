import type { VoiceOption } from "../../shared/messages";
import { EngineError, SequentialEngine, type SentenceSpeaker } from "./types";

/** Speaks with chrome.tts, which reports word boundaries as it goes. */
export class ChromeTtsSpeaker implements SentenceSpeaker {
  private token = 0;

  speak(
    text: string,
    options: { voiceId: string | null; rate: number },
    events: Parameters<SentenceSpeaker["speak"]>[2],
  ): void {
    const token = ++this.token;
    let started = false;
    const start = () => {
      if (!started) {
        started = true;
        events.started();
      }
    };
    chrome.tts.speak(
      text,
      {
        rate: options.rate,
        voiceName: options.voiceId ?? undefined,
        enqueue: false,
        onEvent: (event) => {
          if (token !== this.token) return;
          switch (event.type) {
            case "start":
              start();
              break;
            case "word": {
              start();
              const at = event.charIndex ?? 0;
              const length = (event as { length?: number }).length ?? wordLengthAt(text, at);
              events.word(at, at + Math.max(length, 1));
              break;
            }
            case "end":
              start();
              this.token++;
              events.end();
              break;
            case "error":
              this.token++;
              // Failing before any audio usually means no usable voice, which
              // will fail the same way for every sentence.
              events.error(
                new EngineError("playback", event.errorMessage || "Chrome could not speak this text.", !started),
              );
              break;
            default:
              break;
          }
        },
      },
      () => {
        const err = chrome.runtime.lastError;
        if (err && token === this.token) {
          this.token++;
          events.error(new EngineError("no-voice", err.message || "Chrome has no voice available."));
        }
      },
    );
  }

  pause(): void {
    chrome.tts.pause();
  }

  resume(): void {
    chrome.tts.resume();
  }

  cancel(): void {
    this.token++;
    chrome.tts.stop();
  }
}

function wordLengthAt(text: string, at: number): number {
  const match = /^[\p{L}\p{N}'\u2019-]+/u.exec(text.slice(at));
  return match ? match[0].length : 1;
}

export async function listBrowserVoices(): Promise<VoiceOption[]> {
  const voices = await new Promise<chrome.tts.TtsVoice[]>((resolve) => chrome.tts.getVoices(resolve));
  return voices
    .filter((v) => v.voiceName)
    .map((v) => ({
      id: v.voiceName!,
      label: `${v.voiceName}${v.lang ? ` (${v.lang})` : ""}${v.remote ? " \u2014 online" : ""}`,
      lang: v.lang,
    }));
}

export function createBrowserEngine(): SequentialEngine {
  return new SequentialEngine("browser", new ChromeTtsSpeaker(), listBrowserVoices);
}
