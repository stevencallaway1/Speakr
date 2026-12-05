import { readFile } from "node:fs/promises";
import { createServer, type IncomingMessage, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { extname, join, normalize } from "node:path";

export interface SpeechRequest {
  input: string;
  voice_id: string;
  model: string;
  audio_format: string;
  authorization: string | undefined;
}

export interface MockServer {
  url: string;
  /** Requests made to /v1/audio/speech, in order. */
  speech: SpeechRequest[];
  /** Status code to return from the API (200 = work normally). */
  failWith: number;
  close(): Promise<void>;
}

export const MOCK_KEY = "sk-mock-speechify";

export const MOCK_VOICES = [
  { id: "george", display_name: "George", locale: "en-US", gender: "male", type: "shared" },
  { id: "lisa", display_name: "Lisa", locale: "en-GB", gender: "female", type: "shared" },
];

const TYPES: Record<string, string> = { ".html": "text/html; charset=utf-8", ".css": "text/css", ".js": "text/javascript" };

/** 16-bit mono PCM silence as a WAV file. */
export function silentWav(durationMs: number, sampleRate = 8000): Buffer {
  const samples = Math.max(1, Math.round((durationMs / 1000) * sampleRate));
  const data = samples * 2;
  const b = Buffer.alloc(44 + data);
  b.write("RIFF", 0);
  b.writeUInt32LE(36 + data, 4);
  b.write("WAVEfmt ", 8);
  b.writeUInt32LE(16, 16);
  b.writeUInt16LE(1, 20);
  b.writeUInt16LE(1, 22);
  b.writeUInt32LE(sampleRate, 24);
  b.writeUInt32LE(sampleRate * 2, 28);
  b.writeUInt16LE(2, 32);
  b.writeUInt16LE(16, 34);
  b.write("data", 36);
  b.writeUInt32LE(data, 40);
  return b;
}

/** Speech marks shaped like Speechify's: a sentence whose chunks are words. */
export function speechMarks(text: string, msPerChar = 55) {
  const chunks: Array<Record<string, unknown>> = [];
  for (const m of text.matchAll(/[\p{L}\p{N}][\p{L}\p{N}'\u2019]*/gu)) {
    const start = m.index;
    const end = start + m[0].length;
    chunks.push({ type: "word", start, end, start_time: start * msPerChar, end_time: end * msPerChar, value: m[0] });
  }
  return { type: "sentence", start: 0, end: text.length, start_time: 0, end_time: text.length * msPerChar, value: text, chunks };
}

async function body(req: IncomingMessage): Promise<string> {
  const parts: Buffer[] = [];
  for await (const chunk of req) parts.push(chunk as Buffer);
  return Buffer.concat(parts).toString("utf8");
}

/**
 * Serves the fixture pages and a stand-in for the Speechify API
 * (`/v1/voices`, `/v1/audio/speech`) on one localhost port.
 */
export async function startServer(fixturesDir: string): Promise<MockServer> {
  const state: MockServer = { url: "", speech: [], failWith: 200, close: async () => {} };
  const server: Server = createServer(async (req, res) => {
    const url = new URL(req.url ?? "/", "http://localhost");
    try {
      if (url.pathname.startsWith("/v1/")) {
        res.setHeader("Access-Control-Allow-Origin", "*");
        res.setHeader("Access-Control-Allow-Headers", "Authorization, Content-Type, Accept");
        if (req.method === "OPTIONS") {
          res.writeHead(204).end();
          return;
        }
        const auth = req.headers.authorization;
        if (auth !== `Bearer ${MOCK_KEY}`) {
          res.writeHead(401, { "Content-Type": "application/json" }).end(JSON.stringify({ error: "invalid api key" }));
          return;
        }
        if (state.failWith !== 200) {
          res.writeHead(state.failWith, { "Content-Type": "application/json" }).end(JSON.stringify({ error: "mock failure" }));
          return;
        }
        if (url.pathname === "/v1/voices" && req.method === "GET") {
          res.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify(MOCK_VOICES));
          return;
        }
        if (url.pathname === "/v1/audio/speech" && req.method === "POST") {
          const parsed = JSON.parse(await body(req)) as Omit<SpeechRequest, "authorization">;
          state.speech.push({ ...parsed, authorization: auth });
          const marks = speechMarks(parsed.input);
          const audio = silentWav(Math.max(500, parsed.input.length * 55 + 150));
          res.writeHead(200, { "Content-Type": "application/json" }).end(
            JSON.stringify({ audio_data: audio.toString("base64"), audio_format: "wav", billable_characters_count: parsed.input.length, speech_marks: marks }),
          );
          return;
        }
        res.writeHead(404).end();
        return;
      }
      const path = normalize(join(fixturesDir, url.pathname === "/" ? "article.html" : url.pathname));
      if (!path.startsWith(fixturesDir)) {
        res.writeHead(403).end();
        return;
      }
      const data = await readFile(path);
      res.writeHead(200, { "Content-Type": TYPES[extname(path)] ?? "application/octet-stream" }).end(data);
    } catch {
      res.writeHead(404).end("not found");
    }
  });
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  const { port } = server.address() as AddressInfo;
  state.url = `http://127.0.0.1:${port}`;
  state.close = () =>
    new Promise<void>((resolve) => {
      server.close(() => resolve());
      server.closeAllConnections();
    });
  return state;
}
