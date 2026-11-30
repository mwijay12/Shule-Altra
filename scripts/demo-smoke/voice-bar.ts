import assert from 'node:assert/strict';
import {
  BAYER_8,
  bayer,
  condenseAlpha,
  crest,
  crestWithRipples,
  fieldGeometry,
  snapCell,
  wordCells,
} from '../../src/components/ai/voice-bar/dither';

// The matrix is a permutation of 0..63, so every threshold is used once per tile.
assert.equal(BAYER_8.length, 64);
assert.deepEqual([...BAYER_8].sort((a, b) => a - b), Array.from({ length: 64 }, (_, i) => i));
const seen = new Set<string>();
for (let y = 0; y < 8; y += 1) for (let x = 0; x < 8; x += 1) seen.add(bayer(x, y).toFixed(4));
assert.equal(seen.size, 64, 'every cell in a tile has its own threshold');
assert.equal(bayer(8, 0), bayer(0, 0), 'the lattice tiles');
assert.equal(bayer(-1, -1), bayer(7, 7), 'negative indices wrap');

// Cells are a whole number of device pixels at 1x, 2x and 3x.
for (const dpr of [1, 1.5, 2, 3]) {
  for (const requested of [2, 2.5, 3, 4.4, 6, 99]) {
    const cell = snapCell(requested, dpr);
    const device = cell * dpr;
    assert.equal(Math.round(device), device, `cell ${cell} at dpr ${dpr} stays whole`);
    assert.ok(device >= 2 && device <= 6);
  }
}
const geometry = fieldGeometry(320, 48, 2, 2.5);
assert.equal(geometry.cellDevice, 5);
assert.equal(geometry.cols, 128);
assert.equal(geometry.bufferWidth, geometry.cols);
assert.equal(fieldGeometry(0, 0, 2).cols, 0, 'an unmeasured surface draws nothing');

// States are distinguishable, bounded and reachable.
for (const state of ['idle', 'muted', 'thinking', 'speaking', 'listening'] as const) {
  for (const t of [0, 0.7, 3.3]) {
    for (const u of [0, 0.5, 1]) {
      const value = crest(state, u, t);
      assert.ok(value >= 0 && value <= 1, `${state} crest in range`);
    }
  }
}
assert.equal(crest('idle', 0.5, 4), 0, 'idle paints nothing');
assert.ok(crest('listening', 0.4, 1.2) > 0.02, 'listening waves');
assert.ok(crest('muted', 0.4, 1.2) < 0.16, 'muting folds the wave into one dotted row');
assert.ok(crest('speaking', 0.5, 1.5) > crest('speaking', 0.02, 1.5), 'speaking is centre weighted');
const scannerPeak = Math.max(...Array.from({ length: 64 }, (_, i) => crest('thinking', i / 63, 2.2)));
assert.ok(scannerPeak > 0.8, 'the thinking scanner packs its cells where it works');

// Real bands drive the wave when there is a spectrum.
const spectrum = Array.from({ length: 8 }, (_, i) => (i === 3 ? 1 : 0));
assert.ok(
  crest('listening', 0.5, 0, spectrum) > crest('listening', 0, 0, spectrum),
  'the loud band raises the crest',
);
assert.ok(crestWithRipples(0.2, 0.5, [{ x: 0.2, born: 0 }], 0.45) >= 0.2);
assert.equal(crestWithRipples(0.2, 0.5, [], 1), 0.2, 'no ripples leaves the crest alone');
assert.equal(crestWithRipples(0.2, 0.5, [{ x: 0.2, born: 0 }], 4), 0.2, 'an old ripple is gone');

// Words condense left to right, hold, then dissolve over ~0.92s.
assert.equal(condenseAlpha(0, 0), 0);
assert.ok(condenseAlpha(0.2, 0) > 0.9);
assert.ok(condenseAlpha(0.75, 0) < condenseAlpha(0.6, 0), 'the landed word dissolves rather than blinking out');
assert.equal(condenseAlpha(1.2, 0), 0);
const cells = wordCells({ left: 8, top: 6, width: 40, height: 12 }, geometry, 32);
assert.ok(cells.length > 0 && cells.length <= 32, 'a word lands on a bounded number of cells');
assert.ok(cells.every((cell) => cell.x >= 0 && cell.x < geometry.cols && cell.y >= 0 && cell.y < geometry.rows));
assert.deepEqual(wordCells({ left: 0, top: 0, width: 0, height: 0 }, geometry), [], 'an unmeasured word draws nothing');

console.log('Voice bar lattice checks passed');
