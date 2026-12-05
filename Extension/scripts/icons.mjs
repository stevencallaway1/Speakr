// Draws the toolbar icon (a waveform on a rounded square) as a PNG, so the
// repository carries no binary image files.
import { Buffer } from "node:buffer";
import { deflateSync } from "node:zlib";

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});

function crc32(buf) {
  let c = 0xffffffff;
  for (const byte of buf) c = CRC_TABLE[(c ^ byte) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, "ascii"), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([len, body, crc]);
}

function insideRoundedRect(x, y, size, radius) {
  const cx = Math.min(Math.max(x, radius), size - radius);
  const cy = Math.min(Math.max(y, radius), size - radius);
  return (x - cx) ** 2 + (y - cy) ** 2 <= radius ** 2;
}

const BARS = [0.34, 0.62, 0.9, 0.62, 0.34];

function insideBar(x, y, size) {
  const barWidth = size * 0.1;
  const gap = size * 0.06;
  const total = BARS.length * barWidth + (BARS.length - 1) * gap;
  const left = (size - total) / 2;
  for (let i = 0; i < BARS.length; i++) {
    const x0 = left + i * (barWidth + gap);
    const h = BARS[i] * size * 0.62;
    const y0 = (size - h) / 2;
    const r = barWidth / 2;
    if (x < x0 || x > x0 + barWidth) continue;
    const cy = Math.min(Math.max(y, y0 + r), y0 + h - r);
    if ((x - (x0 + r)) ** 2 + (y - cy) ** 2 <= r * r) return true;
  }
  return false;
}

export function makeIconPng(size) {
  const samples = 4;
  const raw = Buffer.alloc(size * (size * 4 + 1));
  const bg = [91, 76, 219];
  for (let py = 0; py < size; py++) {
    raw[py * (size * 4 + 1)] = 0;
    for (let px = 0; px < size; px++) {
      let cover = 0;
      let bar = 0;
      for (let sy = 0; sy < samples; sy++) {
        for (let sx = 0; sx < samples; sx++) {
          const x = px + (sx + 0.5) / samples;
          const y = py + (sy + 0.5) / samples;
          if (insideRoundedRect(x, y, size, size * 0.22)) {
            cover++;
            if (insideBar(x, y, size)) bar++;
          }
        }
      }
      const n = samples * samples;
      const t = cover ? bar / cover : 0;
      const o = py * (size * 4 + 1) + 1 + px * 4;
      raw[o] = Math.round(bg[0] + (255 - bg[0]) * t);
      raw[o + 1] = Math.round(bg[1] + (255 - bg[1]) * t);
      raw[o + 2] = Math.round(bg[2] + (255 - bg[2]) * t);
      raw[o + 3] = Math.round((cover / n) * 255);
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(size, 0);
  header.writeUInt32BE(size, 4);
  header[8] = 8;
  header[9] = 6;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", header),
    chunk("IDAT", deflateSync(raw)),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}
