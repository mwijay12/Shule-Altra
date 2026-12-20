'use client';

import * as React from 'react';
import {
  AlertTriangle,
  CheckCircle2,
  Clock,
  Info,
  MinusCircle,
  XCircle,
} from 'lucide-react';
import { cn } from '@/lib/utils';
import { useDashboardLocale } from '@/lib/i18n/locale-context';

/**
 * Display-only Swahili for ledger/attendance status values. The stored value
 * stays English (rules, queries and reports depend on it) — only the badge
 * text flips with the dashboard locale.
 */
const STATUS_SW: Record<string, string> = {
  verified: 'Imethibitishwa',
  pending: 'Inasubiri',
  disputed: 'Inapingana',
  failed: 'Imeshindikana',
  present: 'Yupo',
  absent: 'Hayupo',
  late: 'Amechelewa',
  active: 'Hai',
  suspended: 'Imesimamishwa',
  archived: 'Imehifadhiwa',
  approved: 'Imeidhinishwa',
  rejected: 'Imekataliwa',
  cleared: 'Imekamilika',
  partial: 'Sehemu',
  outstanding: 'Inadaiwa',
  paid: 'Imelipwa',
  boarder: 'Mgeni wa bweni',
  day: 'Mwanafunzi wa mchana',
  borrowed: 'Imeazimiwa',
  returned: 'Imerudishwa',
  sent: 'Imetumwa',
  draft: 'Rasimu',
  published: 'Imechapishwa',
  open: 'Wazi',
  closed: 'Imefungwa',
  reconciled: 'Imelelewanishwa',
  awaiting: 'Inangojea',
  guest: 'Mgeni',
  new: 'Mpya',
};

export type StatusTone =
  | 'success'
  | 'warning'
  | 'danger'
  | 'info'
  | 'neutral';

const TONE_MAP: Record<
  StatusTone,
  { wrap: string; Icon: React.ComponentType<{ className?: string }> }
> = {
  success: {
    wrap: 'border-emerald-200 bg-emerald-50 text-emerald-800 dark:border-emerald-900/60 dark:bg-emerald-950/50 dark:text-emerald-300',
    Icon: CheckCircle2,
  },
  warning: {
    wrap: 'border-amber-200 bg-amber-50 text-amber-800 dark:border-amber-900/60 dark:bg-amber-950/50 dark:text-amber-300',
    Icon: Clock,
  },
  danger: {
    wrap: 'border-red-200 bg-red-50 text-red-800 dark:border-red-900/60 dark:bg-red-950/50 dark:text-red-300',
    Icon: AlertTriangle,
  },
  info: {
    wrap: 'border-primary/25 bg-primary/8 text-primary dark:border-primary/40 dark:bg-primary/15',
    Icon: Info,
  },
  neutral: {
    wrap: 'border-border bg-muted text-muted-foreground',
    Icon: MinusCircle,
  },
};

export function statusToneFor(status?: string | null): StatusTone {
  const value = (status ?? '').trim().toLowerCase();
  if (['verified', 'cleared', 'present', 'active', 'approved', 'paid'].includes(value)) {
    return 'success';
  }
  if (['pending', 'late', 'outstanding', 'partial', 'awaiting'].includes(value)) {
    return 'warning';
  }
  if (['disputed', 'absent', 'failed', 'rejected', 'suspended', 'overdue'].includes(value)) {
    return 'danger';
  }
  if (['boarder', 'day', 'info'].includes(value)) {
    return 'info';
  }
  return 'neutral';
}

interface StatusBadgeProps {
  status: string;
  tone?: StatusTone;
  className?: string;
}

/**
 * Consistent ledger status badge: 1px border, WCAG AA contrast, semantic icon + text.
 * Never raw colored text alone.
 */
export function StatusBadge({ status, tone, className }: StatusBadgeProps) {
  const { locale } = useDashboardLocale();
  const resolved = tone ?? statusToneFor(status);
  const { wrap, Icon } = TONE_MAP[resolved];
  const BadgeIcon =
    status.trim().toLowerCase() === 'failed' || status.trim().toLowerCase() === 'absent'
      ? XCircle
      : Icon;

  return (
    <span
      className={cn(
        'inline-flex items-center gap-1.5 whitespace-nowrap rounded-md border px-2 py-0.5 text-xs font-medium leading-5',
        wrap,
        className
      )}
    >
      <BadgeIcon className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
      <span>
        {locale === 'sw' ? (STATUS_SW[status.trim().toLowerCase()] ?? status) : status}
      </span>
    </span>
  );
}
