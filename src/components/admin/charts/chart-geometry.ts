/**
 * @fileOverview Geometry for the morphing chart.
 *
 * One set of marks, three shapes: bars condense into beads, a thread is strung
 * through them, and the fill pours down for the area. Everything is a function
 * of the morph position rather than an animation, so the switch's thumb can be
 * dragged and the chart follows frame by frame.
 *
 * Adapted from Hairline UI's Morphing chart (MIT,
 * https://hairlineui.com/ui/morphing-chart). Curve, bars and beads are pure
 * numbers here so the marks and the readout agree exactly.
 */

export type ChartShape = 'bars' | 'line' | 'area';
export const SHAPES: ChartShape[] = ['bars', 'line', 'area'];
/** Position of each shape along the switch: bars 0, line 1, area 2. */
export function shapePosition(shape: ChartShape): 0 | 1 | 2 {
  return shape === 'bars' ? 0 : shape === 'line' ? 1 : 2;
}
export function nearestShape(position: number, velocity = 0): ChartShape {
  const projected = Math.min(2, Math.max(0, position + velocity * 0.12));
  return projected < 0.5 ? 'bars' : projected < 1.5 ? 'line' : 'area';
}

const clamp01 = (value: number) => (value < 0 ? 0 : value > 1 ? 1 : value);

/** Where a mark sits along the plot. */
export type Plot = {
  width: number;
  height: number;
  paddingLeft: number;
  paddingRight: number;
  paddingTop: number;
  paddingBottom: number;
};

export const DEFAULT_PLOT: Omit<Plot, 'width' | 'height'> = {
  paddingLeft: 44,
  paddingRight: 12,
  paddingTop: 18,
  paddingBottom: 26,
};

export type Point = { x: number; y: number; value: number; index: number };

/** Values are drawn at zero when negative, as the card's honesty rule asks. */
export function scaleValues(values: readonly number[]): number[] {
  return values.map((value) => (Number.isFinite(value) && value > 0 ? value : 0));
}

export function plotExtent(plot: Plot) {
  return {
    left: plot.paddingLeft,
    right: Math.max(1, plot.width - plot.paddingRight),
    top: plot.paddingTop,
    bottom: Math.max(1, plot.height - plot.paddingBottom),
  };
}

/** A rounded top for the scale, so the grid lines land on readable numbers. */
export function niceMax(values: readonly number[]): number {
  const max = Math.max(...scaleValues(values), 1);
  const power = Math.pow(10, Math.floor(Math.log10(max)));
  const scaled = max / power;
  const step = scaled <= 1 ? 1 : scaled <= 2 ? 2 : scaled <= 5 ? 5 : 10;
  return step * power;
}

export function layoutPoints(values: readonly number[], plot: Plot): Point[] {
  const extent = plotExtent(plot);
  const max = niceMax(values);
  const series = scaleValues(values);
  const count = Math.max(1, series.length);
  const span = extent.right - extent.left;
  const band = span / count;
  return series.map((value, index) => ({
    index,
    value,
    x: series.length === 1 ? extent.left + span / 2 : extent.left + band * (index + 0.5),
    y: extent.bottom - (value / max) * (extent.bottom - extent.top),
  }));
}

/* --------------------------------------------------------------------------
   Monotone cubic. It never overshoots a value between two points, which is
   what lets the bead ride the same curve the line is drawn from.
   -------------------------------------------------------------------------- */

export function monotoneTangents(xs: readonly number[], ys: readonly number[]): number[] {
  const n = xs.length;
  if (n === 0) return [];
  if (n === 1) return [0];
  const h: number[] = [];
  const d: number[] = [];
  for (let i = 0; i < n - 1; i += 1) {
    const dx = xs[i + 1] - xs[i] || 1;
    h.push(dx);
    d.push((ys[i + 1] - ys[i]) / dx);
  }
  const m = new Array<number>(n);
  m[0] = d[0];
  m[n - 1] = d[n - 2];
  for (let i = 1; i < n - 1; i += 1) {
    if (d[i - 1] * d[i] <= 0) {
      m[i] = 0;
    } else {
      const w1 = 2 * h[i] + h[i - 1];
      const w2 = h[i] + 2 * h[i - 1];
      m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i]);
    }
  }
  return m;
}

function hermite(y0: number, y1: number, m0: number, m1: number, h: number, t: number): number {
  const t2 = t * t;
  const t3 = t2 * t;
  return (
    (2 * t3 - 3 * t2 + 1) * y0 +
    (t3 - 2 * t2 + t) * h * m0 +
    (-2 * t3 + 3 * t2) * y1 +
    (t3 - t2) * h * m1
  );
}

/** The curve's y at any x between the first and last point. */
export function curveYAt(pointXs: readonly number[], pointYs: readonly number[], x: number): number {
  const n = pointXs.length;
  if (n === 0) return 0;
  if (n === 1) return pointYs[0];
  if (x <= pointXs[0]) return pointYs[0];
  if (x >= pointXs[n - 1]) return pointYs[n - 1];
  const tangents = monotoneTangents(pointXs, pointYs);
  let i = 0;
  while (i < n - 2 && x > pointXs[i + 1]) i += 1;
  const h = pointXs[i + 1] - pointXs[i] || 1;
  return hermite(pointYs[i], pointYs[i + 1], tangents[i], tangents[i + 1], h, (x - pointXs[i]) / h);
}

