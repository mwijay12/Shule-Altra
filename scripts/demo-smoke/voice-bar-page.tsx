/**
 * Renders the real AI screen with the voice bar in it, signed in as the demo
 * administrator, and asks one question through the bar the way a user would.
 * The local guide answer path needs no network, so this stays offline.
 */
import './dom';
import React, { act } from 'react';
import assert from 'node:assert/strict';
import { createRoot } from 'react-dom/client';
import { FirebaseProvider } from '@/firebase/provider';
import { initializeFirebase } from '@/firebase';
import { signInWithEmailAndPassword } from 'firebase/auth';
import AiToolsPage from '@/app/dashboard/ai-tools/page';

(globalThis as any).EventTarget = window.EventTarget;
const services = initializeFirebase();
const container = document.getElementById('root')!;
const root = createRoot(container);
const flush = async (ms = 200) => act(async () => { await new Promise((resolve) => setTimeout(resolve, ms)); });

function type(textarea: HTMLTextAreaElement, value: string) {
  const setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(textarea), 'value')?.set;
  setter?.call(textarea, value);
  textarea.dispatchEvent(new Event('input', { bubbles: true }));
}

async function main() {
  await act(async () => {
    await signInWithEmailAndPassword(services.auth as any, 'admin@shule.pro', 'demo2026');
  });
  await act(async () => {
    root.render(
      <FirebaseProvider
        firebaseApp={services.firebaseApp}
        auth={services.auth}
        firestore={services.firestore}
      >
        <AiToolsPage />
      </FirebaseProvider>,
    );
  });
  await flush(400);

  const text = () => container.textContent ?? '';
  assert.match(text(), /Shule Guide/, 'the screen still renders');
  const prompt = container.querySelector<HTMLTextAreaElement>('textarea');
  assert.ok(prompt, 'the composer is the voice bar, not a one-line input');
  assert.ok(
    container.querySelector('[aria-label="Start voice"]'),
    'the voice control is offered',
  );
  assert.equal(container.querySelectorAll('input[type="text"]').length, 0, 'no leftover text field');

  // Existing shortcuts still work: a suggested question asks immediately.
  const suggestion = Array.from(container.querySelectorAll('button')).find((button) =>
    (button.textContent ?? '').includes('How do I mark attendance?'),
  );
  assert.ok(suggestion, 'suggested questions are still offered');
  await act(async () => suggestion!.click());
  await flush(200);
  assert.match(text(), /You asked: How do I mark attendance\?/);
  assert.match(text(), /Open Attendance/, 'the local guide answer and its action render');
  assert.equal(
    container.querySelector<HTMLTextAreaElement>('textarea')!.value,
    '',
    'the prompt clears after a send',
  );

  // Typing a question and pressing Enter asks it too, without the network.
  await act(async () => type(container.querySelector<HTMLTextAreaElement>('textarea')!, 'fees'));
  await flush(80);
  await act(async () => {
    container
      .querySelector('textarea')!
      .dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }));
  });
  await flush(200);
  assert.match(text(), /You asked: fees/);
  assert.match(text(), /Open Finance/, 'fee questions still route to Finance');

  // The online toggle is unchanged and still opt-in.
  const toggle = container.querySelector<HTMLInputElement>('input[type="checkbox"]');
  assert.ok(toggle && !toggle.checked, 'online AI stays opt-in');

  console.log('AI screen voice bar checks passed');
}

main().then(
  () => process.exit(0),
  (error) => {
    console.error(error);
    process.exit(1);
  },
);
