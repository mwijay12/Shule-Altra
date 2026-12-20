'use client';

/**
 * @fileOverview Aurora admin shell, sidebar, topbar, palette, notifications and
 * route transitions wrapped around the authenticated dashboard.
 */

import * as React from 'react';
import { usePathname } from 'next/navigation';
import { MotionConfig } from 'motion/react';
import { collection, query, orderBy, limit } from 'firebase/firestore';
import { useSidebarPreferences } from '@/components/admin/sidebar-preferences';
import { AppFrame } from '@/components/admin/nav/app-frame';
import { Topbar, type NotificationItem } from '@/components/admin/topbar';
import { CommandPalette, type PaletteStudent } from '@/components/admin/command-palette';
import { PageTransition } from '@/components/admin/page-transition';
import { SmoothScroll, scrollToTop } from '@/components/system/smooth-scroll';
import { RangeProvider } from '@/components/admin/range-context';
import { ALL_NAV_ITEMS } from '@/components/admin/nav-config';
import { useFirestore, useCollection, useMemoFirebase } from '@/firebase';
import { cn } from '@/lib/utils';
import { SchoolBrandProvider, useSchoolBrand } from '@/components/admin/brand-provider';
import { DashboardLocaleProvider, useDashboardLocale } from '@/lib/i18n/locale-context';
import { announcementFromDocument } from '@/lib/announcements';

interface AuroraShellProps {
  children: React.ReactNode;
  role: string | null;
  canAccess: (module: string) => boolean;
  signOut: () => Promise<void> | void;
}

function prettifyModule(segment?: string, sw = false) {
  if (!segment) return sw ? 'Dashibodi' : 'Command deck';
  const match = ALL_NAV_ITEMS.find((item) => item.url === `/dashboard/${segment}`);
  if (match) return sw ? match.titleSw : match.title;
  return segment.replace(/-/g, ' ');
}

export function AuroraShell(props: AuroraShellProps) {
  return (
    <DashboardLocaleProvider>
      <SchoolBrandProvider>
        <ShellContent {...props} />
      </SchoolBrandProvider>
    </DashboardLocaleProvider>
  );
}

