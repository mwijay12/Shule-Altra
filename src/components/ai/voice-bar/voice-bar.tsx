'use client';

/**
 * @fileOverview Voice bar: one hairline composer for typing, listening and
 * thinking, drawn on an 8x8 Bayer dither lattice.
 *
 * Adapted from Hairline UI's Voice bar (MIT, https://hairlineui.com/ui/voice-bar)
 * for Shule Altra: the palette runs on the product's blue to violet tokens,
 * motion defers to `useReducedMotion`, the copy matches the dashboard, and
 * nothing leaves the browser without an explicit submit.
 *
 * Contract kept from the original:
 *   - `value` / `onValueChange`: a real textarea that grows to six lines, then scrolls.
 *   - `onSubmit` returning a promise holds the thinking scanner until it settles.
 *   - `onVoiceStart` / `onCancel`: voice mode is owned by the caller.
 *   - `transcript` / `error`: each new word condenses out of the wave.
 */

import * as React from 'react';
import { ArrowUp, Mic, MicOff, Plus, X } from 'lucide-react';
import { cn } from '@/lib/utils';
import { useReducedMotion } from '@/hooks/use-reduced-motion';
import { DitherHorizon } from './dither-horizon';
import { fieldGeometry, wordCells, type FieldGeometry, type VoiceBarState } from './dither';

export type { VoiceBarState };

export type VoiceBarLabels = {
  placeholder: string;
  startVoice: string;
  stopVoice: string;
  mute: string;
  unmute: string;
  send: string;
  attach: string;
  listening: string;
  /** Announced instead of `listening` while the microphone is muted. */
  mutedStatus: string;
  thinking: string;
  speaking: string;
  listeningHint: string;
  errorLabel: string;
};

const DEFAULT_LABELS: VoiceBarLabels = {
  placeholder: 'Ask about learners, fees, attendance or results...',
  startVoice: 'Start voice',
  stopVoice: 'Close voice mode',
  mute: 'Mute microphone',
  unmute: 'Unmute microphone',
  send: 'Send',
  attach: 'Add a note',
  listening: 'Listening',
  mutedStatus: 'Listening, microphone muted',
  thinking: 'Thinking',
  speaking: 'Speaking',
  listeningHint: 'Speak, then send. Audio is not stored.',
  errorLabel: 'Error',
};

export type VoiceBarHandle = {
  /** Fires a ripple of cells across the horizon. */
  pulse: () => void;
};

export type VoiceBarProps = {
  state?: VoiceBarState;
  onStateChange?: (state: VoiceBarState) => void;
  layout?: 'bar' | 'card';
  value: string;
  onValueChange: (value: string) => void;
  onSubmit?: (value: string) => void | Promise<unknown>;
  onVoiceStart?: () => void;
  onCancel?: () => void;
  muted?: boolean;
  onMutedChange?: (muted: boolean) => void;
  transcript?: string;
  error?: React.ReactNode;
  getLevel?: () => number;
  getSpectrum?: () => ArrayLike<number> | null;
  leading?: React.ReactNode;
  onAttach?: () => void;
  showAttach?: boolean;
  attachments?: React.ReactNode;
  placeholder?: string;
  labels?: Partial<VoiceBarLabels>;
  disabled?: boolean;
  cellSize?: number;
  className?: string;
};

const MAX_LINES = 6;

/**
 * Rasterises a word at lattice resolution with the real typeface, so the cells
 * that lift off the wave sit in the shape of the letters rather than a box.
 * Guarded for environments without a 2D context (node, jsdom).
 */
