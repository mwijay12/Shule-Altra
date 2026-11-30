/**
 * @fileOverview Turns the lattice maths into pixels.
 *
 * Kept free of canvas, React and DOM so the same code paints the live field,
 * the reduced-motion still frame, and the PNGs the smoke script renders for
 * review. The loop in `dither-horizon.tsx` only owns scheduling and state.
 */

import {
  bayer,
  condenseAlpha,
  crest,
  crestWithRipples,
  dissolveRank,
  type CrestState,
  type FieldGeometry,
} from './dither';

export type Rgb = [number, number, number];

/** Linear blend; `t` is how far to move from `a` toward `b`. */
export function mix(a: Rgb, b: Rgb, t: number): Rgb {
  const k = Math.min(1, Math.max(0, t));
  return [
    Math.round(a[0] + (b[0] - a[0]) * k),
    Math.round(a[1] + (b[1] - a[1]) * k),
    Math.round(a[2] + (b[2] - a[2]) * k),
  ];
}

/** Accepts #rgb, #rrggbb and rgb()/rgba(); anything else falls back to brand blue. */
export function parseColor(input: string): Rgb {
  const value = input.trim();
  const short = /^#([0-9a-f]{3})$/i.exec(value);
  if (short) {
    return [
      parseInt(short[1][0] + short[1][0], 16),
      parseInt(short[1][1] + short[1][1], 16),
      parseInt(short[1][2] + short[1][2], 16),
    ];
  }
  const long = /^#([0-9a-f]{6})$/i.exec(value);
  if (long) {
    return [
      parseInt(long[1].slice(0, 2), 16),
      parseInt(long[1].slice(2, 4), 16),
      parseInt(long[1].slice(4, 6), 16),
    ];
  }
  const rgb = /^rgba?\(\s*([\d.]+)[\s,]+([\d.]+)[\s,]+([\d.]+)/i.exec(value);
  if (rgb) return [Number(rgb[1]), Number(rgb[2]), Number(rgb[3])];
  return [31, 91, 166];
}

export function toStops(colors: readonly string[]): Rgb[] {
  return colors.length > 0 ? colors.map(parseColor) : [[31, 91, 166]];
}

export function sampleStops(stops: readonly Rgb[], t: number): Rgb {
  if (stops.length === 0) return [31, 91, 166];
  if (stops.length === 1) return stops[0];
  const position = Math.min(1, Math.max(0, t)) * (stops.length - 1);
  const index = Math.floor(position);
  const next = Math.min(stops.length - 1, index + 1);
  const mix = position - index;
  const a = stops[index];
  const b = stops[next];
  return [
    Math.round(a[0] + (b[0] - a[0]) * mix),
    Math.round(a[1] + (b[1] - a[1]) * mix),
    Math.round(a[2] + (b[2] - a[2]) * mix),
  ];
}

/** Perceived luminance, so a light surface gets deep ink instead of a white wash. */
export function luminance(color: Rgb): number {
  return (0.2126 * color[0] + 0.7152 * color[1] + 0.0722 * color[2]) / 255;
}

/** Reads `rgb()`/`rgba()` out of any computed CSS colour string. */
export function luminanceFromCss(value: string): number | null {
  const match = /rgba?\(([^)]+)\)/.exec(value);
  if (!match) return null;
  const [r, g, b] = match[1].split(',').map((part) => parseFloat(part));
  if (![r, g, b].every((number) => Number.isFinite(number))) return null;
  return luminance([r, g, b]);
}

export type WordFlight = {
  cells: { x: number; y: number; order: number }[];
  /** Clock seconds when the word landed. */
  born: number;
};

export type Ripple = { x: number; born: number };

export type PaintOptions = {
  state: CrestState;
  /** Seconds since the loop started; the only clock the paint reads. */
  time: number;
  stops: readonly Rgb[];
  /** Dark surface: white-hot core. Light surface: deep ink. */
  brightInk: boolean;
  spectrum?: ArrayLike<number> | null;
  level?: number | null;
  ripples?: readonly Ripple[];
  flights?: readonly WordFlight[];
};

