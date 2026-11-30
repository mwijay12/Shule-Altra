/**
 * Renders the dither field to PNGs so the lattice can be reviewed without a
 * browser: the still frame per state, plus live frames with a condensed word
 * and a ripple. Not wired into CI; run it when the paint changes.
 *
 *   npx tsx --tsconfig tsconfig.smoke.json scripts/demo-smoke/voice-bar-render.ts
 */
import { deflateSync } from 'node:zlib';
import { writeFileSync, mkdirSync } from 'node:fs';
import { fieldGeometry, wordCells, crest, type CrestState } from '../../src/components/ai/voice-bar/dither';
import { paintField, paintStillCrest, toStops } from '../../src/components/ai/voice-bar/paint';

const OUT = 'scripts/demo-smoke/out/voice-bar';
mkdirSync(OUT, { recursive: true });

const STOPS = toStops(['#1F5BA6', '#2F6FBF', '#5A7FD8', '#7C5AE0', '#9B6BE8', '#C08BF0']);
const THINKING = toStops(['#0E7490', '#5163C8', '#7C5AE0', '#A78BFA']);

function crc32(buf: Buffer): number {
  let crc = ~0;
  for (const byte of buf) {
    crc ^= byte;
    for (let bit = 0; bit < 8; bit += 1) crc = (crc >>> 1) ^ (0xedb88320 & -(crc & 1));
  }
  return ~crc >>> 0;
}

function chunk(type: string, data: Buffer): Buffer {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([length, body, crc]);
}

type Rgba = { width: number; height: number; data: Uint8ClampedArray };

/** Writes the field at 1x and a 6x nearest-neighbour zoom for inspection. */
function png(image: Rgba, zoom: number, background: [number, number, number]): Buffer {
  const width = image.width * zoom;
  const height = image.height * zoom;
  const raw = Buffer.alloc((width * 3 + 1) * height);
  let cursor = 0;
  for (let y = 0; y < height; y += 1) {
    raw[cursor++] = 0;
    for (let x = 0; x < width; x += 1) {
      const source = ((Math.floor(y / zoom) * image.width) + Math.floor(x / zoom)) * 4;
      const alpha = image.data[source + 3] / 255;
      for (let channel = 0; channel < 3; channel += 1) {
        raw[cursor++] = Math.round(image.data[source + channel] * alpha + background[channel] * (1 - alpha));
      }
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8; // bit depth
  header[9] = 2; // truecolour
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', header),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

const field = fieldGeometry(340, 56, 2, 2.5);
const card = fieldGeometry(340, 128, 2, 2.5);

function still(name: string, state: CrestState, geometry = field, surface: [number, number, number] = [248, 250, 252], bright = false) {
  const data = paintStillCrest(geometry, state, state === 'thinking' ? THINKING : STOPS, bright);
  if (!data) throw new Error('no data');
  writeFileSync(`${OUT}/${name}.png`, png({ width: geometry.cols, height: geometry.rows, data }, 6, surface));
}

still('still-idle', 'idle');
still('still-listening', 'listening');
still('still-muted', 'muted');
still('still-thinking', 'thinking');
still('still-speaking', 'speaking');
still('still-listening-dark', 'listening', field, [16, 20, 30], true);

// A live listening frame with a ripple and one word condensing into its cells.
const live = new Uint8ClampedArray(field.cols * field.rows * 4);
const wordAt = wordCells({ left: 96, top: 10, width: 54, height: 18 }, field, 64).map((cell) => ({
  x: cell.x,
  y: cell.y,
  order: cell.order,
}));
paintField(live, field, {
  state: 'listening',
  time: 2.4,
  stops: STOPS,
  brightInk: false,
  ripples: [{ x: 0.3, born: 2.1 }],
  flights: [{ cells: wordAt, born: 2.2 }],
});
writeFileSync(`${OUT}/live-listening-word.png`, png({ width: field.cols, height: field.rows, data: live }, 6, [248, 250, 252]));

// The expanded card, same clock, so the transcript area can be checked.
const cardLive = new Uint8ClampedArray(card.cols * card.rows * 4);
paintField(cardLive, card, {
  state: 'listening',
  time: 1.3,
  stops: STOPS,
  brightInk: false,
});
writeFileSync(`${OUT}/card-listening.png`, png({ width: card.cols, height: card.rows, data: cardLive }, 3, [248, 250, 252]));

// Coverage report: how much of the surface each state lights, and at what height.
for (const state of ['muted', 'listening', 'thinking', 'speaking'] as const) {
  let lit = 0;
  let peak = 0;
  for (let x = 0; x < field.cols; x += 1) {
    peak = Math.max(peak, crest(state, x / (field.cols - 1), 1.7));
  }
  const data = paintStillCrest(field, state, STOPS, false)!;
  for (let index = 3; index < data.length; index += 4) if (data[index] > 0) lit += 1;
  console.log(`${state.padEnd(10)} peak ${(peak * 100).toFixed(0)}%  lit ${((lit / (field.cols * field.rows)) * 100).toFixed(1)}%`);
}
console.log(`Wrote ${OUT}/*.png`);