function measureWordCells(
  word: string,
  rect: { left: number; top: number; width: number; height: number },
  field: FieldGeometry,
) {
  if (typeof document === 'undefined' || field.cols <= 0) {
    return wordCells(
      { left: rect.left, top: rect.top, width: rect.width, height: rect.height },
      field,
      64,
    );
  }
  try {
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, field.cols);
    canvas.height = Math.max(1, field.rows);
    const context = canvas.getContext('2d', { willReadFrequently: true });
    if (!context) throw new Error('no context');
    context.fillStyle = '#000';
    const fontSize = Math.max(6, field.cell * 1.7);
    context.font = `600 ${fontSize}px Inter, system-ui, sans-serif`;
    context.textBaseline = 'middle';
    context.fillText(word, Math.max(0, rect.left / field.cell), rect.top / field.cell + rect.height / field.cell / 2);
    const pixels = context.getImageData(0, 0, canvas.width, canvas.height).data;
    const cells: { x: number; y: number; order: number }[] = [];
    const startX = Math.max(0, Math.floor(rect.left / field.cell));
    const startY = Math.max(0, Math.floor(rect.top / field.cell));
    const endX = Math.min(field.cols, Math.ceil((rect.left + rect.width) / field.cell));
    const endY = Math.min(field.rows, Math.ceil((rect.top + rect.height) / field.cell));
    for (let y = startY; y < endY; y += 1) {
      for (let x = startX; x < endX; x += 1) {
        const alpha = pixels[(y * canvas.width + x) * 4 + 3];
        if (alpha < 90) continue;
        const order = ((x * 7 + y * 13) % 64) / 64;
        cells.push({ x, y, order });
      }
    }
    return cells.slice(0, 120);
  } catch {
    return wordCells(
      { left: rect.left, top: rect.top, width: rect.width, height: rect.height },
      field,
      64,
    );
  }
}

