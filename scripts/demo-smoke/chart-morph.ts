import assert from 'node:assert/strict';
import { writeFileSync, mkdirSync } from 'node:fs';
import { deflateSync } from 'node:zlib';
import {
  DEFAULT_PLOT,
  areaPath,
  compact,
  curveYAt,
  layoutPoints,
  monotonePath,
  monotoneTangents,
  morphFrame,
  nearestShape,
  niceMax,
  plotExtent,
  shapePosition,
  visibleLabels,
} from '../../src/components/admin/charts/chart-geometry';

/* ------------------------------------------------------------- the maths */
assert.equal(shapePosition('bars'), 0);
assert.equal(shapePosition('area'), 2);
assert.equal(nearestShape(0.2), 'bars');
assert.equal(nearestShape(0.9), 'line');
assert.equal(nearestShape(1.9), 'area');
assert.equal(nearestShape(1.4, 2), 'area', 'a flick carries past the halfway point');

const values = [6100, 5800, 7400, 9200, 11800, 14900, 17600, 16900, 12100, 9400, 7300, 8900];
assert.equal(niceMax(values), 20000);
assert.equal(niceMax([1, 2]), 2);
assert.equal(niceMax([0, 0]), 1, 'an empty series still has a scale');
assert.equal(compact(1_250_000), '1.3M');
assert.equal(compact(12_400_000), '12M');
assert.equal(compact(6100), '6K');
assert.equal(compact(42), '42');

const plot = { ...DEFAULT_PLOT, width: 640, height: 232 };
const points = layoutPoints(values, plot);
const extent = plotExtent(plot);
assert.equal(points.length, values.length);
assert.ok(points.every((point) => point.x >= extent.left && point.x <= extent.right));
assert.ok(points.every((point) => point.y >= extent.top && point.y <= extent.bottom));
assert.equal(points[6].value, 17600);
assert.ok(points[6].y < points[0].y, 'June is higher than January');

// A monotone cubic never overshoots between two values.
const xs = [0, 10, 20, 30];
const ys = [100, 50, 50, 10];
const tangents = monotoneTangents(xs, ys);
assert.equal(tangents[1], 0, 'a flat stretch is flat');
assert.equal(tangents[2], 0);
for (let x = 0; x <= 30; x += 0.5) {
  const y = curveYAt(xs, ys, x);
  assert.ok(y >= 9.999 && y <= 100.001, `no overshoot at x=${x}: ${y}`);
}
for (const point of points) assert.ok(Math.abs(curveYAt(points.map((p) => p.x), points.map((p) => p.y), point.x) - point.y) < 0.001, 'the bead rides the line');

const line = monotonePath(points);
assert.match(line, /^M[\d.-]+,[\d.-]+C/);
assert.equal((line.match(/C/g) ?? []).length, points.length - 1, 'one cubic per gap');
const closed = areaPath(points, extent.bottom);
assert.match(closed, /Z$/, 'the area closes');
assert.ok(closed.endsWith(`L${points[0].x.toFixed(2)},${extent.bottom.toFixed(2)}Z`), 'the area closes on the axis');
assert.equal(closed.split('L').length, 3, 'the area is the curve plus two closing lines');

/* --------------------------------------------------------- the morph frames */
const bars = morphFrame(points, 0, extent.right - extent.left);
assert.ok(bars.marks.every((mark) => mark.showBar && mark.barHeight === 1));
assert.equal(bars.thread, 0, 'no thread at bars');
assert.equal(bars.fill, 0);
assert.equal(bars.marks.some((mark) => mark.showBead), false, 'no beads at bars');

const lineFrame = morphFrame(points, 1, extent.right - extent.left);
assert.equal(lineFrame.thread, 1, 'the thread is fully strung at line');
assert.ok(lineFrame.marks.every((mark) => !mark.showBar), 'every bar has condensed');
assert.ok(lineFrame.marks.every((mark) => mark.bead > 0), 'every mark is a bead');
assert.equal(lineFrame.fill, 0);

const areaFrame = morphFrame(points, 2, extent.right - extent.left);
assert.equal(areaFrame.fill, 1, 'the fill is poured at area');
assert.ok(areaFrame.marks.every((mark) => mark.bead < lineFrame.marks[0].bead), 'the beads shrink into the thread');

// Mid-morph: the bars are partway up and the beads partway out, and the marks
// change one after another, not all at once.
const middle = morphFrame(points, 0.5, extent.right - extent.left);
assert.ok(middle.marks[0].barHeight < 1 && middle.marks[0].barHeight > 0);
const spread = middle.marks.map((mark) => mark.bead);
assert.ok(Math.max(...spread) > Math.min(...spread), 'the morph is staggered across the marks');

// A scrub holds its frame: the same position gives the same marks.
assert.deepEqual(
  morphFrame(points, 1.37, 600).marks.map((mark) => mark.bead),
  morphFrame(points, 1.37, 600).marks.map((mark) => mark.bead),
);