function ShellContent({ children, role, canAccess, signOut }: AuroraShellProps) {
  const pathname = usePathname();
  const db = useFirestore();
  const [mobileOpen, setMobileOpen] = React.useState(false);
  const sidebarPrefs = useSidebarPreferences();
  const sidebarAccess = React.useCallback((module: string) => canAccess(module) && !sidebarPrefs.hidden.includes(module as any), [canAccess, sidebarPrefs.hidden]);
  const [paletteOpen, setPaletteOpen] = React.useState(false);
  const scrollRef = React.useRef<HTMLElement | null>(null);
  const { locale } = useDashboardLocale();
  const sw = locale === 'sw';

  React.useEffect(() => {
    setMobileOpen(false);
    // The content column owns the scroll (the rail is fixed furniture), so route
    // changes must reset it explicitly, the window no longer scrolls.
    scrollRef.current?.scrollTo({ top: 0 });
    scrollToTop();
  }, [pathname]);

  React.useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'k') {
        event.preventDefault();
        setPaletteOpen((open) => !open);
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  const studentsQuery = useMemoFirebase(
    () => query(collection(db, 'schools', 'school-001', 'students'), orderBy('name', 'asc'), limit(200)),
    [db]
  );
  const { data: students } = useCollection<any>(studentsQuery);

  const transactionsQuery = useMemoFirebase(
    () =>
      query(
        collection(db, 'schools', 'school-001', 'transactions'),
        orderBy('createdAt', 'desc'),
        limit(120)
      ),
    [db]
  );
  const { data: transactions } = useCollection<any>(transactionsQuery);

  const announcementsQuery = useMemoFirebase(
    () =>
      query(
        collection(db, 'schools', 'school-001', 'announcements'),
        orderBy('createdAt', 'desc'),
        limit(15)
      ),
    [db]
  );
  const { data: announcementsRaw } = useCollection<Record<string, unknown>>(announcementsQuery);

  const liveAnnouncements = React.useMemo(
    () =>
      (announcementsRaw ?? []).map((row) =>
        announcementFromDocument(String((row as { id?: string }).id ?? ''), row)
      ),
    [announcementsRaw]
  );

  const paletteStudents = React.useMemo<PaletteStudent[]>(
    () =>
      (students ?? []).map((student: any) => ({
        id: student.id,
        name: student.name ?? 'Unnamed learner',
        className: student.class ?? student.className,
        admissionNumber: student.admissionNumber ?? student.admissionNo,
      })),
    [students]
  );

  const notifications = React.useMemo<NotificationItem[]>(() => {
    const sw = locale === 'sw';
    const list: NotificationItem[] = [];
    const rows = (transactions ?? []) as any[];
    const pending = rows.filter((row) => row.status === 'Pending');
    const disputed = rows.filter((row) => row.status === 'Disputed' || row.disputed);
    const learners = (students ?? []) as any[];
    const indebted = learners.filter((student) => Number(student.balance ?? 0) > 0);

    if (disputed.length > 0) {
      list.push({
        id: 'disputed',
        title: sw ? `Malipo ${disputed.length} yanayopingana` : `${disputed.length} disputed payments`,
        detail: sw ? 'Taarifa za benki zinahitaji uthibitisho wa mwana kabla ya marekebisho.' : 'Bank statements need manual verification before reconciliation.',
        tone: 'danger',
        href: '/dashboard/finance',
      });
    }
    if (pending.length > 0) {
      list.push({
        id: 'pending',
        title: sw ? `Malipo ${pending.length} yanayosubiri uthibitisho` : `${pending.length} payments awaiting verification`,
        detail: sw ? 'Uthibitisho wa simu za mkono umepangiliwa kwenye daftari.' : 'Mobile-money confirmations are queued in the ledger.',
        tone: 'warning',
        href: '/dashboard/finance',
      });
    }
    if (indebted.length > 0) {
      list.push({
        id: 'balances',
        title: sw ? `Wanafunzi ${indebted.length} wenye madeni ya ada` : `${indebted.length} learners with fee balances`,
        detail: sw ? 'Tengeneza PDF ya taarifa ya ada kwa daftari la kufuatilia.' : 'Generate a fee statement PDF for the follow-up register.',
        tone: 'info',
        href: '/dashboard/reports',
      });
    }
    for (const notice of liveAnnouncements.slice(0, 4)) {
      const snippet = notice.body.length > 110 ? `${notice.body.slice(0, 107)}...` : notice.body;
      list.push({
        id: `announcement-${notice.id}`,
        title: notice.title,
        detail: `${sw ? ({ all: 'Wote', students: 'Wanafunzi', guardians: 'Walezi', staff: 'Wafanyakazi' } as Record<string, string>)[notice.audience] ?? notice.audience : notice.audience} · ${snippet}`,
        tone: 'info',
        href: '/dashboard/communications#school-announcements',
      });
    }
    if (liveAnnouncements.length === 0) {
      list.push({
        id: 'term',
        title: sw ? 'Dirisha la ripoti la muhula 2 limefunguliwa' : 'Term 2 reporting window open',
        detail: sw ? 'Ripoti za darasa na nafasi za madarasa zinapatikana sasa kama PDF.' : 'Report cards and class rankings can now be issued as vector PDFs.',
        tone: 'success',
        href: '/dashboard/reports',
      });
    }
    return list.slice(0, 8);
  }, [transactions, students, liveAnnouncements, locale]);

  // Publishes the school's identity to the PDF kit for every route below.
  const { brand } = useSchoolBrand();

  // The counts the navigation carries: what needs attention, never decorated.
  const navCounts = React.useMemo(() => {
    const rows = (transactions ?? []) as any[];
    const learners = (students ?? []) as any[];
    return {
      students: learners.length || undefined,
      finance: rows.filter((row) => row.status === 'Pending' || row.status === 'Disputed' || row.disputed).length || undefined,
      attendance: 0,
      communications: liveAnnouncements.length || undefined,
      reports: 0,
      audit: 0,
    };
  }, [transactions, students, liveAnnouncements]);

  const segment = pathname.split('/')[2];
  const title = prettifyModule(segment, sw);
  const eyebrow = segment
    ? `${(() => { const m = ALL_NAV_ITEMS.find((item) => item.url === `/dashboard/${segment}`); return m ? (sw ? m.hintSw ?? m.hint : m.hint) : sw ? 'Moduli' : 'Module'; })()} · ${brand.shortName}`
    : `${sw ? 'Mwongozo wa moja kwa moja wa taasisi' : 'Live institutional overview'} · ${brand.shortName}`;

  return (
    <MotionConfig reducedMotion="user">
    <>
      <RangeProvider>
        <div className={cn('aurora-shell flex h-[100dvh] w-full overflow-hidden bg-background')}>
          <AppFrame
            canAccess={sidebarAccess}
            role={role}
            signOut={signOut}
            counts={navCounts}
            onOpenSearch={() => setPaletteOpen(true)}
            onOpenMobile={() => setMobileOpen(true)}
            mobileOpen={mobileOpen}
            onMobileOpenChange={setMobileOpen}
          >
            <Topbar
              title={title}
              eyebrow={eyebrow}
              onOpenSearch={() => setPaletteOpen(true)}
              onOpenMobile={() => setMobileOpen(true)}
              notifications={notifications}
              role={role}
            />
            <main
              ref={scrollRef as React.RefObject<HTMLElement>}
              data-app-scroll
              className="app-scroll min-h-0 flex-1 overflow-y-auto overscroll-contain scroll-smooth"
            >
              <SmoothScroll>
                <PageTransition>{children}</PageTransition>
              </SmoothScroll>
            </main>
          </AppFrame>
        </div>
        <CommandPalette
          open={paletteOpen}
          onOpenChange={setPaletteOpen}
          students={paletteStudents}
          canAccess={canAccess}
        />
      </RangeProvider>
    </>
    </MotionConfig>
  );
}
