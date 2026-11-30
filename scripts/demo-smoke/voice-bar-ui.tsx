/**
 * Renders the voice bar in jsdom and drives it the way a keyboard user would.
 * jsdom has no canvas 2D context, so this also proves the bar degrades to a
 * plain, usable composer instead of crashing where the horizon cannot paint.
 */
import './dom';
import React, { act } from 'react';
import assert from 'node:assert/strict';
import { createRoot } from 'react-dom/client';
import { VoiceBar } from '@/components/ai/voice-bar/voice-bar';

const container = document.getElementById('root')!;
const root = createRoot(container);

const flush = async (ms = 40) => act(async () => { await new Promise((resolve) => setTimeout(resolve, ms)); });

function type(textarea: HTMLTextAreaElement, value: string) {
  const setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(textarea), 'value')?.set;
  setter?.call(textarea, value);
  textarea.dispatchEvent(new Event('input', { bubbles: true }));
}

function press(element: Element, key: string, init: KeyboardEventInit = {}) {
  element.dispatchEvent(new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true, ...init }));
}

/** A controlled wrapper, because the page owns the prompt. */
function Harness({
  onSubmit,
  onVoiceStart,
  onCancel,
  error,
  transcript,
  muted,
  onMutedChange,
  initialState,
}: {
  onSubmit: (value: string) => void | Promise<unknown>;
  onVoiceStart?: () => void;
  onCancel?: () => void;
  error?: React.ReactNode;
  transcript?: string;
  muted?: boolean;
  onMutedChange?: (next: boolean) => void;
  initialState?: 'idle' | 'listening';
}) {
  const [value, setValue] = React.useState('');
  const [state, setState] = React.useState<'idle' | 'listening' | 'thinking' | 'speaking'>(
    initialState ?? 'idle',
  );
  return (
    <VoiceBar
      state={state}
      onStateChange={setState}
      value={value}
      onValueChange={setValue}
      onSubmit={onSubmit}
      onVoiceStart={onVoiceStart}
      onCancel={onCancel}
      error={error}
      transcript={transcript}
      muted={muted}
      onMutedChange={onMutedChange}
    />
  );
}

const byLabel = (label: string) => container.querySelector<HTMLElement>(`[aria-label="${label}"]`);
const textarea = () => container.querySelector<HTMLTextAreaElement>('textarea')!;

async function main() {
  const sent: string[] = [];
  let voiceStarts = 0;
  let cancelCalls = 0;
  let latestState = '';

  await act(async () => {
    root.render(
      <Harness
        onSubmit={(value) => {
          sent.push(value);
        }}
        onVoiceStart={() => {
          voiceStarts += 1;
        }}
        onCancel={() => {
          cancelCalls += 1;
        }}
      />,
    );
  });
  await flush();

  // Idle: a prompt and two circles, no horizon, nothing announced.
  assert.ok(textarea(), 'the prompt is a real textarea');
  assert.equal(container.querySelectorAll('textarea').length, 1);
  assert.ok(byLabel('Start voice'), 'the waveform button is labelled');
  const send = byLabel('Send') as HTMLButtonElement;
  assert.ok(send.disabled, 'Send is disabled until there is something to send');
  assert.equal(container.querySelectorAll('canvas').length, 0, 'an idle bar draws nothing');

  // Enter sends, Shift+Enter adds a line.
  await act(async () => type(textarea(), 'How do I print reports?'));
  await flush();
  assert.equal((byLabel('Send') as HTMLButtonElement).disabled, false);
  await act(async () => press(textarea(), 'Enter', { shiftKey: true }));
  await flush();
  assert.deepEqual(sent, [], 'Shift+Enter must not send');
  await act(async () => press(textarea(), 'Enter'));
  await flush(120);
  assert.deepEqual(sent, ['How do I print reports?'], 'Enter sends once');

  // Clicking the waveform opens voice mode and mounts the horizon.
  await act(async () => {
    root.render(
      <Harness
        onSubmit={() => undefined}
        onVoiceStart={() => {
          voiceStarts += 1;
        }}
        onCancel={() => {
          cancelCalls += 1;
        }}
      />,
    );
  });
  await flush();
  await act(async () => byLabel('Start voice')!.click());
  await flush(80);
  assert.equal(voiceStarts, 1, 'the page owns starting the microphone');
  assert.ok(byLabel('Mute microphone'), 'one circle opens into Mute');
  assert.ok(byLabel('Close voice mode'), 'and Close');
  // jsdom has no 2D context, so the field removes itself; the composer must
  // still work and the state must still be announced.
  assert.ok(container.querySelector('[aria-label="Listening"]'), 'listening mounts the dither field');
  assert.ok(textarea(), 'the prompt still works where the horizon cannot paint');
  assert.match(container.textContent ?? '', /Listening/, 'the state is announced politely');

  // Escape closes cleanly and hands focus back to the waveform button.
  await act(async () => press(container.querySelector('textarea')!, 'Escape'));
  await flush(700);
  assert.equal(cancelCalls, 1, 'Escape cancels the caller once');
  assert.ok(byLabel('Start voice'), 'the bar returns to one circle');
  assert.equal(document.activeElement, byLabel('Start voice'), 'focus returns to the primary button');

  // Muting is the caller's flag, and the button reports it pressed.
  await act(async () => {
    root.render(<Harness key="muted" onSubmit={() => undefined} initialState="listening" muted onMutedChange={() => undefined} />);
  });
  await flush(60);
  const mute = byLabel('Unmute microphone');
  assert.ok(mute, 'a muted bar offers Unmute');
  assert.equal(mute!.getAttribute('aria-pressed'), 'true');

  // A rejected submit keeps the prompt and shows the error inline.
  let rejects = 0;
  await act(async () => {
    root.render(
      <Harness
        key="rejects"
        onSubmit={() => {
          rejects += 1;
          return Promise.reject(new Error('Online AI is unavailable in demo mode.'));
        }}
      />,
    );
  });
  await flush();
  await act(async () => type(textarea(), 'Who is Altraware?'));
  await flush();
  await act(async () => press(textarea(), 'Enter'));
  await flush(160);
  assert.equal(rejects, 1);
  assert.equal(textarea().value, 'Who is Altraware?', 'a failed send restores the prompt');
  assert.ok(byLabel('Start voice'), 'the bar settles back to idle while the caller shows the error');

  await act(async () => {
    root.render(
      <Harness
        key="error"
        onSubmit={() => undefined}
        error="Microphone blocked. Allow access in your browser, or type the question."
      />,
    );
  });
  await flush();
  const alert = container.querySelector('[role="alert"]');
  assert.ok(alert, 'errors land in a role="alert" region');
  assert.match(alert!.textContent ?? '', /Microphone blocked/);

  // A controlled transcript keeps every word as crisp, restyleable text.
  await act(async () => {
    root.render(<Harness key="transcript" onSubmit={() => undefined} initialState="listening" transcript="mark attendance for form two" />);
  });
  await flush(60);
  assert.match(container.textContent ?? '', /mark attendance for form two/);
  assert.equal(container.querySelectorAll('canvas').length, 0, 'a removed field never stacks up');

  void latestState;
  console.log('Voice bar UI checks passed');
}

main().then(
  () => process.exit(0),
  (error) => {
    console.error(error);
    process.exit(1);
  },
);
