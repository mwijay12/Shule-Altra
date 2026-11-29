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
  const [locale, setLocaleState] = React.useState<DashboardLocale>('en');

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