/**
 * Writes one frame into `data` (RGBA, width*height*4). Callers reuse the buffer;
 * everything is overwritten here, so no stale cells survive.
 */
export function paintField(
  data: Uint8ClampedArray,
  field: FieldGeometry,
  options: PaintOptions,
): void {
  const { cols, rows } = field;
  data.fill(0);
  if (cols < 2 || rows < 2) return;

  const { state, time, stops, brightInk } = options;
  const spectrum = options.spectrum ?? null;
  const level = options.level ?? null;
  const ripples = options.ripples ?? [];
  // A white-hot core on dark, deep ink on light; the body still carries the
  // palette so the wave reads blue through violet rather than one flat navy.
  const inkTop: Rgb = brightInk ? [252, 253, 255] : [15, 26, 46];
  const inkBody: Rgb = brightInk ? [255, 255, 255] : [30, 45, 72];
  const bodyMix = brightInk ? 0.18 : 0.52;

  for (let x = 0; x < cols; x += 1) {
    const u = x / (cols - 1);
    let height = crest(state, u, time, spectrum);
    if (level !== null) height = Math.min(1, height * (0.72 + 0.5 * level));
    height = crestWithRipples(height, u, ripples, time);
    const rgb = sampleStops(stops, u);
    const crestRow = Math.round((1 - height) * (rows - 1));

    for (let y = crestRow; y < rows; y += 1) {
      // Fuse white-hot along the base, open into checkerboards with dark holes
      // through the middle, and hold single grains at the crest.
      const fromBase = rows - 1 - y;
      const local = fromBase / Math.max(1, rows - crestRow);
      const threshold = bayer(x, y);
      const density = 1 - local * 0.92;
      const lit = threshold > density;
      if (!lit && local > 0.15) continue;

      const hot = local < 0.12;
      const color = hot ? inkTop : y === crestRow ? rgb : mix(rgb, inkBody, bodyMix);
      const offset = (y * cols + x) * 4;
      data[offset] = color[0];
      data[offset + 1] = color[1];
      data[offset + 2] = color[2];
      data[offset + 3] = 255;
    }
  }

  // Words: rise out of the wave, land in the shape of the word, dissolve in
  // Bayer order while the crisp DOM word fades in.
  for (const flight of options.flights ?? []) {
    const age = time - flight.born;
    if (age < 0 || age > 1.1) continue;
    for (const cell of flight.cells) {
      const lift = (cell.order / 64) * 0.16;
      const life = condenseAlpha(age, lift);
      if (life <= 0) continue;
      const rank = dissolveRank(cell.order);
      if (life < 1 && rank > life) continue;
      if (cell.x < 0 || cell.x >= cols || cell.y < 0 || cell.y >= rows) continue;
      const rgb = sampleStops(stops, cell.x / (cols - 1));
      const offset = (cell.y * cols + cell.x) * 4;
      data[offset] = rgb[0];
      data[offset + 1] = rgb[1];
      data[offset + 2] = rgb[2];
      data[offset + 3] = Math.round(255 * Math.min(1, life * 1.6));
    }
  }
}

/**
 * One still crest per active state, for prefers-reduced-motion: no loop, no
 * comets, no condensing, just the state drawn once.
 */
export function paintStillCrest(
  field: FieldGeometry,
  state: CrestState,
  stops: readonly Rgb[],
  brightInk: boolean,
): Uint8ClampedArray | null {
  const { cols, rows } = field;
  if (cols < 2 || rows < 2) return null;
  const data = new Uint8ClampedArray(cols * rows * 4);
  // Same rasteriser as the live loop, frozen at t=0: no ripples, no words, so
  // the still frame is the real texture rather than a flat silhouette.
  paintField(data, field, { state, time: 0, stops, brightInk });
  return data;
}
