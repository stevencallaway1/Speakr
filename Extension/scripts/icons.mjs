// Draws the toolbar icon as a PNG, so the repository carries no binary image
// files. It is the Mac app icon (Scripts/make-app-icon.swift and
// design/speakr-app-icon.svg) scaled down: five white bars on a violet
// gradient tile. Keep the three in step: change the geometry or colors in
// all of them, or in none.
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

// Geometry on a 1024 canvas, origin top left, matching the Mac icon.
const LARGE_TILE = { x: 100, y: 100, size: 824, radius: 185.4 };
const LARGE_BARS = [
  { x: 312.2, y: 442.0, w: 53.6, h: 140.0 },
  { x: 398.7, y: 384.3, w: 53.6, h: 255.4 },
  { x: 485.2, y: 326.6, w: 53.6, h: 370.8 },
  { x: 571.7, y: 384.3, w: 53.6, h: 255.4 },
  { x: 658.2, y: 442.0, w: 53.6, h: 140.0 },
];
// At 16 px five bars blur into one shape, so that size draws three 2 px bars
// on whole pixels (64 units = 1 px), the way small system icons are simplified.
const SMALL_TILE = { x: 64, y: 64, size: 896, radius: 192 };
const SMALL_BARS = [
  { x: 256, y: 320, w: 128, h: 384 },
  { x: 448, y: 192, w: 128, h: 640 },
  { x: 640, y: 320, w: 128, h: 384 },
];
// iconFill: #8474FF to #5142D2 along this line.
const GRADIENT = { x0: 371, y0: 125, x1: 653, y1: 899 };
const FROM = [0x84, 0x74, 0xff];
const TO = [0x51, 0x42, 0xd2];

function insideRoundedRect(x, y, left, top, width, height, radius) {
  if (x < left || x > left + width || y < top || y > top + height) return false;
  const cx = Math.min(Math.max(x, left + radius), left + width - radius);
  const cy = Math.min(Math.max(y, top + radius), top + height - radius);
  return (x - cx) ** 2 + (y - cy) ** 2 <= radius ** 2;
}

function insideTile(tile, x, y) {
  return insideRoundedRect(x, y, tile.x, tile.y, tile.size, tile.size, tile.radius);
}

function insideBar(bars, x, y) {
  return bars.some((b) => insideRoundedRect(x, y, b.x, b.y, b.w, b.h, b.w / 2));
}

function fillAt(x, y) {
  const dx = GRADIENT.x1 - GRADIENT.x0;
  const dy = GRADIENT.y1 - GRADIENT.y0;
  const t = Math.min(1, Math.max(0, ((x - GRADIENT.x0) * dx + (y - GRADIENT.y0) * dy) / (dx * dx + dy * dy)));
  return FROM.map((c, i) => c + (TO[i] - c) * t);
}

export function makeIconPng(size) {
  const samples = 8;
  const small = size <= 16;
  const tile = small ? SMALL_TILE : LARGE_TILE;
  const bars = small ? SMALL_BARS : LARGE_BARS;
  const unit = 1024 / size;
  const raw = Buffer.alloc(size * (size * 4 + 1));
  for (let py = 0; py < size; py++) {
    raw[py * (size * 4 + 1)] = 0;
    for (let px = 0; px < size; px++) {
      let cover = 0;
      const sum = [0, 0, 0];
      for (let sy = 0; sy < samples; sy++) {
        for (let sx = 0; sx < samples; sx++) {
          const x = (px + (sx + 0.5) / samples) * unit;
          const y = (py + (sy + 0.5) / samples) * unit;
          if (!insideTile(tile, x, y)) continue;
          cover++;
          const c = insideBar(bars, x, y) ? [255, 255, 255] : fillAt(x, y);
          sum[0] += c[0];
          sum[1] += c[1];
          sum[2] += c[2];
        }
      }
      const o = py * (size * 4 + 1) + 1 + px * 4;
      // Straight (not premultiplied) alpha: average color of covered samples.
      raw[o] = cover ? Math.round(sum[0] / cover) : 0;
      raw[o + 1] = cover ? Math.round(sum[1] / cover) : 0;
      raw[o + 2] = cover ? Math.round(sum[2] / cover) : 0;
      raw[o + 3] = Math.round((cover / (samples * samples)) * 255);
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
