/**
 * @fileOverview The day beats must show a document, not a claim.
 *
 * Each beat of the landing story carries the artefact it produces. These checks
 * read the rendered tree so the contract survives a redesign: an artefact per
 * beat, a sample-data note on every one, real table semantics, and no numbers
 * that a reader has to take on trust.
 */
import './dom';
import assert from 'node:assert/strict';
import React, { act } from 'react';
import { createRoot } from 'react-dom/client';
import { DayStory } from '@/components/landing/day-story';
import { DayArtefactsBundle } from './day-artefacts-harness';

let failures = 0;
function check(label: string, run: () => void) {
  try {
    run();
    console.log(`OK   ${label}`);
  } catch (error: any) {
    failures += 1;
    console.log(`FAIL ${label}: ${String(error?.message).slice(0, 900)}`);
  }
}

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

async function main() {
  const container = document.getElementById('root')!;
  const root = createRoot(container);
  await act(async () => {
    root.render(
      <DayStory />,
    );
  });
  await act(async () => {
    await sleep(80);
  });

  const beats = Array.from(container.querySelectorAll('.sd-step'));
  check('the story still has its beats', () => {
    assert.equal(beats.length, 3);
  });

  check('every beat carries an artefact, not a row of pills', () => {
    for (const beat of beats) {
      assert.equal(beat.querySelectorAll('.sd-artefact').length, 1, beat.textContent?.slice(0, 40));
      assert.equal(beat.querySelectorAll('.sd-step-detail').length, 0, 'the pill row must be gone');
    }
  });

  check('every artefact says its data is a sample', () => {
    const notes = Array.from(container.querySelectorAll('.sd-artefact-note')).map((n) => n.textContent);
    assert.equal(notes.length, 3);
    for (const note of notes) {
      assert.match(String(note), /Sample data/i, 'an illustration must not read as a record');
    }
  });

  check('the register is a real table with a header and a caption', () => {
    const table = container.querySelector('.sd-artefact-table') as HTMLTableElement;
    assert.ok(table, 'register table present');
    assert.ok(table.querySelector('caption'), 'tables get captions');
    assert.ok(table.querySelectorAll('thead th').length >= 2);
    assert.ok(table.querySelectorAll('tbody tr').length >= 4);
  });

  check('marks add up to the division they claim', () => {
    const table = container.querySelector('.sd-artefact-marks') as HTMLTableElement;
    assert.ok(table, 'marks table present');
    const rows = Array.from(table.querySelectorAll('tbody tr'));
    const points = rows.reduce((sum, row) => {
      const cells = row.querySelectorAll('td');
      return sum + Number(cells[cells.length - 1]?.textContent ?? 0);
    }, 0);
    const foot = table.querySelector('tfoot')?.textContent ?? '';
    assert.equal(points, 11, 'seven subjects, eleven points');
    assert.match(foot, /Division I/, 'the footer names the division');
    assert.match(foot, new RegExp(String(points)), 'and prints the same total');
  });

  check('the receipt balances to zero', () => {
    const rows = Array.from(container.querySelectorAll('.sd-artefact-rows > div'));
    const balance = rows.find((row) => row.querySelector('dt')?.textContent === 'Balance');
    assert.ok(balance, 'a balance row');
    assert.match(balance!.textContent ?? '', /TZS 0/);
    assert.equal(rows.filter((row) => /Paid by|Paid/.test(row.textContent ?? '')).length, 1);
  });

  check('hidden art is marked aria-hidden so it is not announced twice', () => {
    for (const frame of Array.from(container.querySelectorAll('.sd-story-frame'))) {
      const hidden = frame.getAttribute('aria-hidden');
      assert.ok(hidden === 'true' || hidden === 'false');
    }
  });

  // The harness proves the same components mount on their own, for a page that
  // wants one of them without the story.
  const second = document.createElement('div');
  document.body.appendChild(second);
  await act(async () => {
    createRoot(second).render(<DayArtefactsBundle />);
  });
  await act(async () => {
    await sleep(40);
  });
  check('each artefact is usable on its own', () => {
    assert.equal(second.querySelectorAll('.sd-artefact').length, 3);
    assert.equal(second.querySelectorAll('.sd-artefact-note').length, 3);
  });

  console.log(failures === 0 ? '\nDAY ARTEFACT CHECKS PASSED\n' : `\n${failures} DAY ARTEFACT CHECK(S) FAILED\n`);
  if (failures > 0) process.exit(1);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
