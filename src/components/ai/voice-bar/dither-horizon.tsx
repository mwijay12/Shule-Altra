'use client';

/**
 * @fileOverview Dither horizon: the wave the voice bar and the AI composer draw.
 *
 * One ImageData of a few thousand cells, scaled up by whole device pixels in a
 * single un-smoothed drawImage, plus the frame loop that keeps it moving. The
 * loop is only scheduled while there is something to draw, so an idle bar, an
 * off-screen one and a hidden tab all cost nothing.
 *
 * Adaptation of Hairline UI's Voice bar (MIT). Palette and motion are this
 * product's; see `src/components/ai/voice-bar/README.md`.
 */

import * as React from 'react';
import { cn } from '@/lib/utils';
import { useReducedMotion } from '@/hooks/use-reduced-motion';
import { fieldGeometry, type CrestState, type FieldGeometry } from './dither';
import {
  luminanceFromCss,
  paintField,
  paintStillCrest,
  parseColor,
  sampleStops,
  toStops,
  type Rgb,
  type Ripple,
  type WordFlight,
} from './paint';

/** Palette stops lifted from the product tokens: action blue into brand violet. */
export const SPECTRAL_STOPS: readonly string[] = [
  '#1F5BA6',
  '#2F6FBF',
  '#5A7FD8',
  '#7C5AE0',
  '#9B6BE8',
  '#C08BF0',
];

/** Thinking cools the palette: teal, periwinkle, lavender, violet. */
export const THINKING_STOPS: readonly string[] = ['#0E7490', '#5163C8', '#7C5AE0', '#A78BFA'];

type HorizonHost = HTMLDivElement & {
  __pulse?: () => void;
  __condense?: (cells: WordFlight['cells']) => void;
};

export type DitherHorizonProps = {
  /** Active state; idle draws nothing and lets the loop sleep. */
  state?: CrestState;
  /** Zero-render loudness reader (0..1), usually `useVoiceAudio().getLevel`. */
  getLevel?: () => number;
  /** Zero-render band reader (0..1 per band), usually `useVoiceAudio().getSpectrum`. */
  getSpectrum?: () => ArrayLike<number> | null;
  /** Cell size in CSS px; snapped to whole device pixels inside. */
  cellSize?: number;
  /** CSS colour stops, left to right. Defaults to the product blue to violet. */
  colors?: readonly string[];
  /** One frame, no loop. Implied by prefers-reduced-motion. */
  still?: boolean;
  className?: string;
  /** Screen-reader description of what the horizon is doing. */
  label?: string;
};