/** SVG path data through the points, as one monotone cubic. */
export function monotonePath(points: readonly Point[]): string {
  if (points.length === 0) return '';
  if (points.length === 1) return `M${points[0].x.toFixed(2)},${points[0].y.toFixed(2)}`;
  const xs = points.map((point) => point.x);
  const ys = points.map((point) => point.y);
  const tangents = monotoneTangents(xs, ys);
  let path = `M${xs[0].toFixed(2)},${ys[0].toFixed(2)}`;
  for (let i = 0; i < points.length - 1; i += 1) {
    const h = xs[i + 1] - xs[i];
    const c1 = ys[i] + (h / 3) * tangents[i];
    const c2 = ys[i + 1] - (h / 3) * tangents[i + 1];
    path += `C${(xs[i] + h / 3).toFixed(2)},${c1.toFixed(2)} ${(xs[i + 1] - h / 3).toFixed(2)},${c2.toFixed(2)} ${xs[i + 1].toFixed(2)},${ys[i + 1].toFixed(2)}`;
  }
  return path;
}

/** The area under the same curve, closed on the axis. */
export function areaPath(points: readonly Point[], baseline: number): string {
  if (points.length === 0) return '';
  const line = monotonePath(points);
  const first = points[0];
  const last = points[points.length - 1];
  return `${line}L${last.x.toFixed(2)},${baseline.toFixed(2)}L${first.x.toFixed(2)},${baseline.toFixed(2)}Z`;
}

/* --------------------------------------------------------------------------
   The morph. Everything is a function of `position` (0 bars, 1 line, 2 area)
   and of each mark's index, so a scrub holds any frame.
   -------------------------------------------------------------------------- */

export type MarkFrame = {
  index: number;
  x: number;
  y: number;
  /** The bar's top this frame, between the axis and the bead. */
  top: number;
  /** Bar half-width, already widened as the shape approaches the area. */
  barWidth: number;
  /** 1 when the bar is at full height, 0 when it has condensed away. */
  barHeight: number;
  /** Bead radius in px; 0 when there is no bead. */
  bead: number;
  /** False once the mark has fully condensed into the thread. */
  showBar: boolean;
  showBead: boolean;
};

export type MorphFrame = {
  position: number;
  marks: MarkFrame[];
  /** Thread draw, 0..1 left to right. */
  thread: number;
  /** Fill opacity for the area shape, 0..1. */
  fill: number;
  /** Vertical wash of the bars into the area. */
  wash: number;
};

const STAGGER = 0.16;
const easeInOut = (t: number) => (t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2);
/**
 * Progress for one mark. Marks change one after another, left to right: the
 * first mark starts first and therefore finishes first.
 */
function staggered(progress: number, index: number, count: number): number {
  const offset = count <= 1 ? 0 : (index / (count - 1)) * STAGGER;
  return easeInOut(Math.max(0, Math.min(1, (progress - offset) / (1 - STAGGER))));
}

export function morphFrame(
  points: readonly Point[],
  position: number,
  plotWidth: number,
  baseline = 0,
): MorphFrame {
  const clamped = Math.min(2, Math.max(0, Number.isFinite(position) ? position : 0));
  const count = points.length;
  const band = plotWidth / Math.max(1, count);
  const baseWidth = Math.min(28, Math.max(6, band * 0.58));

  const marks: MarkFrame[] = points.map((point, index) => {
    const toLine = staggered(Math.min(1, clamped), index, count); // bars -> line
    const toArea = staggered(Math.min(1, clamped - 1), index, count); // line -> area
    // The column starts at its value and retracts down to the axis as it
    // becomes a bead, so the top runs from the point to the baseline.
    const height = 1 - toLine;
    const top = point.y + (baseline - point.y) * toLine;
    const hop = toLine > 0.82 && toLine < 1 ? Math.sin(((toLine - 0.82) / 0.18) * Math.PI) * 2 : 0;
    const beads = 7 * toLine;
    return {
      index,
      x: point.x,
      y: point.y - hop,
      // Where the bar's top sits this frame: the point at rest, the axis once
      // the mark is a bead. The column is always drawn from here to the axis.
      top,
      barWidth: baseWidth * (1 + toArea * (band / baseWidth - 1)) * (1 - toLine * 0.55),
      barHeight: height,
      // Toward the area the beads settle back into the thread, which owns the line.
      bead: beads * (1 - toArea * 0.62),
      showBar: height > 0.02,
      showBead: beads > 0.3,
    };
  });

  // The thread is strung left to right and pulled back out to the right.
  const thread = staggered(Math.min(1, clamped), count - 1, count) * 0.55 + staggered(Math.min(1, clamped), 0, count) * 0.45;
  return {
    position: clamped,
    marks,
    thread: clamped < 0.02 ? 0 : Math.min(1, thread),
    fill: staggered(Math.min(1, clamped - 1), 0, 1),
    wash: staggered(Math.min(1, clamped - 1), 0, 1),
  };
}

/** Which label is readable when the axis has to thin out. */
export function visibleLabels(count: number, width: number, minGap = 44): number[] {
  if (count <= 0) return [];
  const step = Math.max(1, Math.ceil((count * minGap) / Math.max(1, width)));
  const keep: number[] = [];
  for (let index = count - 1; index >= 0; index -= step) keep.push(index);
  return keep.reverse();
}

/** Compact axis text: TZS millions, thousands, or the number itself. */
export function compact(value: number): string {
  const abs = Math.abs(value);
  if (abs >= 1_000_000) return `${(value / 1_000_000).toFixed(abs >= 10_000_000 ? 0 : 1)}M`;
  if (abs >= 1_000) return `${Math.round(value / 1_000)}K`;
  return String(Math.round(value));
}
