'use client';

/**
 * @fileOverview Calm, non-truncating ledger topbar:
 * - Preserves shell props (`title`, `eyebrow`, `onOpenSearch`, `onOpenMobile`, `notifications`, `role`)
 * - Title never truncates on 360px/390px viewports
 * - Collapsed mobile action cluster with 44px touch targets + EN/SW language toggle
 * - Neutral avatar circle (zero gradient avatar)
 */

import * as React from 'react';
import Link from 'next/link';
import { Bell, Globe, Menu, Moon, Search, Sun } from 'lucide-react';
import { cn } from '@/lib/utils';
import { useTheme } from '@/components/admin/theme-provider';
import { useDashboardLocale } from '@/lib/i18n/locale-context';

export interface NotificationItem {
  id: string;
  title: string;
  detail: string;
  tone?: 'info' | 'warning' | 'success' | 'danger';
  href?: string;
}

interface TopbarProps {
  title: string;
  eyebrow?: string;
  onOpenSearch: () => void;
  onOpenMobile: () => void;
  notifications: NotificationItem[];
  role?: string | null;
}

const SW_TITLE_MAP: Record<string, string> = {
  'Command deck': 'Dashibodi',
  Students: 'Wanafunzi',
  Finance: 'Fedha',
  Academics: 'Taaluma',
  Attendance: 'Mahudhurio',
  Analytics: 'Takwimu',
  Reports: 'Ripoti',
};

