'use client';

/**
 * @fileOverview The Shule Altra dashboard frame: resizable navigation panel
 * beside the page, with the brand header, live counts, search, the account
 * menu and the session notice.
 *
 * The navigation model lives in `nav-model.tsx`; the panel itself in
 * `resizable-sidebar.tsx`. This file is the join between them and the shell.
 */

import * as React from 'react';
import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import {
  ChevronDown,
  ChevronsUpDown,
  LogOut,
  Plus,
  Search,
  ShieldCheck,
  UserRound,
} from 'lucide-react';
import { SchoolLogo } from '@/components/brand/school-logo';
import { useSchoolBrand } from '@/components/admin/brand-provider';
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from '@/components/ui/dropdown-menu';
import { cn } from '@/lib/utils';
import { DEMO_MODE } from '@/lib/demo/config';
import { ResizableSidebar, useSavedFrame, type NavRow } from '@/components/admin/nav/resizable-sidebar';
import {
  buildFooter,
  buildSections,
  frameOptions,
  type ModuleCounts,
} from '@/components/admin/nav/nav-model';
import { ROLE_LABEL, ROLE_LABEL_SW } from '@/lib/documents/registry';
import { SidebarDrawerProvider, useSidebarDrawer } from '@/components/admin/nav/drawer-context';
import { useDashboardLocale, useT } from '@/lib/i18n/locale-context';

export type AppFrameProps = {
  children: React.ReactNode;
  canAccess: (module: string) => boolean;
  role: string | null;
  signOut: () => Promise<void> | void;
  counts: ModuleCounts;
  onOpenSearch: () => void;
  onOpenMobile: () => void;
  mobileOpen: boolean;
  onMobileOpenChange: (open: boolean) => void;
  /** Server-decoded frame cookie, so the panel paints right on first load. */
  initialFrame?: string;
  userName?: string;
  userDetail?: string;
  notice?: React.ReactNode;
  footerSlot?: React.ReactNode;
};

