'use client';

import * as React from 'react';

export type DashboardLocale = 'en' | 'sw';

const STORAGE_KEY = 'shule-dashboard-locale';

interface LocaleContextValue {
  locale: DashboardLocale;
  setLocale: (next: DashboardLocale) => void;
  toggleLocale: () => void;
}

const LocaleContext = React.createContext<LocaleContextValue>({
  locale: 'en',
  setLocale: () => undefined,
  toggleLocale: () => undefined,
});

export function DashboardLocaleProvider({ children }: { children: React.ReactNode }) {
  // Kiswahili first: this is a Tanzanian school's dashboard. English stays one
  // click away via the topbar globe, and a saved preference still wins.
  const [locale, setLocaleState] = React.useState<DashboardLocale>('sw');

  React.useEffect(() => {
    try {
      const saved = window.localStorage.getItem(STORAGE_KEY);
      if (saved === 'en' || saved === 'sw') setLocaleState(saved);
    } catch {
      /* ignore storage failures */
    }
  }, []);

  const setLocale = React.useCallback((next: DashboardLocale) => {
    setLocaleState(next);
    try {
      window.localStorage.setItem(STORAGE_KEY, next);
    } catch {
      /* ignore */
    }
  }, []);

  const toggleLocale = React.useCallback(() => {
    setLocale(locale === 'en' ? 'sw' : 'en');
  }, [locale, setLocale]);

  const value = React.useMemo(
    () => ({ locale, setLocale, toggleLocale }),
    [locale, setLocale, toggleLocale]
  );

  return <LocaleContext.Provider value={value}>{children}</LocaleContext.Provider>;
}

export function useDashboardLocale() {
  return React.useContext(LocaleContext);
}

/**
 * Co-located translation helper: `const t = useT()` then
 * `t('Wanafunzi', 'Students')`. Both strings live at the call site so a
 * missing translation is impossible — the English fallback is right there —
 * and reviewers see the pair together.
 */
export function useT() {
  const { locale } = useDashboardLocale();
  return React.useCallback(
    (sw: string, en: string) => (locale === 'sw' ? sw : en),
    [locale],
  );
}
