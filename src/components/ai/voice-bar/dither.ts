/**
 * @fileOverview The lattice behind the Shule Altra voice bar.
 *
 * One 8x8 Bayer matrix, square cells measured in whole device pixels, and the
 * small amount of maths that lets a word condense out of the wave and land in
 * its own shape. Deliberately free of canvas and DOM access so the geometry can
 * be checked from a plain node script, and so any surface can mount the same
 * horizon without dragging the bar in with it.
 *
 * This is an adapted port of Hairline UI's Voice bar (MIT, hairlineui.com),
 * rewritten to this product's palette, tokens and reduced-motion hook. See
 * `dither-horizon.tsx` for the frame loop.
 */

/** Canonical 8x8 ordered dither matrix, values 0..63. */
export const BAYER_8: readonly number[] = Object.freeze([
  0, 32, 8, 40, 2, 34, 10, 42,
  48, 16, 56, 24, 50, 18, 58, 26,
  12, 44, 4, 36, 14, 46, 6, 38,
  60, 28, 52, 20, 62, 30, 54, 22,
  3, 35, 11, 43, 1, 33, 9, 41,
  51, 19, 59, 27, 49, 17, 57, 25,
  15, 47, 7, 39, 13, 45, 5, 37,
  63, 31, 55, 23, 61, 29, 53, 21,
]);

/** Threshold in 0..1 for a lattice position. Tiles forever in both axes. */
export function bayer(x: number, y: number): number {
  return (BAYER_8[(((y % 8) + 8) % 8) * 8 + (((x % 8) + 8) % 8)] + 0.5) / 64;
}

export const MIN_DEVICE_CELL = 2;
export const MAX_DEVICE_CELL = 6;
export const DEFAULT_CELL_CSS = 2.5;

/**
 * Rounds a requested CSS cell size to a whole number of device pixels and
 * returns the size in CSS px. Every cell then covers exactly the same pixels at
 * 1x, 2x and 3x, so the lattice never shimmers.
 */
export function snapCell(cssSize: number, dpr: number): number {
  const ratio = Number.isFinite(dpr) && dpr > 0 ? dpr : 1;
  const requested = Number.isFinite(cssSize) ? cssSize : DEFAULT_CELL_CSS;
  const device = Math.min(
    MAX_DEVICE_CELL,
    Math.max(MIN_DEVICE_CELL, Math.round(requested * ratio)),
  );
  return device / ratio;
}

export type FieldGeometry = {
  /** CSS px the returned size should be painted at. */
  width: number;
  height: number;
  /** CSS px per cell. */
  cell: number;
  /** Device px per cell, always a whole number. */
  cellDevice: number;
  dpr: number;
  cols: number;
  rows: number;
  /** Pixel size of the ImageData buffer the loop writes into. */
  bufferWidth: number;
  bufferHeight: number;
};

export function fieldGeometry(
  cssWidth: number,
  cssHeight: number,
  dpr: number,
  requestedCell: number = DEFAULT_CELL_CSS,
): FieldGeometry {
  const ratio = Number.isFinite(dpr) && dpr > 0 ? dpr : 1;
  const cell = snapCell(requestedCell, ratio);
  const cellDevice = Math.max(1, Math.round(cell * ratio));
  const width = Math.max(0, Number.isFinite(cssWidth) ? cssWidth : 0);
  const height = Math.max(0, Number.isFinite(cssHeight) ? cssHeight : 0);
  const cols = Math.max(0, Math.round((width * ratio) / cellDevice));
  const rows = Math.max(0, Math.round((height * ratio) / cellDevice));
  return {
    width,
    height,
    cell,
    cellDevice,
    dpr: ratio,
    cols,
    rows,
    bufferWidth: cols,
    bufferHeight: rows,
  };
}

export type VoiceBarState = 'idle' | 'listening' | 'thinking' | 'speaking';

/** Muting is a flag on the bar, but it paints its own fold, so the crest takes it. */
export type CrestState = VoiceBarState | 'muted';

const clamp01 = (value: number) => (value < 0 ? 0 : value > 1 ? 1 : value);

/** Linear read of an audio band list at a normalised x position. */
export function sampleSpectrum(
  spectrum: ArrayLike<number> | null | undefined,
  u: number,
): number | null {
  if (!spectrum || spectrum.length === 0) return null;
  const length = spectrum.length;
  const position = clamp01(u) * (length - 1);
  const index = Math.floor(position);
  const next = Math.min(length - 1, index + 1);
  const mix = position - index;
  const a = Number(spectrum[index]) || 0;
  const b = Number(spectrum[next]) || 0;
  return clamp01(a * (1 - mix) + b * mix);
}

/**
 * Height of the dither crest at a normalised x position, in 0..1.
 *
 * Pure: the same inputs always paint the same frame, which keeps tests honest.
 * `spectrum` is optional; without it listening falls back to a syllable rhythm.
 */