export function Topbar({
  title,
  onOpenSearch,
  onOpenMobile,
  notifications,
  role,
}: TopbarProps) {
  const { theme, toggleTheme } = useTheme();
  const { locale, toggleLocale } = useDashboardLocale();
  const [notifOpen, setNotifOpen] = React.useState(false);
  const notifRef = React.useRef<HTMLDivElement | null>(null);

  React.useEffect(() => {
    const onDown = (event: MouseEvent) => {
      if (notifRef.current && !notifRef.current.contains(event.target as Node)) {
        setNotifOpen(false);
      }
    };
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setNotifOpen(false);
    };
    document.addEventListener('mousedown', onDown);
    document.addEventListener('keydown', onKey);
    return () => {
      document.removeEventListener('mousedown', onDown);
      document.removeEventListener('keydown', onKey);
    };
  }, []);

  const displayTitle = locale === 'sw' ? (SW_TITLE_MAP[title] ?? title) : title;
  const unread = notifications.length;
  const initials = (role ?? 'AD')
    .split(/\s+/)
    .map((part) => part[0])
    .join('')
    .slice(0, 2)
    .toUpperCase();

  return (
    <header className="sticky top-0 z-30 flex min-h-14 shrink-0 items-center justify-between gap-2 border-b border-border bg-card px-3 py-1.5 sm:px-6 lg:px-8">
      <div className="flex min-w-0 flex-1 items-center gap-2 sm:gap-3">
        <button
          type="button"
          onClick={onOpenMobile}
          aria-label="Open menu"
          className="grid h-11 w-11 shrink-0 place-items-center rounded-lg border border-border bg-card text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring lg:hidden"
        >
          <Menu className="h-4 w-4" />
        </button>

        <div className="min-w-0">
          <p className="font-headline text-base font-semibold leading-tight tracking-tight text-foreground sm:text-lg">
            {displayTitle}
          </p>
        </div>
      </div>

      <div className="flex shrink-0 items-center gap-1.5 sm:gap-2">
        <button
          type="button"
          onClick={onOpenSearch}
          aria-label="Open search"
          className={cn(
            'inline-flex h-11 items-center justify-center gap-2 rounded-lg border border-border bg-card text-muted-foreground transition-colors hover:bg-muted hover:text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring',
            'w-11 md:w-auto md:px-3'
          )}
        >
          <Search className="h-4 w-4 shrink-0" />
          <span className="hidden text-xs font-medium md:inline">
            {locale === 'sw' ? 'Tafuta wanafunzi, malipo...' : 'Search records...'}
          </span>
          <kbd className="hidden rounded border border-border bg-muted px-1.5 py-0.5 font-mono text-[10px] font-medium text-muted-foreground lg:inline-block">
            ⌘K
          </kbd>
        </button>

        <button
          type="button"
          onClick={toggleLocale}
          aria-label={locale === 'sw' ? 'Switch language to English' : 'Badili lugha kwenda Kiswahili'}
          title={locale === 'sw' ? 'Switch to English' : 'Badili kwenda Kiswahili'}
          className="inline-flex h-11 items-center gap-1 rounded-lg border border-border bg-card px-2.5 text-xs font-medium text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
        >
          <Globe className="h-3.5 w-3.5 text-muted-foreground" aria-hidden="true" />
          <span>{locale === 'sw' ? 'SW' : 'EN'}</span>
        </button>

        <div ref={notifRef} className="relative">
          <button
            type="button"
            onClick={() => setNotifOpen((open) => !open)}
            aria-label="Notifications"
            className="relative grid h-11 w-11 place-items-center rounded-lg border border-border bg-card text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
          >
            <Bell className="h-4 w-4" />
            {unread > 0 && (
              <span
                className="absolute right-2.5 top-2.5 h-2 w-2 rounded-full bg-primary"
                aria-hidden="true"
              />
            )}
          </button>

          {notifOpen && (
            <div className="absolute right-0 mt-2 w-80 max-w-[calc(100vw-2rem)] overflow-hidden rounded-xl border border-border bg-popover shadow-lg">
              <div className="flex items-center justify-between border-b border-border px-4 py-3">
                <p className="text-xs font-semibold text-foreground">
                  {locale === 'sw' ? 'Taarifa za shule' : 'Notifications'}
                </p>
                <span className="text-xs text-muted-foreground tabular-nums">{unread}</span>
              </div>
              <div className="max-h-80 divide-y divide-border overflow-y-auto">
                {notifications.length === 0 ? (
                  <p className="px-4 py-8 text-center text-xs text-muted-foreground">
                    {locale === 'sw' ? 'Hakuna taarifa mpya.' : 'No new notifications.'}
                  </p>
                ) : (
                  notifications.map((item) => {
                    const body = (
                      <div className="flex items-start gap-2.5 px-4 py-3 transition-colors hover:bg-muted/50">
                        <span
                          className={cn(
                            'mt-1.5 h-2 w-2 shrink-0 rounded-full',
                            item.tone === 'danger'
                              ? 'bg-destructive'
                              : item.tone === 'warning'
                              ? 'bg-amber-600'
                              : item.tone === 'success'
                                ? 'bg-emerald-600'
                                : 'bg-primary'
                          )}
                        />
                        <div className="min-w-0 flex-1">
                          <p className="text-xs font-semibold text-foreground">{item.title}</p>
                          <p className="mt-0.5 text-xs text-muted-foreground">{item.detail}</p>
                        </div>
                      </div>
                    );
                    return item.href ? (
                      <Link key={item.id} href={item.href} onClick={() => setNotifOpen(false)}>
                        {body}
                      </Link>
                    ) : (
                      <div key={item.id}>{body}</div>
                    );
                  })
                )}
              </div>
            </div>
          )}
        </div>

        <button
          type="button"
          onClick={toggleTheme}
          aria-label="Toggle dark mode"
          className="hidden h-11 w-11 place-items-center rounded-lg border border-border bg-card text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring sm:grid"
        >
          {theme === 'dark' ? <Sun className="h-4 w-4" /> : <Moon className="h-4 w-4" />}
        </button>

        <Link
          href="/dashboard/settings"
          title={role ?? 'Administrator'}
          aria-label={role ?? 'Administrator settings'}
          className="hidden h-10 w-10 place-items-center rounded-full border border-border bg-muted text-xs font-semibold text-foreground transition-colors hover:border-primary/40 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring sm:grid"
        >
          {initials}
        </Link>
      </div>
    </header>
  );
}
