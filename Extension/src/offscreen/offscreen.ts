import type { FromOffscreen, ToOffscreen, WordTiming } from "../shared/messages";
import { estimateWordTimings, wordIndexAt } from "../shared/timing";

let audio: HTMLAudioElement | null = null;
let objectUrl: string | null = null;
let timer: ReturnType<typeof setInterval> | undefined;

function send(message: FromOffscreen): void {
  chrome.runtime.sendMessage(message).catch(() => {});
}

function stop(): void {
  clearInterval(timer);
  timer = undefined;
  if (audio) {
    audio.onended = null;
    audio.onerror = null;
    audio.pause();
    audio.removeAttribute("src");
    audio.load();
    audio = null;
  }
  if (objectUrl) {
    URL.revokeObjectURL(objectUrl);
    objectUrl = null;
  }
}

function play(message: Extract<ToOffscreen, { type: "play" }>): void {
  stop();
  const bytes = Uint8Array.from(atob(message.audioBase64), (c) => c.charCodeAt(0));
  objectUrl = URL.createObjectURL(new Blob([bytes], { type: message.mime }));
  const el = new Audio(objectUrl);
  el.preservesPitch = true;
  el.playbackRate = message.rate;
  audio = el;
  const { id } = message;
  let words: WordTiming[] = message.words;
  let lastWord = -1;
  let failed = false;
  const fail = (detail: string) => {
    if (audio !== el || failed) return;
    failed = true;
    clearInterval(timer);
    send({ target: "worker", type: "audio-error", id, message: detail });
  };

  const tick = () => {
    if (audio !== el || words.length === 0) return;
    const i = wordIndexAt(words, el.currentTime * 1000);
    if (i >= 0 && i !== lastWord) {
      lastWord = i;
      const w = words[i]!;
      send({ target: "worker", type: "audio-word", id, start: w.start, end: w.end });
    }
  };

  el.onloadedmetadata = () => {
    if (words.length === 0 && Number.isFinite(el.duration)) {
      words = estimateWordTimings(message.text, el.duration * 1000);
    }
  };
  el.onended = () => {
    if (audio !== el) return;
    clearInterval(timer);
    send({ target: "worker", type: "audio-ended", id });
  };
  el.onerror = () => fail(`The audio could not be played (${el.error?.message || "unsupported format"}).`);
  timer = setInterval(tick, 30);
  el.play().catch((err: unknown) => {
    // A load failure also fires onerror; an aborted play (stop/seek) is expected.
    if (err instanceof DOMException && err.name === "AbortError") return;
    fail(err instanceof Error ? err.message : String(err));
  });
}

chrome.runtime.onMessage.addListener((message: ToOffscreen) => {
  if (message?.target !== "offscreen") return;
  switch (message.type) {
    case "play":
      play(message);
      break;
    case "pause":
      audio?.pause();
      break;
    case "resume":
      void audio?.play().catch(() => {});
      break;
    case "stop":
      stop();
      break;
    case "rate":
      if (audio) audio.playbackRate = message.rate;
      break;
  }
});
