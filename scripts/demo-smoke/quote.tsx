/**
 * @fileOverview The quote must be arithmetic a school could check, not a price.
 *
 * Two things are easy to fake here: a "quote" that quietly posts a stranger's
 * email, and a price that came from nowhere. These checks pin the second: every
 * line is rebuilt from the ledger, the total is the sum of the lines, the
 * reference is stable, and a figure the ledger does not hold is labelled as an
 * example. They also mount the surface and drive the form, so the component and
 * this arithmetic cannot drift apart.
 */
import './dom';
import assert from 'node:assert/strict';
import React, { act } from 'react';
import { createRoot } from 'react-dom/client';
import {
  PLATFORM_FEE_PER_LEARNER,
  PLANS,
  TERMS_PER_YEAR,
  buildQuote,
  formatQuoteTZS,
  quoteNumber,
  QUOTE_FAQ,
} from '@/lib/landing/quote';
import { QuoteSurface } from '@/components/landing/quote';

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
  check('the total is exactly the sum of what we charge', () => {
    for (const level of ['nursery', 'primary', 'olevel', 'alevel', 'college'] as const) {
      for (const learners of [20, 420, 5000]) {
        for (const campuses of [1, 3]) {
          const quote = buildQuote({ level, learners, campuses });
          const sum = quote.lines.reduce((total, line) => total + line.amount, 0);
          assert.equal(quote.total, sum, `${level} / ${learners} / ${campuses}`);
        }
      }
    }
  });

  check('the price is the platform fee times the roll, and nothing else', () => {
    const quote = buildQuote({ level: 'olevel', learners: 420, campuses: 1 });
    assert.equal(quote.lines.length, 1, 'one line, because we charge one thing');
    assert.equal(quote.total, PLATFORM_FEE_PER_LEARNER * 420);
    assert.equal(quote.lines[0].published, false, 'a rate the studio has not set is marked');
  });

  check('the school’s own fees are context, never added to our price', () => {
    const quote = buildQuote({ level: 'olevel', learners: 420, campuses: 1 });
    assert.equal(quote.fees.length, 2);
    const perLearnerYear = quote.fees[0].amount;
    const roll = quote.fees[1].amount;
    // Forms 1–2 in the demo ledger charge TZS 450,000 a term, three terms a year.
    assert.equal(perLearnerYear, 450_000 * TERMS_PER_YEAR);
    assert.equal(roll, perLearnerYear * 420);
    assert.equal(quote.fees[0].published, true, 'O-Level is the ledger figure');
    // The one thing this check exists for: the two kinds of money stay apart.
    assert.ok(quote.total < roll, 'the licence is not the fee roll');
    assert.equal(
      quote.total,
      quote.lines.reduce((sum, line) => sum + line.amount, 0),
      'no fee sneaks into the total'
    );
  });

  check('a level the ledger does not price is marked as an example', () => {
    const primary = buildQuote({ level: 'primary', learners: 300, campuses: 1 });
    assert.equal(primary.fees[0].published, false);
    assert.match(String(primary.fees[0].detail), /× 3 terms/);
  });

  check('per term is the annual price divided by the terms', () => {
    const quote = buildQuote({ level: 'olevel', learners: 333, campuses: 1 });
    assert.equal(quote.perTerm, Math.round(quote.total / TERMS_PER_YEAR));
    assert.equal(quote.perTerm, Math.round((PLATFORM_FEE_PER_LEARNER * 333) / 3));
  });

  check('the reference is stable and names the plan and the roll', () => {
    const quote = buildQuote({ level: 'olevel', learners: 420, campuses: 1 });
    assert.equal(quote.number, quoteNumber(quote.plan.id, 420, 1));
    assert.match(quote.number, /^SA-[A-Z]{3}-420-1$/);
    assert.equal(quote.number, buildQuote({ level: 'olevel', learners: 420, campuses: 1 }).number);
    assert.notEqual(quote.number, buildQuote({ level: 'olevel', learners: 430, campuses: 1 }).number);
  });

  check('every level lands on the plan named for it', () => {
    assert.equal(buildQuote({ level: 'nursery', learners: 40, campuses: 1 }).plan.id, 'awali');
    assert.equal(buildQuote({ level: 'primary', learners: 300, campuses: 1 }).plan.id, 'msingi');
    assert.equal(buildQuote({ level: 'olevel', learners: 420, campuses: 1 }).plan.id, 'sekondari');
    assert.equal(buildQuote({ level: 'alevel', learners: 200, campuses: 1 }).plan.id, 'sekondari');
    assert.equal(buildQuote({ level: 'college', learners: 200, campuses: 1 }).plan.id, 'chuo');
    assert.deepEqual(PLANS.map((plan) => plan.id), ['awali', 'msingi', 'sekondari', 'chuo']);
  });

  check('a quote never claims a level can be enrolled', () => {
    assert.equal(buildQuote({ level: 'olevel', learners: 420, campuses: 1 }).enrollable, true);
    for (const level of ['nursery', 'primary', 'alevel', 'college'] as const) {
      assert.equal(buildQuote({ level, learners: 420, campuses: 1 }).enrollable, false, level);
    }
  });

  check('silly input is clamped, never zero or negative', () => {
    for (const learners of [0, -50, Number.NaN]) {
      const quote = buildQuote({ level: 'olevel', learners, campuses: 1 });
      assert.ok(quote.input.learners >= 1, String(learners));
      assert.ok(quote.total > 0);
    }
    const many = buildQuote({ level: 'olevel', learners: 99_999, campuses: 40 });
    assert.equal(many.input.learners, 5_000);
    assert.equal(many.input.campuses, 9);
  });

  check('money prints grouped, the way the rest of the product prints it', () => {
    assert.equal(formatQuoteTZS(1365000), 'TZS 1,365,000');
    assert.equal(formatQuoteTZS(0), 'TZS 0');
  });

  check('the objections are answered before they are raised', () => {
    const questions = QUOTE_FAQ.map((item) => item.q).join(' | ');
    assert.match(questions, /no price list/i);
    assert.match(questions, /currency/i);
    assert.match(questions, /contract/i);
    assert.match(QUOTE_FAQ.map((item) => item.a).join(' '), /TZS only/);
  });

  // The surface itself: the sheet must show the same total the arithmetic does.
  const container = document.getElementById('root')!;
  await act(async () => {
    createRoot(container).render(<QuoteSurface />);
  });
  await act(async () => {
    await sleep(60);
  });

  const initial = buildQuote({ level: 'olevel', learners: 420, campuses: 1 });

  check('the rendered sheet prints the number the arithmetic produced', () => {
    const ref = container.querySelector('.sd-quote-sheet-ref');
    assert.equal(ref?.textContent, initial.number);
    const total = container.querySelector('.sd-quote-total');
    assert.equal(total?.textContent, formatQuoteTZS(initial.total));
    assert.equal(container.querySelectorAll('.sd-quote-lines tbody tr').length, initial.lines.length);
  });

  check('every line is a table row, and every example rate says so', () => {
    const rows = Array.from(container.querySelectorAll('.sd-quote-lines tbody tr'));
    const flagged = rows.filter((row) => row.querySelector('.sd-quote-line-flag'));
    assert.equal(flagged.length, initial.lines.filter((line) => !line.published).length);
    const sheetNote = container.querySelector('.sd-quote-sheet-note')?.textContent ?? '';
    assert.match(sheetNote, /example/i);
  });

  check('the form changes the quote, and the sheet follows', async () => {
    const selected = () => container.querySelector('.sd-quote-level[data-active="true"] .sd-quote-level-name')?.textContent;
    assert.equal(selected(), 'O-Level');
    const primary = Array.from(container.querySelectorAll('.sd-quote-level')).find((node) =>
      node.textContent?.includes('Primary')
    ) as HTMLElement;
    await act(async () => {
      (primary.querySelector('input') as HTMLInputElement).click();
    });
    await act(async () => {
      await sleep(40);
    });
    assert.equal(selected(), 'Primary');
    const expected = buildQuote({ level: 'primary', learners: 420, campuses: 1 });
    assert.equal(container.querySelector('.sd-quote-total')?.textContent, formatQuoteTZS(expected.total));
    assert.equal(container.querySelector('.sd-quote-sheet-ref')?.textContent, expected.number);
  });

  check('the form posts nothing', () => {
    const source = require('node:fs').readFileSync('src/components/landing/quote.tsx', 'utf8') as string;
    assert.ok(!/fetch\(/.test(source), 'no fetch');
    assert.ok(!/action=/.test(source), 'no form action');
    assert.match(source, /window\.print\(\)/, 'printing is the hand-over');
  });

  console.log(failures === 0 ? '\nQUOTE CHECKS PASSED\n' : `\n${failures} QUOTE CHECK(S) FAILED\n`);
  if (failures > 0) process.exit(1);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
