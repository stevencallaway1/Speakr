// The Speakr app's side of the browser companion protocol, for tests. It
// answers hello, "plays" sentences in real time (silently) and reports each
// one as it starts. Used behind a fake native host (fake-host.mjs) or behind
// the real speakr-bridge over the app's Unix socket (fake-app-socket.mjs).
import { appendFileSync, existsSync, readFileSync, renameSync } from "node:fs";

const VOICES = [
  { id: 3, name: "Heart (US English, female)" },
  { id: 12, name: "Michael (US English, male)" },
];

/** Every message from the extension is appended to `log` as a JSON line. */
export function recorder(log) {
  return (entry) => {
    if (log) appendFileSync(log, JSON.stringify(entry) + "\n");
  };
}

/** Length-prefixed JSON, as Chrome's native messaging and the app socket use. */
export function frame(message) {
  const json = Buffer.from(JSON.stringify(message), "utf8");
  const header = Buffer.alloc(4);
  header.writeUInt32LE(json.length, 0);
  return Buffer.concat([header, json]);
}

export function frameReader(onMessage) {
  let buffer = Buffer.alloc(0);
  return (chunk) => {
    buffer = Buffer.concat([buffer, chunk]);
    while (buffer.length >= 4) {
      const length = buffer.readUInt32LE(0);
      if (buffer.length < 4 + length) break;
      const json = buffer.subarray(4, 4 + length).toString("utf8");
      buffer = buffer.subarray(4 + length);
      onMessage(JSON.parse(json));
    }
  };
}

/**
 * JSON lines written to "<log>.cmd" are sent to the extension, which lets a
 * test act as the app (for example asking the extension to read the page).
 */
export function watchCommands(log, send) {
  if (!log) return;
  const commands = `${log}.cmd`;
  setInterval(() => {
    if (!existsSync(commands)) return;
    const taken = `${commands}.${process.pid}`;
    try {
      renameSync(commands, taken);
    } catch {
      return;
    }
    for (const line of readFileSync(taken, "utf8").split("\n")) {
      if (line.trim()) send(JSON.parse(line));
    }
  }, 100);
}

export function createFakeApp(send, record) {
  let play = null;

  const msFor = (text, rate) => Math.max(400, (text.length * 45) / rate);

  function stopPlay() {
    if (play) clearTimeout(play.timer);
    play = null;
  }

  function playSentence() {
    if (!play) return;
    const { session, sentences, index, rate } = play;
    if (index >= sentences.length) {
      stopPlay();
      send({ type: "finished", session });
      return;
    }
    const durationMs = msFor(sentences[index], rate);
    send({ type: "sentence", session, index, durationMs });
    play.remaining = durationMs;
    play.startedAt = Date.now();
    play.timer = setTimeout(() => {
      if (!play || play.session !== session) return;
      play.index++;
      playSentence();
    }, durationMs);
  }

  return function handle(message) {
    record(message);
    switch (message.type) {
      case "hello":
        send({ type: "hello", protocol: 1, app: "Speakr", version: "1.3.0", voices: VOICES, defaultVoiceId: 3, speed: 1 });
        break;
      case "play":
        if (play) send({ type: "ended", session: play.session, reason: "replaced" });
        stopPlay();
        play = { session: message.session, sentences: message.sentences, index: message.startIndex, rate: message.rate ?? 1, paused: false };
        send({ type: "state", session: message.session, state: "preparing" });
        setTimeout(() => {
          if (!play || play.session !== message.session) return;
          send({ type: "state", session: message.session, state: "playing" });
          playSentence();
        }, 150);
        break;
      case "pause":
        if (play?.session === message.session && !play.paused) {
          clearTimeout(play.timer);
          play.paused = true;
          play.remaining -= Date.now() - play.startedAt;
          send({ type: "state", session: message.session, state: "paused" });
        }
        break;
      case "resume":
        if (play?.session === message.session && play.paused) {
          play.paused = false;
          play.startedAt = Date.now();
          const session = play.session;
          play.timer = setTimeout(() => {
            if (!play || play.session !== session) return;
            play.index++;
            playSentence();
          }, Math.max(0, play.remaining));
          send({ type: "state", session, state: "playing" });
        }
        break;
      case "seek":
        if (play?.session === message.session) {
          clearTimeout(play.timer);
          play.index = message.index;
          play.paused = false;
          playSentence();
        }
        break;
      case "rate":
        if (play?.session === message.session) play.rate = message.rate;
        break;
      case "stop":
        if (play?.session === message.session) stopPlay();
        break;
      default:
        break;
    }
  };
}