/* ------------------------------------------------------------- label thinning */
assert.deepEqual(visibleLabels(12, 600), Array.from({ length: 12 }, (_, i) => i));
const thin = visibleLabels(24, 300);
assert.ok(thin.length < 24 && thin[thin.length - 1] === 23, 'labels thin from the latest');

/* ---------------------------------------------------------------- a picture */
const OUT = 'scripts/demo-smoke/out/morphing-chart';
mkdirSync(OUT, { recursive: true });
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

/** Rasterises the marks the way the SVG paints them, for a visual check. */
function render(position: number, name: string) {
  const frame = morphFrame(points, position, extent.right - extent.left, extent.bottom);
  const scale = 2;
  const w = plot.width * scale;
  const h = plot.height * scale;
  const px = new Uint8Array(w * h * 3).fill(255);
  const put = (x: number, y: number, rgb: [number, number, number]) => {
    const xi = Math.round(x * scale);
    const yi = Math.round(y * scale);
    if (xi < 0 || yi < 0 || xi >= w || yi >= h) return;
    const offset = (yi * w + xi) * 3;
    px[offset] = rgb[0];
    px[offset + 1] = rgb[1];
    px[offset + 2] = rgb[2];
  };
  const ink: [number, number, number] = [31, 91, 166];
  // grid
  for (const fraction of [0, 0.5, 1]) {
    const y = extent.top + (extent.bottom - extent.top) * fraction;
    for (let x = extent.left; x <= extent.right; x += 1) put(x, y, [214, 222, 233]);
  }
  // bars: hairline rows from the axis up to the mark's top this frame
  for (const mark of frame.marks) {
    if (!mark.showBar) continue;
    const top = mark.top;
    for (let y = extent.bottom; y > top; y -= 3) {
      for (let x = mark.x - mark.barWidth / 2; x <= mark.x + mark.barWidth / 2; x += 0.5) put(x, y, ink);
    }
  }
  // fill: the same vertical wash the SVG uses, 22% at the top easing to 3% at the axis
  if (frame.fill > 0) {
    const washBase: [number, number, number] = [26, 88, 186];
    for (let x = points[0].x; x <= points[points.length - 1].x; x += 0.5) {
      const y = curveYAt(points.map((p) => p.x), points.map((p) => p.y), x);
      if (x > points[0].x + (points[points.length - 1].x - points[0].x) * frame.fill) break;
      for (let yy = y; yy < extent.bottom; yy += 1) {
        const along = (yy - extent.top) / Math.max(1, extent.bottom - extent.top);
        const alpha = (0.22 + (0.03 - 0.22) * along) * frame.fill;
        put(x, yy, [
          Math.round(255 + (washBase[0] - 255) * alpha),
          Math.round(255 + (washBase[1] - 255) * alpha),
          Math.round(255 + (washBase[2] - 255) * alpha),
        ]);
      }
    }
  }
  // thread
  if (frame.thread > 0) {
    for (let x = points[0].x; x <= points[points.length - 1].x; x += 0.25) {
      if (x > points[0].x + (points[points.length - 1].x - points[0].x) * frame.thread) break;
      const y = curveYAt(points.map((p) => p.x), points.map((p) => p.y), x);
      for (let d = -1; d <= 1; d += 1) put(x, y + d, ink);
    }
  }
  // beads
  for (const mark of frame.marks) {
    if (!mark.showBead) continue;
    for (let a = 0; a < 360; a += 4) {
      for (let r = Math.max(0, mark.bead - 1.2); r <= mark.bead; r += 0.4) {
        put(mark.x + Math.cos((a * Math.PI) / 180) * r, mark.y + Math.sin((a * Math.PI) / 180) * r, ink);
      }
    }
  }

  const raw = Buffer.alloc((w * 3 + 1) * h);
  let cursor = 0;
  for (let y = 0; y < h; y += 1) {
    raw[cursor++] = 0;
    for (let x = 0; x < w; x += 1) {
      const offset = (y * w + x) * 3;
      raw[cursor++] = px[offset];
      raw[cursor++] = px[offset + 1];
      raw[cursor++] = px[offset + 2];
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(w, 0);
  header.writeUInt32BE(h, 4);
  header[8] = 8;
  header[9] = 2;
  writeFileSync(
    `${OUT}/${name}.png`,
    Buffer.concat([
      Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
      chunk('IHDR', header),
      chunk('IDAT', deflateSync(raw)),
      chunk('IEND', Buffer.alloc(0)),
    ]),
  );
}

render(0, 'shape-bars');
render(0.5, 'shape-bars-to-line');
render(1, 'shape-line');
render(1.5, 'shape-line-to-area');
render(2, 'shape-area');

console.log('Morphing chart checks passed');
