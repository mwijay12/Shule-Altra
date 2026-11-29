'use client';

/**
 * @fileOverview Shared ledger stat tile: 12px radius, 1px hairline border,
 * compact 2-column mobile footprint, tabular numerals, honest empty states.
 * Zero faint watermark icons, zero decorative rings, zero glows.
 */

import * as React from 'react';
import { motion, useInView } from 'motion/react';
import type { LucideIcon } from 'lucide-react';
import { ArrowDownRight, ArrowUpRight } from 'lucide-react';
import { cn } from '@/lib/utils';
import { EASE_OUT_QUART } from '@/lib/motion/tokens';
import { useCountUp } from '@/hooks/use-count-up';
import { useReducedMotion } from '@/hooks/use-reduced-motion';

export type StatTone = 'primary' | 'accent' | 'emerald' | 'amber' | 'rose' | 'slate';

const TONE_ICON: Record<StatTone, string> = {
  primary: 'bg-primary/10 text-primary',
  accent: 'bg-muted text-foreground',
  emerald: 'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300',
  amber: 'bg-amber-500/10 text-amber-700 dark:text-amber-300',
  rose: 'bg-red-500/10 text-red-700 dark:text-red-300',
  slate: 'bg-muted text-muted-foreground',
};

const TONE_BAR: Record<StatTone, string> = {
  primary: 'bg-primary',
  accent: 'bg-primary',
  emerald: 'bg-emerald-600',
  amber: 'bg-amber-600',
  rose: 'bg-destructive',
  slate: 'bg-muted-foreground',
};

/** Maps legacy class props onto a semantic tone. */
export function toneFromClass(className?: string): StatTone {
  if (!className) return 'primary';
  if (/green|emerald/.test(className)) return 'emerald';
  if (/orange|amber|yellow/.test(className)) return 'amber';
  if (/destructive|red|rose/.test(className)) return 'rose';
  if (/accent|violet|purple/.test(className)) return 'accent';
  if (/blue/.test(className)) return 'primary';
  if (/muted|slate|gray/.test(className)) return 'slate';
  return 'primary';
}

interface StatCardProps {
  label: string;
  value: number;
  format?: (value: number) => string;
  prefix?: string;
  suffix?: string;
  sub?: string;
  exact?: string;
  icon?: LucideIcon;
  tone?: StatTone;
  /** 0–100 ratio; shown as a slim labeled bar ONLY when `ratioLabel` is set. */
  progress?: number;
  ratioLabel?: string;
  /** Shown instead of the formatted number when there are no underlying records. */
  emptyLabel?: string;
  spark?: number[];
  delta?: number;
  index?: number;
  className?: string;
}

export function StatCard({
  label,
  value,
  format,
  prefix = '',
  suffix = '',
  sub,
  exact,
  icon: Icon,
  tone = 'primary',
  progress,
  ratioLabel,
  emptyLabel,
  delta,
  index = 0,
  className,
}: StatCardProps) {
  const reducedMotion = useReducedMotion();
  const ref = React.useRef<HTMLDivElement | null>(null);
  const inView = useInView(ref, { once: true, amount: 0.25 });
  const show = reducedMotion || inView;
  const display = useCountUp(value, undefined, show);

  const delay = Math.min(index, 7) * 0.04;
  const rendered = format ? format(display) : Math.round(display).toLocaleString('en-US');
  const finalValue = `${prefix}${format ? format(Number.isFinite(value) ? value : 0) : Math.round(Number.isFinite(value) ? value : 0).toLocaleString('en-US')}${suffix}`;
  const ratio = typeof progress === 'number' && Number.isFinite(progress)
    ? Math.max(0, Math.min(100, progress))
    : null;

  return (
    <motion.div
      ref={ref}
      initial={reducedMotion ? false : { opacity: 0, y: 8 }}
      animate={show ? { opacity: 1, y: 0 } : undefined}
      transition={{ duration: reducedMotion ? 0 : 0.22, delay: reducedMotion ? 0 : delay, ease: EASE_OUT_QUART }}
      className={cn(
        'glass-panel flex min-w-0 flex-col justify-between rounded-xl p-3 sm:p-4',
        className
      )}
    >
      <div className="flex items-start justify-between gap-2">
        <p className="min-w-0 text-xs font-medium leading-snug text-muted-foreground">
          {label}
        </p>
        {Icon && (
          <span
            className={cn('grid h-7 w-7 shrink-0 place-items-center rounded-lg', TONE_ICON[tone])}
            aria-hidden="true"
          >
            <Icon className="h-3.5 w-3.5" />
          </span>
        )}
      </div>

      <p
        title={exact}
        data-count-value={Number.isFinite(value) ? value : 0}
        aria-label={emptyLabel ?? finalValue}
        className={cn(
          'mt-2 break-words font-headline text-[15px] font-semibold leading-tight tracking-tight tabular-nums sm:text-lg xl:text-xl',
          emptyLabel ? 'text-muted-foreground' : 'text-foreground'
        )}
      >
        {emptyLabel ?? `${prefix}${rendered}${suffix}`}
      </p>

      {(sub || typeof delta === 'number' || exact) && (
        <div className="mt-1.5 flex flex-wrap items-center gap-x-2 gap-y-1">
          {typeof delta === 'number' && Number.isFinite(delta) && (
            <span
              className={cn(
                'inline-flex items-center gap-0.5 rounded-md border px-1.5 py-0.5 text-[11px] font-medium tabular-nums',
                delta >= 0
                  ? 'border-emerald-200 bg-emerald-50 text-emerald-800 dark:border-emerald-900/60 dark:bg-emerald-950/50 dark:text-emerald-300'
                  : 'border-red-200 bg-red-50 text-red-800 dark:border-red-900/60 dark:bg-red-950/50 dark:text-red-300'
              )}
            >
              {delta >= 0 ? <ArrowUpRight className="h-3 w-3" /> : <ArrowDownRight className="h-3 w-3" />}
              {Math.abs(delta).toFixed(1)}%
            </span>
          )}
          {sub && (
            <span className="text-xs leading-snug text-muted-foreground">{sub}</span>
          )}
        </div>
      )}

      {exact && !emptyLabel && (
        <p className="mt-1 text-xs tabular-nums text-muted-foreground">{exact}</p>
      )}

      {ratio !== null && ratioLabel && !emptyLabel && (
        <div className="mt-3 space-y-1">
          <div className="flex items-center justify-between text-[11px] text-muted-foreground">
            <span>{ratioLabel}</span>
            <span className="font-medium tabular-nums text-foreground">{ratio.toFixed(0)}%</span>
          </div>
          <div className="h-1.5 w-full overflow-hidden rounded-full bg-muted">
            <div
              className={cn('h-full rounded-full transition-[width] duration-300', TONE_BAR[tone])}
              style={{ width: `${ratio}%` }}
            />
          </div>
        </div>
      )}
    </motion.div>
  );
}
