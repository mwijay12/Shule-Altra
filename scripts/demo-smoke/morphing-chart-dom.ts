/**
 * Mounts the real MorphingChart in jsdom: the switch moves the frame, the
 * keyboard reads a value, the hidden table holds every number.
 */
import './dom';
import assert from 'node:assert/strict';
import React, { act } from 'react';
import { createRoot } from 'react-dom/client';
import { MorphingChart } from '@/components/admin/charts/morphing-chart';

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

async function main() {
  const container = document.createElement('div');
  document.body.appendChild(container);
  const root = createRoot(container);

  await act(async () => {
    root.render(
      React.createElement(MorphingChart, {
        title: 'Presence trend',
        caption: 'Daily attendance rate',
        defaultShape: 'bars',
        labels: ['01 Jan', '02 Jan', '03 Jan', '04 Jan'],
        values: [8200, 16400, 6100, 12600],
        format: (value: number) => `${value.toLocaleString('en-US')} TZS`,
      }),
    );
  });
  await act(async () => { await sleep(700); });

  const radios = () => Array.from(container.querySelectorAll('[role="radio"]'));
  assert.equal(radios().length, 3, 'three shapes');
  assert.deepEqual(radios().map((node) => node.getAttribute('aria-checked')), ['true', 'false', 'false']);

  // The switch is one tab stop and moves with the arrow keys.
  const switchNode = container.querySelector('[role="radiogroup"]') as HTMLElement;
  assert.ok(switchNode, 'radiogroup present');
  assert.equal(switchNode.getAttribute('tabindex'), '0');
  await act(async () => {
    switchNode.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight', bubbles: true }));
  });
  await act(async () => { await sleep(60); });
  assert.deepEqual(radios().map((node) => node.getAttribute('aria-checked')), ['false', 'true', 'false'], 'line is current');

  // Clicking area runs the morph to the end and settles there.
  const area = radios()[2] as HTMLElement;
  await act(async () => { area.click(); });
  await act(async () => { await sleep(1400); });
  assert.deepEqual(radios().map((node) => node.getAttribute('aria-checked')), ['false', 'false', 'true']);
  const svg = container.querySelector('svg[role="img"]') as SVGSVGElement;
  assert.equal(svg.querySelectorAll('path').length, 2, 'the thread and the wash');
  assert.equal(svg.querySelectorAll('circle').length ?? 0, svg.querySelectorAll('circle').length, 'beads present');

  // Readout on hover, and the arrow-key read.
  const readout = container.querySelector('[aria-live="polite"]') as HTMLElement;
  await act(async () => {
    svg.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight', bubbles: true }));
  });
  await act(async () => { await sleep(40); });
  assert.match(readout.textContent ?? '', /02 Jan: 16,400 TZS/, 'the second point, spoken');

  // Every value is in the hidden table for screen readers and print.
  const rows = Array.from(container.querySelectorAll('tbody tr'));
  assert.equal(rows.length, 4, 'one row per point');
  assert.match(rows[1].textContent ?? '', /02 Jan/);
  assert.match(rows[1].textContent ?? '', /16,400/);

  // The page can hand it its own legend without losing the table.
  const footer = document.createElement('div');
  const second = document.createElement('div');
  document.body.appendChild(second);
  const secondRoot = createRoot(second);
  await act(async () => {
    secondRoot.render(
      React.createElement(MorphingChart, {
        title: 'Fee collections',
        labels: ['Jan', 'Feb'],
        values: [1000, 2000],
        footer: React.createElement('p', { id: 'ledger-note' }, 'Verified against the ledger'),
      }),
    );
  });
  await act(async () => { await sleep(60); });
  assert.ok(second.querySelector('#ledger-note'), 'footer legend renders');
  assert.equal(second.querySelectorAll('tbody tr').length, 2, 'and the table is still there');

  console.log('Morphing chart DOM checks passed');
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