export function crest(
  state: CrestState,
  u: number,
  timeSeconds: number,
  spectrum?: ArrayLike<number> | null,
): number {
  const x = clamp01(u);
  const t = Number.isFinite(timeSeconds) ? timeSeconds : 0;
  const TAU = Math.PI * 2;

  switch (state) {
    case 'idle':
      return 0;

    case 'muted': {
      // One dotted row that breathes: about every other cell, quietly.
      const breath = 0.6 + 0.4 * Math.sin(t * 1.15);
      const dotted = (x * 34) % 1 < 0.5 ? 1 : 0.18;
      return clamp01((0.07 + 0.055 * breath) * dotted);
    }

    case 'thinking': {
      // A scanner glides edge to edge with a trailing wake, densest where it works.
      const travel = (t * 0.28) % 2;
      const path = travel <= 1 ? travel : 2 - travel;
      const distance = Math.abs(x - path);
      const wake = Math.exp(-distance * 6.5);
      const core = Math.exp(-distance * 26);
      return clamp01(0.05 + wake * 0.62 + core * 0.34);
    }

    case 'speaking': {
      // A centre-weighted dome that pulses while the reply streams.
      const dome = Math.pow(Math.sin(Math.PI * x), 1.4);
      const pulse = 0.5 + 0.5 * Math.sin(t * 2.3 - x * 2.2);
      return clamp01(dome * (0.34 + 0.5 * pulse));
    }

    case 'listening':
    default: {
      const measured = sampleSpectrum(spectrum, x);
      if (measured !== null) {
        // Real bands read low; lift them so the crest still opens checkerboards.
        return clamp01(0.08 + Math.pow(measured, 0.72) * 0.92);
      }
      const a = Math.sin(TAU * x * 1.7 + t * 1.25);
      const b = Math.sin(TAU * x * 3.3 - t * 2.05);
      const c = Math.sin(TAU * x * 5.9 + t * 3.3) * 0.45;
      const blend = 0.5 + 0.5 * (a * 0.46 + b * 0.34 + c * 0.2);
      const syllable = 0.62 + 0.38 * Math.sin(t * 1.9);
      return clamp01(0.05 + blend * 0.86 * syllable);
    }
  }
}

/** A crest plus any travelling onset ripples, still in 0..1. */
export function crestWithRipples(
  base: number,
  u: number,
  ripples: readonly { x: number; born: number }[],
  now: number,
): number {
  if (ripples.length === 0) return base;
  let total = base;
  for (const ripple of ripples) {
    const age = now - ripple.born;
    if (age < 0 || age > 0.9) continue;
    const radius = age * 0.85;
    const ring = Math.exp(-Math.pow((Math.abs(u - ripple.x) - radius) * 22, 2));
    total += ring * 0.32 * (1 - age / 0.9);
  }
  return clamp01(total);
}

export type WordCell = {
  /** Lattice cell indices. */
  x: number;
  y: number;
  /** Seconds before this cell starts to rise, so the word forms left to right. */
  delay: number;
  /** Bayer rank of the cell, used to dissolve in ordered dither. */
  order: number;
};

/**
 * Picks the lattice cells that cover a word's measured box. One cell per
 * column/row pair, jittered by the dither matrix so the shape reads as grains
 * rather than a solid slab; `delay` carries the left-to-right lift.
 */
export function wordCells(
  rect: { left: number; top: number; width: number; height: number },
  field: Pick<FieldGeometry, 'cell' | 'cols' | 'rows'>,
  maxCells = 96,
): WordCell[] {
  if (!(rect.width > 0) || !(rect.height > 0) || field.cell <= 0) return [];
  const cells: WordCell[] = [];
  const startCol = Math.max(0, Math.floor(rect.left / field.cell));
  const endCol = Math.min(field.cols - 1, Math.ceil((rect.left + rect.width) / field.cell));
  const startRow = Math.max(0, Math.floor(rect.top / field.cell));
  const endRow = Math.min(field.rows - 1, Math.ceil((rect.top + rect.height) / field.cell));
  if (endCol < startCol || endRow < startRow) return [];

  const columns = Math.max(1, endCol - startCol);
  for (let y = startRow; y <= endRow; y += 1) {
    for (let x = startCol; x <= endCol; x += 1) {
      const threshold = bayer(x, y);
      // Keep the cells a word would actually ink, not every cell in its box.
      if (threshold < 0.22) continue;
      cells.push({
        x,
        y,
        delay: ((x - startCol) / columns) * 0.16,
        order: Math.floor(threshold * 64),
      });
    }
  }
  if (cells.length <= maxCells) return cells;
  // Thin deterministically so a long word cannot flood the loop.
  const step = cells.length / maxCells;
  return Array.from({ length: maxCells }, (_, index) => cells[Math.floor(index * step)]);
}

/** Opacity of a condensing word's cells at a given age in seconds. */
export function condenseAlpha(age: number, delay: number): number {
  const local = age - delay;
  if (local <= 0) return 0;
  if (local < 0.42) return clamp01(local / 0.12); // lift off the wave
  if (local < 0.58) return 1; // hold, hot
  if (local < 0.92) return 1 - (local - 0.58) / 0.34; // dissolve in Bayer order
  return 0;
}

/** Grid rank for the ordered dissolve, in 0..1. */
export function dissolveRank(order: number): number {
  return clamp01(order / 64);
}