export const DitherHorizon = React.forwardRef<HTMLDivElement, DitherHorizonProps>(
  function DitherHorizon(
    {
      state = 'idle',
      getLevel,
      getSpectrum,
      cellSize = 2.5,
      colors = SPECTRAL_STOPS,
      still = false,
      className,
      label,
    },
    forwardedRef,
  ) {
    const hostRef = React.useRef<HTMLDivElement | null>(null);
    React.useImperativeHandle(forwardedRef, () => hostRef.current as HTMLDivElement, []);
    const reduceMotion = useReducedMotion();
    const isStill = still || reduceMotion;
    const isIdle = state === 'idle';

    // Readers are read through a ref so a caller passing inline arrow
    // functions cannot tear the loop down and rebuild it every render.
    const readersRef = React.useRef({ getLevel, getSpectrum });
    readersRef.current = { getLevel, getSpectrum };

    React.useEffect(() => {
      const host = hostRef.current;
      if (!host || typeof window === 'undefined') return;

      const canvas = document.createElement('canvas');
      canvas.setAttribute('aria-hidden', 'true');
      canvas.style.cssText =
        'position:absolute;inset:0;width:100%;height:100%;display:block;pointer-events:none;image-rendering:pixelated;';
      host.appendChild(canvas);
      const context = canvas.getContext('2d');
      if (!context) {
        host.removeChild(canvas);
        return;
      }

      let field = fieldGeometry(1, 1, window.devicePixelRatio || 1, cellSize);
      let buffer: ImageData | null = null;
      let brightInk = false;
      let raf = 0;
      let clock = 0;
      let previous = 0;
      let queued = false;
      let visible = true;
      let disposed = false;

      const flights: WordFlight[] = [];
      const ripples: Ripple[] = [];

      const readBrightInk = () => {
        const surface = host.parentElement ?? host;
        brightInk = (luminanceFromCss(window.getComputedStyle(surface).backgroundColor) ?? 0.96) < 0.45;
      };

      const measure = () => {
        const box = host.getBoundingClientRect();
        field = fieldGeometry(box.width, box.height, window.devicePixelRatio || 1, cellSize);
        canvas.width = Math.max(1, field.cols);
        canvas.height = Math.max(1, field.rows);
        buffer =
          field.cols > 1 && field.rows > 1
            ? new ImageData(field.cols, field.rows)
            : null;
        readBrightInk();
      };

      const stops: readonly Rgb[] = toStops(state === 'thinking' ? THINKING_STOPS : colors);

      const drawStill = () => {
        const data = paintStillCrest(field, state, toStops(state === 'thinking' ? THINKING_STOPS : colors), brightInk);
        if (!data) return;
        canvas.width = field.cols;
        canvas.height = field.rows;
        context.putImageData(new ImageData(data, field.cols, field.rows), 0, 0);
      };

      const paint = (now: number) => {
        const elapsed = previous ? Math.min(0.05, (now - previous) / 1000) : 0.016;
        previous = now;
        clock += elapsed;
        if (!buffer) return;
        paintField(buffer.data, field, {
          state,
          time: clock,
          stops,
          brightInk,
          spectrum: readersRef.current.getSpectrum?.() ?? null,
          level: readersRef.current.getLevel
            ? Math.min(1, Math.max(0, readersRef.current.getLevel!()))
            : null,
          ripples,
          flights,
        });
        for (let index = flights.length - 1; index >= 0; index -= 1) {
          if (clock - flights[index].born > 1.1) flights.splice(index, 1);
        }
        while (ripples.length > 8) ripples.shift();
        context.putImageData(buffer, 0, 0);
        // A 1px hairline rim keeps the field inside its surface.
        context.strokeStyle = brightInk ? 'rgba(255,255,255,0.08)' : 'rgba(15,26,46,0.10)';
        context.lineWidth = 1;
        context.strokeRect(0.5, 0.5, canvas.width - 1, canvas.height - 1);
      };

      const tick = (now: number) => {
        raf = 0;
        if (disposed) return;
        paint(now);
        if (isStill || isIdle || !visible) return;
        raf = window.requestAnimationFrame(tick);
      };

      const schedule = () => {
        if (queued || raf || disposed) return;
        queued = true;
        raf = window.requestAnimationFrame((now) => {
          queued = false;
          tick(now);
        });
      };

      const observer =
        typeof ResizeObserver !== 'undefined'
          ? new ResizeObserver(() => {
              measure();
              if (isStill) drawStill();
              schedule();
            })
          : null;
      observer?.observe(host);

      const intersection =
        typeof IntersectionObserver !== 'undefined'
          ? new IntersectionObserver((entries) => {
              visible = entries.some((entry) => entry.isIntersecting);
              if (visible) schedule();
            })
          : null;
      intersection?.observe(host);

      const onVisibility = () => {
        visible = !document.hidden;
        if (visible) schedule();
      };
      document.addEventListener('visibilitychange', onVisibility);

      measure();

      // Both hooks live on the drawing element so the bar can start a ripple or
      // a word flight inside this loop instead of standing up a second canvas.
      (host as HorizonHost).__pulse = () => {
        if (field.cols < 2) return;
        ripples.push({ x: 0.12, born: clock }, { x: 0.5, born: clock + 0.05 });
        schedule();
      };
      (host as HorizonHost).__condense = (cells) => {
        if (cells.length === 0) return;
        flights.push({ cells, born: clock });
        while (flights.length > 6) flights.shift();
        schedule();
      };

      if (isStill) drawStill();
      else schedule();

      return () => {
        disposed = true;
        if (raf) window.cancelAnimationFrame(raf);
        observer?.disconnect();
        intersection?.disconnect();
        document.removeEventListener('visibilitychange', onVisibility);
        delete (host as HorizonHost).__pulse;
        delete (host as HorizonHost).__condense;
        if (canvas.parentNode === host) host.removeChild(canvas);
      };
    }, [state, cellSize, colors, isStill, isIdle]);

    return (
      <div
        ref={hostRef}
        className={cn('relative overflow-hidden', className)}
        role={label ? 'img' : undefined}
        aria-label={label}
        aria-hidden={label ? undefined : true}
      />
    );
  },
);

export { sampleStops, parseColor };
export default DitherHorizon;
