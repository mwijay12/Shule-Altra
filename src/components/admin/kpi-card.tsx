'use client';

/**
 * @fileOverview Calm ledger KPI tile: 12px radius, 1px hairline border,
 * tabular numerals, honest empty state, and optional labeled ratio bar.
 * Zero decorative rings, zero glows, zero faint watermark icons.
 */

import * as React from 'react';
import { motion, useInView } from 'motion/react';
import { ArrowDownRight, ArrowUpRight, type LucideIcon } from 'lucide-react';
import { cn } from '@/lib/utils';
import { useCountUp } from '@/hooks/use-count-up';
import { useReducedMotion } from '@/hooks/use-reduced-motion';
import { EASE_OUT_QUART } from '@/lib/motion/tokens';

interface KpiCardProps {
  label: string;
  value: number;
  format?: (value: number) => string;
  delta?: number;
  caption?: string;
  icon: LucideIcon;
  tone?: 'primary' | 'accent' | 'emerald' | 'amber';
  /** Real percentage ratio (0–100). Rendered ONLY when `ratioLabel` is provided. */
  progress?: number;
  ratioLabel?: string;
  /** Optional empty state text when no records exist yet. */
  emptyLabel?: string;
  spark?: number[];
  delay?: number;
}

const TONE_ICON: Record<NonNullable<KpiCardProps['tone']>, string> = {
  primary: 'bg-primary/10 text-primary',
  accent: 'bg-muted text-foreground',
  emerald: 'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300',
  amber: 'bg-amber-500/10 text-amber-700 dark:text-amber-300',
};

const TONE_BAR: Record<NonNullable<KpiCardProps['tone']>, string> = {
  primary: 'bg-primary',
  accent: 'bg-primary',
  emerald: 'bg-emerald-600',
  amber: 'bg-amber-600',
};

export function KpiCard({
  label,
  value,
  format = (input) => Math.round(input).toLocaleString('en-US'),
  delta,
  caption,
  icon: Icon,
  tone = 'primary',
  progress,
  ratioLabel,
  emptyLabel,
  delay = 0,
}: KpiCardProps) {
  const reducedMotion = useReducedMotion();
  const ref = React.useRef<HTMLDivElement | null>(null);
  const inView = useInView(ref, { once: true, amount: 0.25 });
  const display = useCountUp(value, undefined, inView);
  const ratio = typeof progress === 'number' && Number.isFinite(progress)
    ? Math.max(0, Math.min(100, progress))
    : null;
  const formattedFinal = emptyLabel ?? format(Number.isFinite(value) ? value : 0);

  return (
    <motion.div
      ref={ref}
      initial={reducedMotion ? false : { y: 8 }}
      animate={{ y: 0 }}
      transition={{
        duration: reducedMotion ? 0 : 0.24,
        delay: reducedMotion ? 0 : delay,
        ease: EASE_OUT_QUART,
      }}
      className="glass-panel flex min-w-0 flex-col justify-between rounded-xl p-3 sm:p-4"
    >
      <div className="flex items-start justify-between gap-2">
        <p className="min-w-0 text-xs font-medium leading-snug text-muted-foreground">
          {label}
        </p>
        <span
          className={cn(
            'grid h-7 w-7 shrink-0 place-items-center rounded-lg',
            TONE_ICON[tone]
          )}
          aria-hidden="true"
        >
          <Icon className="h-3.5 w-3.5" />
        </span>
      </div>

      <p
        data-count-value={Number.isFinite(value) ? value : 0}
        aria-label={formattedFinal}
        className={cn(
          'mt-2 break-words font-headline text-[15px] font-semibold leading-tight tracking-tight tabular-nums sm:text-lg xl:text-xl',
          emptyLabel ? 'text-muted-foreground' : 'text-foreground'
        )}
      >
        {emptyLabel ?? format(display)}
      </p>

      {(caption || typeof delta === 'number') && (
        <div className="mt-1.5 flex flex-wrap items-center gap-1.5">
          {typeof delta === 'number' && Number.isFinite(delta) && (
            <span
              className={cn(
                'inline-flex items-center gap-0.5 rounded-md border px-1.5 py-0.5 text-[11px] font-medium tabular-nums',
                delta >= 0
                  ? 'border-emerald-200 bg-emerald-50 text-emerald-800 dark:border-emerald-900/60 dark:bg-emerald-950/50 dark:text-emerald-300'
                  : 'border-red-200 bg-red-50 text-red-800 dark:border-red-900/60 dark:bg-red-950/50 dark:text-red-300'
              )}
            >
              {delta >= 0 ? (
                <ArrowUpRight className="h-3 w-3" aria-hidden="true" />
              ) : (
                <ArrowDownRight className="h-3 w-3" aria-hidden="true" />
              )}
              {Math.abs(delta).toFixed(1)}%
            </span>
          )}
          {caption && (
            <span className="text-xs leading-snug text-muted-foreground">
              {caption}
            </span>
          )}
        </div>
      )}

      {ratio !== null && ratioLabel && !emptyLabel && (
        <div className="mt-3 space-y-1">
          <div className="flex items-center justify-between text-[11px] text-muted-foreground">
            <span>{ratioLabel}</span>
            <span className="font-medium tabular-nums text-foreground">
              {ratio.toFixed(0)}%
            </span>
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
