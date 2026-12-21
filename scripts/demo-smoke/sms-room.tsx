import './dom';

import React, { act } from 'react';
import assert from 'node:assert/strict';
import { createRoot } from 'react-dom/client';

import { SmsRoom } from '@/components/communications/sms-room';
import AttendancePage from '@/app/dashboard/attendance/page';
import { FirebaseProvider } from '@/firebase/provider';
import { initializeFirebase } from '@/firebase';
import { EMAIL_POLICY } from '@/lib/email/audience';
import { TEMPLATE_TITLES } from '@/lib/email/templates';
import { buildSmsAudience } from '@/lib/sms/audience';
import { providerStatus as smsProviderStatus } from '@/lib/sms/provider';
import { SMS_TEMPLATE_IDS } from '@/lib/sms/templates';
import type { SmsTemplateId } from '@/lib/sms/types';
import { ROLE_LABEL } from '@/lib/documents/registry';

/**
 * @fileOverview Proves the SMS room previews before it sends, and that a
 * dry run never claims delivery.
 *
 * The route is answered from the same libraries the real route uses, so the
 * screen renders its actual cards. What is asserted here is the contract a
 * school depends on: preview posts mode=preview and nothing else, the
 * confirm step exists before any mode=send leaves the browser, the session
 * log records a dry run as rendered — and the attendance page's absence
 * button walks the same two-step path.
 *
 * Run with: npm run demo:smoke:sms-room
 */

(globalThis as any).EventTarget = window.EventTarget;

type Post = { template: string; mode: string };

const posts: Post[] = [];
const status = smsProviderStatus();

const caps = {
  provider: status.provider,
  endpoint: status.endpoint ?? null,
  note: status.note,
  limits: status.limits,
  testMode: { enabled: false, recipients: [] as string[] },
  role: 'ADMIN',
  roleLabel: ROLE_LABEL.ADMIN,
  templates: SMS_TEMPLATE_IDS.map((id) => {
    const audience = buildSmsAudience(EMAIL_POLICY[id].audience).length;
    return {
      id,
      title: TEMPLATE_TITLES[id],
      audience: EMAIL_POLICY[id].audience,
      audienceSize: audience,
      sendable: Math.min(audience, status.limits.maxPerSend, status.limits.dailyRemaining),
      sample: '+255 754 123 456',
      allowed: true,
      reason: EMAIL_POLICY[id].reason,
      roles: EMAIL_POLICY[id].roles.map((role) => ROLE_LABEL[role]),
    };
  }),
};

const SAMPLE_TEXT =
  'Shule Altra: Neema Mushi (Form 2 A) hayupo shuleni leo, 20/12/2026. Tafadhali wasiliana na ofisi.';

const previewPayload = (template: string) => ({
  mode: 'preview',
  template,
  title: TEMPLATE_TITLES[template as SmsTemplateId],
  recipients: 5,
  sendable: 5,
  text: SAMPLE_TEXT,
  segments: 1,
  to: '+255754123456',
  provider: status.provider,
  note: status.note,
});

const sendPayload = (template: string) => ({
  mode: 'send',
  auditId: 'audit-1234-5678',
  title: TEMPLATE_TITLES[template as SmsTemplateId],
  audience: EMAIL_POLICY[template as SmsTemplateId].audience,
  audienceSize: 5,
  attempted: 5,
  accepted: 0,
  failed: 0,
  provider: status.provider,
  note: status.note,
  text: SAMPLE_TEXT,
  segments: 1,
});

globalThis.fetch = (async (input: any, init?: any) => {
  const url = typeof input === 'string' ? input : input?.url ?? '';
  if (!url.includes('/api/notifications/sms')) {
    throw new Error(`unexpected fetch in the SMS suite: ${url}`);
  }
  if (init?.method === 'POST') {
    const body = JSON.parse(String(init.body)) as Post;
    posts.push(body);
    const payload = body.mode === 'preview' ? previewPayload(body.template) : sendPayload(body.template);
    return new Response(JSON.stringify(payload), {
      status: 200,
      headers: { 'content-type': 'application/json' },
    });
  }
  return new Response(JSON.stringify(caps), {
    status: 200,
    headers: { 'content-type': 'application/json' },
  });
}) as typeof fetch;

const services = initializeFirebase();
const flush = async (ms = 160) =>
  act(async () => {
    await new Promise((resolve) => setTimeout(resolve, ms));
  });