export function AppFrame({
  children,
  canAccess,
  role,
  signOut,
  counts,
  onOpenSearch,
  onOpenMobile,
  mobileOpen,
  onMobileOpenChange,
  initialFrame,
  userName,
  userDetail,
  notice,
  footerSlot,
}: AppFrameProps) {
  const t = useT();
  const pathname = usePathname();
  const router = useRouter();
  const { brand, ready } = useSchoolBrand();
  const { locale } = useDashboardLocale();
  const sw = locale === 'sw';
  const [frame, setFrame] = useSavedFrame(initialFrame);
  const [focusFrame, setFocusFrame] = React.useState(false);
  const [signingOut, setSigningOut] = React.useState(false);

  // "Focus" is a real preference: it hides counts, not routes.
  const sections = React.useMemo(
    () => buildSections(canAccess, focusFrame ? {} : counts, sw),
    [canAccess, counts, focusFrame, sw],
  );
  const footer = React.useMemo(() => buildFooter(canAccess, sw), [canAccess, sw]);
  const options = frameOptions(ready ? brand.shortName : 'This school', sw);

  const signOutNow = async () => {
    if (signingOut) return;
    setSigningOut(true);
    try {
      await signOut();
      router.replace('/login');
    } finally {
      setSigningOut(false);
    }
  };

  const header = (
    <Link
      href="/dashboard"
      aria-label={t("Kurasa ya dashibodi", "Dashboard home")}
      className="flex items-center gap-2.5 overflow-hidden rounded-lg px-1 py-1 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-1"
    >
      <span className="relative shrink-0">
        <SchoolLogo src={brand.logo} name={brand.shortName} size={34} radius={10} />
        <span className="absolute -right-0.5 -top-0.5 h-2 w-2 rounded-full border-2 border-card bg-emerald-400" />
      </span>
      <span className="flex min-w-0 flex-col leading-none">
        <span className="truncate font-headline text-[13.5px] font-semibold tracking-tight text-foreground">
          {ready ? brand.shortName : 'Shule Altra'}
        </span>
        <span className="mt-1 truncate text-[11px] font-medium text-muted-foreground">
          {ready ? brand.motto : 'School register'}
        </span>
      </span>
    </Link>
  );

  const search = (
    <button
      type="button"
      onClick={onOpenSearch}
      className={cn(
        'flex h-8 w-full items-center gap-2 rounded-lg border border-border bg-background px-2 text-[12px] font-medium text-muted-foreground transition-colors hover:text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-1',
        'justify-center',
      )}
      aria-label={t("Tafuta rekodi", "Search records")}
    >
      <Search className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />
      <span className="truncate">Search</span>
      <kbd className="ml-auto hidden rounded border border-border bg-muted px-1 font-mono text-[10px] text-muted-foreground group-data-[collapsed=true]:hidden sm:inline-block">
        ⌘K
      </kbd>
    </button>
  );

  const accountRow = (
    <div className="flex items-center gap-2">
      <span className="grid h-8 w-8 shrink-0 place-items-center rounded-full bg-primary/10 text-[11px] font-semibold text-primary">
        {(userName ?? role ?? 'SA')
          .split(/\s+/)
          .map((part) => part[0])
          .join('')
          .slice(0, 2)
          .toUpperCase()}
      </span>
      <span className="min-w-0 flex-1 leading-tight">
        <span className="block truncate text-[12px] font-semibold text-foreground">
          {ready ? brand.shortName : 'Signed in'}
        </span>
        <span className="block truncate text-[11px] text-muted-foreground">
          {userDetail ?? (role ? (sw ? ROLE_LABEL_SW[role as keyof typeof ROLE_LABEL_SW] ?? role : ROLE_LABEL[role as keyof typeof ROLE_LABEL] ?? role) : sw ? 'Mfanyakazi' : 'Staff')}
        </span>
      </span>
      <DropdownMenu>
        <DropdownMenuTrigger asChild>
          <button
            type="button"
            aria-label={t("Menu ya akaunti", "Account menu")}
            className="grid h-7 w-7 shrink-0 place-items-center rounded-md text-muted-foreground transition-colors hover:bg-muted hover:text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
          >
            <ChevronsUpDown className="h-3.5 w-3.5" />
          </button>
        </DropdownMenuTrigger>
        <DropdownMenuContent align="end" side="top" className="w-56">
          <DropdownMenuLabel className="text-[11px] font-semibold uppercase tracking-wide text-muted-foreground">
            {role ? (sw ? ROLE_LABEL_SW[role as keyof typeof ROLE_LABEL_SW] ?? role : ROLE_LABEL[role as keyof typeof ROLE_LABEL] ?? role) : sw ? 'Mfanyakazi' : 'Staff'}
          </DropdownMenuLabel>
          <DropdownMenuItem asChild>
            <Link href="/dashboard/settings" className="gap-2">
              <UserRound className="h-4 w-4" /> Institution profile
            </Link>
          </DropdownMenuItem>
          <DropdownMenuItem asChild>
            <Link href="/dashboard/help" className="gap-2">
              <ShieldCheck className="h-4 w-4" /> Help &amp; support
            </Link>
          </DropdownMenuItem>
          <DropdownMenuSeparator />
          <DropdownMenuItem
            onSelect={() => void signOutNow()}
            className="gap-2 text-destructive focus:text-destructive"
            disabled={signingOut}
          >
            <LogOut className="h-4 w-4" /> {signingOut ? 'Signing out…' : 'Sign out'}
          </DropdownMenuItem>
        </DropdownMenuContent>
      </DropdownMenu>
    </div>
  );

  const footerSlotNode = footerSlot ?? (
    <div className="space-y-2">
      {canAccess('finance') ? (
        <Link
          href="/dashboard/finance"
          className="flex h-8 items-center justify-center gap-1.5 rounded-lg bg-primary text-[12px] font-semibold text-primary-foreground transition-colors hover:bg-primary/90 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-1"
          aria-label={t("Rekodi malipo", "Record payment")}
        >
          <Plus className="h-3.5 w-3.5" aria-hidden="true" />
          <span className="group-data-[collapsed=true]:hidden">Record payment</span>
        </Link>
      ) : null}
      {accountRow}
    </div>
  );

  const noticeNode =
    notice ??
    (DEMO_MODE ? (
      <p className="rounded-lg border border-border bg-muted/40 px-2.5 py-2 text-[11px] leading-relaxed text-muted-foreground">
        <span className="font-semibold text-foreground">Demo mode.</span> Records are invented and
        stay in this browser.
      </p>
    ) : null);

  return (
    <SidebarDrawerProvider onOpenChange={onMobileOpenChange}>
    <ResizableSidebar
      sections={sections}
      footer={footer}
      value={pathname}
      frame={frame}
      onFrameChange={setFrame}
      header={header}
      topSlot={
        <div className="space-y-2">
          <div className="group" data-collapsed={frame.collapsed}>
            {search}
          </div>
          <label className="relative block">
            <span className="sr-only">Frame</span>
            <select
              value={focusFrame ? 'focus' : 'main'}
              onChange={(event) => setFocusFrame(event.target.value === 'focus')}
              className="h-8 w-full cursor-pointer appearance-none truncate rounded-lg border border-border bg-background pl-2 pr-6 text-[11px] font-medium text-muted-foreground transition-colors hover:text-foreground focus:outline-none focus-visible:ring-2 focus-visible:ring-ring"
            >
              {options.map((option) => (
                <option key={option.id} value={option.id}>
                  {option.label}
                </option>
              ))}
            </select>
            <ChevronDown className="pointer-events-none absolute right-1.5 top-1/2 h-3 w-3 -translate-y-1/2 text-muted-foreground" />
          </label>
        </div>
      }
      notice={noticeNode}
      footerSlot={footerSlotNode}
      scopeOptions={options}
      onScopeChange={(id) => setFocusFrame(id === 'focus')}
      onNavigate={() => onMobileOpenChange(false)}
      drawerOpen={mobileOpen}
      onDrawerOpenChange={(open) => (open ? onOpenMobile() : onMobileOpenChange(false))}
    >
      {children}
    </ResizableSidebar>
    </SidebarDrawerProvider>
  );
}

/** Rendered by the topbar at small widths; opens the drawer. */
export function DrawerTrigger({ className }: { className?: string }) {
  const t = useT();
  const open = useSidebarDrawer();
  return (
    <button
      type="button"
      data-drawer-trigger
      onClick={() => open(true)}
      aria-label={t("Fungua menyu", "Open navigation")}
      className={cn(
        'grid h-11 w-11 shrink-0 place-items-center rounded-lg border border-border bg-card text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring',
        className,
      )}
    >
      <span className="sr-only">Open navigation</span>
      <svg viewBox="0 0 24 24" className="h-4 w-4" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true">
        <path d="M4 6h16M4 12h16M4 18h16" strokeLinecap="round" />
      </svg>
    </button>
  );
}

export type { NavRow };
