/**
 * @fileOverview The hero foot and the closing hand-over must be honest.
 *
 * Two small promises are easy to break in a redesign: the instruction at the
 * foot of the hero has to point at something that exists, and the page has to
 * say out loud that the school it is showing is invented. The closing line has
 * the same duty: it must send the visitor to the credentials the demo actually
 * prints, not claim there are none.
 *
 * This suite mounts the real hero, so it also proves the component still runs
 * without the Firebase provider behind it (the hero reads local defaults).
 */
import './dom';
import assert from 'node:assert/strict';
import React, { act } from 'react';
import { createRoot } from 'react-dom/client';
import { Hero } from '@/components/landing/hero';
import { readFileSync } from 'node:fs';
import { DEMO_EMAIL, DEMO_PASSWORD } from '@/lib/demo/account';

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
  await act(async () => {
    createRoot(container).render(<Hero ready />);
  });
  await act(async () => {
    await sleep(60);
  });

  const cue = container.querySelector('.sd-hero-base .sd-cue') as HTMLAnchorElement | null;

  check('the foot of the hero carries one instruction', () => {
    assert.ok(cue, 'a cue at the foot of the hero');
    assert.equal(cue!.textContent?.trim(), 'Follow the day');
  });

  check('the instruction points at a section on the page', () => {
    const href = cue!.getAttribute('href');
    assert.equal(href, '#day', 'the day story, not the decorative marquee');
    // The anchor has to resolve on the real landing page, or the cue is a lie.
    const page = readFileSync('src/app/page.tsx', 'utf8');
    assert.match(page, /id="day"/, 'the day section keeps its id');
  });

  check('the same line says the school is a sample', () => {
    const note = container.querySelector('.sd-hero-base .sd-hero-note');
    assert.ok(note, 'a note beside the cue');
    const text = String(note!.textContent ?? '');
    assert.match(text, /Sample school, fictional pupils/, 'the disclaimer is not optional');
  });

  check('the hero still offers both ways in', () => {
    const actions = container.querySelectorAll('.sd-hero-actions a');
    assert.equal(actions.length, 2, 'the demo and the timetable');
    assert.match(String(actions[0].textContent), /demo/i);
    assert.equal(actions[1].getAttribute('href'), '#timetable');
    assert.equal(actions[1].getAttribute('class'), 'sd-ghost');
  });

  check('the closing line sends the visitor to the credentials it prints', () => {
    const page = readFileSync('src/app/page.tsx', 'utf8');
    assert.match(page, /Demo credentials · \{DEMO_EMAIL\} · \{DEMO_PASSWORD\}/);
    assert.match(page, /invented data, no sign-up/);
    // The credentials themselves are still printed, from the one config file.
    assert.match(page, /\{DEMO_EMAIL\} · \{DEMO_PASSWORD\}/);
    assert.ok(DEMO_EMAIL.includes('@'));
    assert.ok(DEMO_PASSWORD.length >= 6);
  });

  check('the new sections sit in the same box as the rest of the page', () => {
    const css = readFileSync('src/app/globals.css', 'utf8');
    // Line-anchored: the print sheet also mentions these selectors, nested.
    for (const selector of ['\n.sd-coverage {', '\n.sd-quote {']) {
      const start = css.indexOf(selector);
      assert.ok(start > -1, `${selector} is declared`);
      const block = css.slice(start, css.indexOf('}', start));
      assert.match(block, /max-width: 1520px/, `${selector} joins the page grid`);
      assert.match(block, /padding:[^;]*var\(--gutter\)/, `${selector} keeps the page gutter`);
      assert.match(block, /margin-inline: auto/, `${selector} is centred`);
    }
  });

  check('anchors for the new sections exist once', () => {
    const page = readFileSync('src/app/page.tsx', 'utf8');
    assert.match(page, /<CoverageMatrix \/>/, 'the scope table is mounted');
    assert.match(page, /<QuoteSurface \/>/, 'the quote is mounted');
    const links = readFileSync('src/components/landing/links.ts', 'utf8');
    for (const href of ['#coverage', '#quote']) {
      assert.ok(links.includes(`"${href}"`), `${href} is in the nav`);
    }
  });

  console.log(failures === 0 ? '\nLANDING CLOSE CHECKS PASSED\n' : `\n${failures} LANDING CLOSE CHECK(S) FAILED\n`);
  if (failures > 0) process.exit(1);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