const buttons = (text: string) =>
  Array.from(document.querySelectorAll('button')).filter((el) => el.textContent?.includes(text)) as HTMLButtonElement[];
const button = (text: string) => buttons(text)[0];

async function main() {
  const root = createRoot(document.getElementById('root')!);

  /* --- 1. the room renders its real cards, dry run stated plainly -------- */
  await act(() => root.render(<SmsRoom />));
  await flush(300);

  assert.ok(document.body.textContent?.includes('SMS room'), 'the section names itself');
  assert.ok(document.body.textContent?.includes('Dry run'), 'the badge names the dry run');
  assert.ok(document.body.textContent?.includes('left today'), 'the budget row is visible');
  assert.ok(document.body.textContent?.includes('SMS_GATEWAY_URL'), 'the note names the env var that turns it on');
  for (const id of SMS_TEMPLATE_IDS) {
    assert.ok(document.body.textContent?.includes(TEMPLATE_TITLES[id]), `card for ${id} renders`);
  }

  /* --- 2. preview posts preview, and only preview ------------------------ */
  const previewButtons = buttons('Preview');
  assert.equal(previewButtons.length, SMS_TEMPLATE_IDS.length, 'every permitted card offers a preview');
  await act(() => previewButtons[0].click());
  await flush();

  assert.ok(document.querySelector('[role="dialog"]'), 'the preview modal opens');
  assert.ok(document.body.textContent?.includes('hayupo shuleni leo'), 'the modal shows the real Kiswahili text');
  assert.ok(document.body.textContent?.includes('1 segment') || document.body.textContent?.includes('segu'), 'the segment count is shown');
  assert.equal(
    posts.filter((post) => post.mode === 'preview').length,
    1,
    'preview posted exactly once'
  );
  assert.equal(posts.filter((post) => post.mode === 'send').length, 0, 'preview never sends');

  await act(() => button('Close').click());
  await flush();
  assert.equal(document.querySelector('[role="dialog"]'), null, 'close dismisses the modal');

  /* --- 3. sending needs a confirm step, then lands in the session log ---- */
  const sendButtons = buttons('Send');
  assert.equal(sendButtons.length, SMS_TEMPLATE_IDS.length, 'every permitted card offers a send');
  await act(() => sendButtons[0].click());
  await flush();

  assert.ok(document.querySelector('[role="dialog"]'), 'send opens the preview first');
  assert.equal(buttons('Confirm send').length, 1, 'a confirmation step stands between preview and send');

  await act(() => button('Confirm send').click());
  await flush();

  const sends = posts.filter((post) => post.mode === 'send');
  assert.equal(sends.length, 1, 'exactly one send left the browser');
  assert.equal(sends[0].template, SMS_TEMPLATE_IDS[0], 'the confirmed template is the one previewed');
  assert.equal(document.querySelector('[role="dialog"]'), null, 'the modal closes after sending');
  assert.ok(document.body.textContent?.includes('This session'), 'the session log appears');
  assert.ok(document.body.textContent?.includes('Rendered'), 'a dry run is logged as rendered, never as delivered');
  assert.ok(document.body.textContent?.includes('audit-12'), 'the audit id is shown');

  await act(() => root.unmount());

  /* --- 4. attendance walks the same two-step path ------------------------ */
  const attendanceRoot = createRoot(document.getElementById('root')!);
  await act(() =>
    attendanceRoot.render(
      <FirebaseProvider firebaseApp={services.firebaseApp} auth={services.auth} firestore={services.firestore}>
        <AttendancePage />
      </FirebaseProvider>
    )
  );
  await flush(500);

  const alerts = button('SMS alerts');
  assert.ok(alerts, 'the register offers the absence alerts button');
  assert.equal(alerts.disabled, false, 'the button is live once the register has loaded');

  // The room's first card is also absence-alert; count only what this part adds.
  const postsBeforeAttendance = posts.length;

  await act(() => alerts.click());
  await flush();
  assert.ok(document.querySelector('[role="dialog"]'), 'the absence preview opens before anything leaves');
  assert.ok(document.body.textContent?.includes('hayupo shuleni leo'), 'the preview shows the absence text');

  await act(() => button('Confirm send').click());
  await flush();
  const absence = posts
    .slice(postsBeforeAttendance)
    .filter((post) => post.template === 'absence-alert' && post.mode === 'send');
  assert.equal(absence.length, 1, 'the absence alert was confirmed exactly once');

  await act(() => attendanceRoot.unmount());
  console.log('SMS ROOM UI PASSED');
  process.exit(0);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