export const VoiceBar = React.forwardRef<VoiceBarHandle, VoiceBarProps>(function VoiceBar(
  {
    state,
    onStateChange,
    layout = 'bar',
    value,
    onValueChange,
    onSubmit,
    onVoiceStart,
    onCancel,
    muted = false,
    onMutedChange,
    transcript = '',
    error,
    getLevel,
    getSpectrum,
    leading,
    onAttach,
    showAttach = true,
    attachments,
    placeholder,
    labels,
    disabled = false,
    cellSize = 2.5,
    className,
  },
  ref,
) {
  const copy = React.useMemo(() => ({ ...DEFAULT_LABELS, ...labels }), [labels]);
  const promptId = React.useId();
  const [innerState, setInnerState] = React.useState<VoiceBarState>('idle');
  const activeState = state ?? innerState;
  const active = activeState !== 'idle';
  const reduceMotion = useReducedMotion();
  const horizonRef = React.useRef<HTMLDivElement | null>(null);
  const textareaRef = React.useRef<HTMLTextAreaElement | null>(null);
  const primaryRef = React.useRef<HTMLButtonElement | null>(null);
  const [pending, setPending] = React.useState(false);
  const [submitError, setSubmitError] = React.useState<string>();
  const [tick, setTick] = React.useState(0);
  const [burst, setBurst] = React.useState(0);
  const [closing, setClosing] = React.useState(false);
  const lastTranscriptRef = React.useRef('');
  const horizonBoxRef = React.useRef<HTMLDivElement | null>(null);
  const wasActiveRef = React.useRef(false);

  const setState = React.useCallback(
    (next: VoiceBarState) => {
      if (state === undefined) setInnerState(next);
      onStateChange?.(next);
    },
    [onStateChange, state],
  );

  /* The prompt grows line by line up to six, then scrolls. */
  React.useEffect(() => {
    const textarea = textareaRef.current;
    if (!textarea || typeof window === 'undefined') return;
    textarea.style.height = 'auto';
    const style = window.getComputedStyle(textarea);
    const lineHeight = parseFloat(style.lineHeight) || 20;
    const vertical = parseFloat(style.paddingTop || '0') + parseFloat(style.paddingBottom || '0');
    const max = lineHeight * MAX_LINES + vertical;
    textarea.style.height = `${Math.min(textarea.scrollHeight, max)}px`;
    textarea.style.overflowY = textarea.scrollHeight > max ? 'auto' : 'hidden';
  }, [value, layout]);

  /* Escape or Close hands focus back to the microphone button. */
  React.useEffect(() => {
    if (wasActiveRef.current && !active) primaryRef.current?.focus();
    wasActiveRef.current = active;
  }, [active]);

  const pulseField = React.useCallback(() => {
    const host = horizonRef.current as (HTMLElement & { __pulse?: () => void }) | null;
    host?.__pulse?.();
  }, []);

  React.useImperativeHandle(ref, () => ({ pulse: pulseField }), [pulseField]);

  /* Each settled transcript word lifts out of the wave into its own shape. */
  React.useEffect(() => {
    if (!transcript) {
      lastTranscriptRef.current = '';
      return;
    }
    const previous = lastTranscriptRef.current;
    lastTranscriptRef.current = transcript;
    if (reduceMotion) return;
    const fresh = (transcript.startsWith(previous) ? transcript.slice(previous.length) : transcript)
      .split(/\s+/)
      .filter(Boolean)
      .slice(0, 8);
    if (fresh.length === 0) return;
    const host = horizonRef.current as (HTMLElement & {
      __condense?: (cells: { x: number; y: number; order: number }[]) => void;
    }) | null;
    const box = horizonBoxRef.current?.getBoundingClientRect();
    if (!host?.__condense || !box || box.width <= 0 || box.height <= 0) return;
    const field = fieldGeometry(box.width, box.height, window.devicePixelRatio || 1, cellSize);

    // Land the cells where the words actually rest, so the shape on the lattice
    // and the crisp word underneath line up. Suggested cues are still in the
    // tree while dictation runs, so fall back to spreading the words across the
    // field rather than guessing a box.
    const words = Array.from(
      (horizonBoxRef.current as HTMLElement | null)?.querySelectorAll<HTMLElement>(
        '[data-transcript-word]',
      ) ?? [],
    );
    const span = box.width / fresh.length;
    fresh.forEach((word, index) => {
      const node = words[words.length - fresh.length + index];
      const rect = node?.getBoundingClientRect();
      const target =
        rect && rect.width > 0
          ? { left: rect.left, top: rect.top, width: rect.width, height: rect.height }
          : {
              left: box.left + index * span + span * 0.1,
              top: box.top + box.height * 0.3,
              width: span * 0.8,
              height: box.height * 0.4,
            };
      const cells = measureWordCells(word, target, field);
      if (cells.length > 0) window.setTimeout(() => host.__condense?.(cells), index * 70);
    });
  }, [transcript, cellSize, reduceMotion]);

  const submit = React.useCallback(async () => {
    if (!onSubmit || pending || disabled) return;
    const text = value.trim();
    if (!text) return;
    setTick((n) => n + 1);
    setSubmitError(undefined);
    setPending(true);
    setState('thinking');
    try {
      await onSubmit(text);
    } catch (failure) {
      // The prompt is kept; the caller usually renders the reason, but if it
      // does not, the bar says what happened rather than failing silently.
      setSubmitError(
        failure instanceof Error && failure.message
          ? failure.message
          : 'That did not go through. Your question was kept.',
      );
    } finally {
      setPending(false);
      setState('idle');
    }
  }, [disabled, onSubmit, pending, setState, value]);

  const enterVoice = () => {
    if (disabled || active) return;
    setClosing(false);
    setBurst((n) => n + 1);
    setState('listening');
    onVoiceStart?.();
  };

  const leaveVoice = () => {
    if (!active || closing) return;
    setBurst((n) => n + 1);
    setClosing(true);
    const settle = () => {
      setState('idle');
      setClosing(false);
    };
    if (reduceMotion) settle();
    else window.setTimeout(settle, 460);
    onCancel?.();
  };

  const onRootKeyDown = (event: React.KeyboardEvent<HTMLDivElement>) => {
    if (event.key === 'Escape' && active) {
      event.stopPropagation();
      leaveVoice();
    }
  };

  const showHorizon = active;
  const canSend = value.trim().length > 0 && !disabled && !pending;
  const statusLabel =
    activeState === 'listening'
      ? muted
        ? copy.mutedStatus
        : copy.listening
      : activeState === 'thinking'
        ? copy.thinking
        : activeState === 'speaking'
          ? copy.speaking
          : '';

  return (
    <div
      onKeyDown={onRootKeyDown}
      className={cn(
        'relative w-full rounded-xl border border-border bg-card text-card-foreground shadow-sm',
        'transition-colors focus-within:border-ring/70',
        disabled && 'opacity-60',
        layout === 'card' && 'overflow-hidden',
        className,
      )}
    >
      {/* States are announced outside the buttons. */}
      <span aria-live="polite" className="sr-only">
        {statusLabel}
      </span>

      {showHorizon && (
        <div
          className={cn(
            'relative w-full overflow-hidden border-b border-border/60',
            layout === 'card' ? 'h-28 sm:h-32' : 'h-12',
          )}
        >
          <DitherHorizon
            ref={horizonRef}
            state={muted && activeState === 'listening' ? 'muted' : activeState}
            getLevel={getLevel}
            getSpectrum={getSpectrum}
            cellSize={cellSize}
            className="absolute inset-0 bg-muted/20"
            label={statusLabel || undefined}
          />

          {/* The crisp words, measured where they rest while the lattice forms
              their shape above them. A bar cannot carry both the prompt and a
              transcript in 48px, so it only overlays dictated speech; the card
              layout keeps the centred transcript the original is known for. */}
          <div
            ref={horizonBoxRef}
            className={cn(
              'pointer-events-none absolute inset-0',
              layout === 'card'
                ? 'flex items-center justify-center px-6'
                : 'flex items-center px-3',
            )}
          >
            <p
              className={cn(
                'leading-snug text-foreground',
                layout === 'card'
                  ? 'max-w-[42ch] text-center text-sm font-medium'
                  : transcript
                    ? 'max-h-full overflow-hidden text-xs'
                    : 'hidden',
              )}
            >
              {transcript.split(/\s+/).filter(Boolean).slice(-24).map((word, index, all) => (
                <span
                  key={`${all.length}-${index}-${word}`}
                  data-transcript-word=""
                  className={cn('vb-word', 'inline-block')}
                  style={{ animationDelay: reduceMotion ? '0ms' : `${index * 22}ms` }}
                >
                  {word}&nbsp;
                </span>
              ))}
            </p>
          </div>
        </div>
      )}

      <div className="flex items-end gap-2 p-2.5">
        {leading ? (
          <div className="shrink-0 pb-0.5">{leading}</div>
        ) : showAttach && onAttach ? (
          <button
            type="button"
            onClick={() => {
              pulseField();
              onAttach();
            }}
            aria-label={copy.attach}
            disabled={disabled}
            className="grid h-9 w-9 shrink-0 place-items-center rounded-lg border border-border text-muted-foreground transition-colors hover:bg-muted hover:text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 disabled:pointer-events-none motion-reduce:transition-none"
          >
            <Plus className="h-4 w-4" />
          </button>
        ) : null}

        <div className="relative min-w-0 flex-1">
          {tick > 0 && !reduceMotion ? (
            <span
              key={tick}
              aria-hidden="true"
              className={cn(
                'vb-caret-tick',
                'pointer-events-none absolute bottom-1 left-0 right-0 h-px bg-primary/50',
              )}
            />
          ) : null}
          <label className="sr-only" htmlFor={promptId}>
            {placeholder ?? copy.placeholder}
          </label>
          <textarea
            id={promptId}
            ref={textareaRef}
            value={value}
            rows={1}
            disabled={disabled}
            placeholder={placeholder ?? copy.placeholder}
            onChange={(event) => {
              onValueChange(event.target.value);
              setSubmitError(undefined);
              setTick((n) => n + 1);
            }}
            onKeyDown={(event) => {
              if (event.key === 'Enter' && !event.shiftKey) {
                event.preventDefault();
                void submit();
              }
            }}
            className="block w-full resize-none border-0 bg-transparent py-2 text-sm leading-5 text-foreground placeholder:text-muted-foreground focus:outline-none focus-visible:outline-none disabled:cursor-not-allowed"
          />
          {layout === 'bar' && transcript && activeState === 'listening' ? (
            <p className="max-h-24 overflow-y-auto pb-1.5 text-xs leading-5 text-muted-foreground">
              {transcript}
            </p>
          ) : null}
        </div>

        {attachments ? <div className="shrink-0">{attachments}</div> : null}

        {/* Controls: one circle opens into Mute and Close, and back again. */}
        <div className="relative flex shrink-0 items-center gap-1.5 pb-0.5">
          {active ? (
            <>
              {!closing ? (
                <>
                  <span aria-hidden="true" className={cn('vb-waist', 'text-border')} />
                  <button
                    type="button"
                    onClick={() => onMutedChange?.(!muted)}
                    aria-label={muted ? copy.unmute : copy.mute}
                    aria-pressed={muted}
                    className="grid h-9 w-9 place-items-center rounded-full border border-border bg-card text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 motion-reduce:transition-none"
                  >
                    {muted ? <MicOff className="h-4 w-4" /> : <Mic className="h-4 w-4" />}
                  </button>
                  <button
                    type="button"
                    onClick={leaveVoice}
                    aria-label={copy.stopVoice}
                    className="grid h-9 w-9 place-items-center rounded-full border border-border bg-card text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 motion-reduce:transition-none"
                  >
                    <X className="h-4 w-4" />
                  </button>
                </>
              ) : (
                <button
                  type="button"
                  ref={primaryRef}
                  aria-label={copy.stopVoice}
                  disabled
                  className="grid h-9 w-9 place-items-center rounded-full border border-border bg-card text-muted-foreground"
                >
                  <Mic className="h-4 w-4" />
                </button>
              )}
            </>
          ) : (
            <>
              <button
                type="button"
                ref={primaryRef}
                onClick={enterVoice}
                aria-label={copy.startVoice}
                disabled={disabled}
                className="grid h-9 w-9 place-items-center rounded-full border border-border bg-card text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 disabled:pointer-events-none motion-reduce:transition-none"
              >
                <Mic className="h-4 w-4" />
              </button>
              <button
                type="button"
                onClick={() => void submit()}
                aria-label={copy.send}
                disabled={!canSend}
                className="grid h-9 w-9 place-items-center rounded-full bg-primary text-primary-foreground transition-colors hover:bg-primary/90 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 disabled:pointer-events-none disabled:bg-muted disabled:text-muted-foreground motion-reduce:transition-none"
              >
                <ArrowUp className="h-4 w-4" />
              </button>
            </>
          )}

          {/* Comet streaks: fired out of the button on open, retracted on close. */}
          {!reduceMotion && burst > 0 ? (
            <span
              key={burst}
              aria-hidden="true"
              className={cn(
                'pointer-events-none absolute left-1/2 top-1/2 h-0 w-0 text-primary',
                closing && 'vb-retract',
              )}
            >
              {Array.from({ length: 20 }, (_, index) => (
                <span
                  key={index}
                  className="vb-comet"
                  style={
                    {
                      '--comet-angle': `${(index / 20) * 360 + (index % 3) * 7}deg`,
                      '--comet-delay': `${(index % 4) * 24}ms`,
                      '--comet-reach': `${38 + (index % 5) * 6}px`,
                      '--comet-length': `${10 + (index % 6) * 2}px`,
                    } as React.CSSProperties
                  }
                />
              ))}
            </span>
          ) : null}
        </div>
      </div>

      {layout === 'card' && activeState === 'listening' ? (
        <p className="border-t border-border/60 px-3 py-2 text-xs text-muted-foreground">
          {copy.listeningHint}
        </p>
      ) : null}

      {error ?? submitError ? (
        <p
          role="alert"
          className="border-t border-border/60 px-3 py-2 text-xs font-medium text-destructive"
        >
          <span className="sr-only">{copy.errorLabel}: </span>
          {error ?? submitError}
        </p>
      ) : null}
    </div>
  );
});

VoiceBar.displayName = 'VoiceBar';
