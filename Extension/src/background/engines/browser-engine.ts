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
    void localBrowserVoice(options.voiceId).then((voice) => {
      if (token !== this.token) return;
      if (!voice) {
        events.error(new EngineError("no-voice", "Chrome has no offline voice available. Open Speakr and choose Speakr app (local)."));
        return;
      }
      this.speakWithVoice(token, text, options.rate, voice, events);
    }, () => {
      if (token === this.token) events.error(new EngineError("no-voice", "Chrome couldn't load its offline voices."));
    });
  }

  private speakWithVoice(
    token: number,
    text: string,
    rate: number,
    voice: chrome.tts.TtsVoice,
    events: Parameters<SentenceSpeaker["speak"]>[2],
  ): void {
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
        rate,
        voiceName: voice.voiceName,
        extensionId: voice.extensionId,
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
              const length = event.length && event.length > 0 ? event.length : wordLengthAt(text, at);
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

async function localVoices(): Promise<chrome.tts.TtsVoice[]> {
  const voices = await new Promise<chrome.tts.TtsVoice[]>((resolve) => chrome.tts.getVoices(resolve));
  return voices.filter((voice) =>
    voice.remote === false && voice.voiceName && !voices.some((other) =>
      other.remote !== false && other.voiceName === voice.voiceName
      && (!voice.extensionId || other.extensionId === voice.extensionId),
    ),
  );
}

/** Chrome matches by name and optional extension ID. Always choose an
 * unambiguous local voice, including when a saved online voice goes away. */
export async function localBrowserVoice(preferred: string | null): Promise<chrome.tts.TtsVoice | undefined> {
  const voices = await localVoices();
  const locale = navigator.language;
  return voices.find((voice) => voice.voiceName === preferred)
    ?? voices.find((voice) => voice.lang === locale)
    ?? voices.find((voice) => voice.lang?.split("-")[0] === locale.split("-")[0])
    ?? voices[0];
}

export async function listBrowserVoices(): Promise<VoiceOption[]> {
  const voices = await localVoices();
  return voices.map((v) => ({
    id: v.voiceName!,
    label: `${v.voiceName}${v.lang ? ` (${v.lang})` : ""}`,
    lang: v.lang,
  }));
}

export function createBrowserEngine(): SequentialEngine {
  return new SequentialEngine("browser", new ChromeTtsSpeaker(), listBrowserVoices);
}
