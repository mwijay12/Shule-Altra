/**
 * @fileOverview The period sheet must print documents that open.
 *
 * The timetable used to point at photographs, so nothing in it could be wrong.
 * Now every row names the paper its module produces and links to the file, which
 * means two new ways to lie: a document that does not exist, and a document
 * behind a role gate that a signed-out visitor reads as broken.
 *
 * These checks mount the real schedule, read every document link, and then ask
 * the registry (and the files on disk) whether the promise holds.
 */
import './dom';
import assert from 'node:assert/strict';
import React, { act } from 'react';
import { createRoot } from 'react-dom/client';
import { existsSync } from 'node:fs';
import { Timetable } from '@/components/landing/timetable';
import { DOCUMENT_BY_SLUG } from '@/lib/documents/registry';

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
    createRoot(container).render(<Timetable />);
  });
  await act(async () => {
    await sleep(80);
  });

  const rows = Array.from(container.querySelectorAll('.sd-row'));

  check('the sheet still has six periods', () => {
    assert.equal(rows.length, 6);
  });

  check('every period names the document it prints', () => {
    for (const row of rows) {
      const name = row.querySelector('.sd-row-doc-name')?.textContent?.trim();
      assert.ok(name && name.length > 3, row.textContent?.slice(0, 40));
    }
  });

  check('every document link resolves to a file that exists, or to a page', () => {
    const links = Array.from(container.querySelectorAll('.sd-row-doc-open')) as HTMLAnchorElement[];
    assert.equal(links.length, 6, 'one document link per period');
    for (const link of links) {
      const href = link.getAttribute('href')!;
      assert.ok(href.length > 1, 'no empty href');
      if (href.startsWith('/printables/')) {
        const slug = href.replace('/printables/', '');
        assert.ok(DOCUMENT_BY_SLUG.get(slug), `${href} is not in the document registry`);
        assert.ok(
          existsSync(`private/printables/${slug}`),
          `${href} has no file behind it, so the gate would 404`
        );
      } else {
        // A page rather than a document: it must be a real route in the app.
        const route = href.replace(/^\//, '');
        assert.ok(
          existsSync(`src/app/${route}/page.tsx`),
          `${href} points at no page in src/app`
        );
      }
    }
  });

  check('a period link and its document link are separate destinations', () => {
    for (const row of rows) {
      const module = row.querySelector('.sd-row-link') as HTMLAnchorElement;
      const doc = row.querySelector('.sd-row-doc-open') as HTMLAnchorElement;
      assert.ok(module.getAttribute('href')?.startsWith('/dashboard/'), 'the module link works');
      assert.notEqual(module.getAttribute('href'), doc.getAttribute('href'));
      assert.equal(doc.getAttribute('target'), '_blank', 'the paper opens beside the page');
    }
  });

  check('the row is no longer a link wrapped around a link', () => {
    for (const row of rows) {
      assert.equal(row.tagName, 'DIV', 'a link inside a link is not valid HTML');
      assert.equal(row.querySelectorAll('a a').length, 0);
    }
  });

  check('every period draws its paper, and the drawings differ', () => {
    const stacks = Array.from(container.querySelectorAll('.sd-row-stack'));
    assert.equal(stacks.length, 6);
    const kinds = new Set<string>();
    for (const stack of Array.from(stacks)) {
      const minis = stack.querySelectorAll('.sd-sheet-mini');
      assert.equal(minis.length, 2, 'a stack of two pages');
      kinds.add(minis[0].getAttribute('data-kind') ?? '');
    }
    assert.equal(kinds.size, 6, 'six periods, six different documents');
  });

  check('the drawing is decoration, not content a reader has to parse', () => {
    for (const node of Array.from(container.querySelectorAll('.sd-sheet-mini, .sd-row-stack'))) {
      assert.equal(node.getAttribute('aria-hidden'), 'true');
    }
  });

  check('the header counts the periods and names the one in view', () => {
    const count = container.querySelector('.sd-sheet-count');
    const title = container.querySelector('.sd-sheet-title');
    assert.match(String(count?.textContent), /01/, 'starts on the first period');
    assert.match(String(count?.textContent), /06/, 'and knows there are six');
    assert.ok(String(title?.textContent).length > 4, 'a document is named at the head');
    const rule = container.querySelector('.sd-sheet-rule i') as HTMLElement;
    assert.ok(rule?.style.transform.startsWith('scaleX('), 'the rule is driven by scroll');
  });

  console.log(
    failures === 0 ? '\nPERIOD SHEET CHECKS PASSED\n' : `\n${failures} PERIOD SHEET CHECK(S) FAILED\n`
  );
  if (failures > 0) process.exit(1);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
