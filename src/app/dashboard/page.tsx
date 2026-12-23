'use client';

/**
 * @fileOverview Command deck, the flagship landing surface of the admin.
 * Three.js centrepiece, GSAP-driven KPI motion, interactive collections chart,
 * draggable follow-up queue and live ledger preview.
 */

import * as React from 'react';
import Link from 'next/link';
import { collection, doc, orderBy, query } from 'firebase/firestore';
import { motion } from 'motion/react';
import {
  ArrowRight,
  ArrowUpRight,
  Banknote,
  CalendarClock,
  CircleDollarSign,
  ClipboardCheck,
  Download,
  GraduationCap,
  Loader2,
  Receipt,
  ShieldCheck,
  Users,
  Wallet,
} from 'lucide-react';
import { useCollection, useDoc, useFirestore, useMemoFirebase } from '@/firebase';
import { useAuth } from '@/hooks/use-auth';
import { useToast } from '@/hooks/use-toast';
import { KpiCard } from '@/components/admin/kpi-card';
import { AnimatedNumber } from '@/components/ui/animated-number';
import { RevenueChart } from '@/components/admin/revenue-chart';
import { PriorityBoard, type FollowUpItem } from '@/components/admin/priority-board';
import { downloadFeeStatement } from '@/lib/pdf/fee-statement';
import { formatTZS } from '@/lib/finance-engine';
import { downloadIdCards } from '@/lib/pdf/id-card';
import { StatusBadge } from '@/components/ui/status-badge';
import { EmptyState } from '@/components/ui/empty-state';
import { useDashboardLocale } from '@/lib/i18n/locale-context';
import { EASE_OUT_QUART } from '@/lib/motion/tokens';
import { DEMO_MODE } from '@/lib/demo/config';

function toDate(value: any): Date | null {
  if (!value) return null;
  if (typeof value?.toDate === 'function') return value.toDate();
  if (value instanceof Date) return value;
  if (typeof value?.seconds === 'number') return new Date(value.seconds * 1000);
  return null;
}

const STATUS_STYLES: Record<string, string> = {
  Verified: 'bg-emerald-500/12 text-emerald-600',
  Pending: 'bg-amber-500/12 text-amber-600',
  Disputed: 'bg-destructive/12 text-destructive',
  Partial: 'bg-primary/12 text-primary',
  Failed: 'bg-muted text-muted-foreground',
};

export default function CommandDeckPage() {
  const db = useFirestore();
  const { role, canAccess } = useAuth();
  const { toast } = useToast();
  const { locale } = useDashboardLocale();
  const [exportingIds, setExportingIds] = React.useState(false);

  const studentsQuery = useMemoFirebase(
    () => query(collection(db, 'schools', 'school-001', 'students'), orderBy('name', 'asc')),
    [db]
  );
  const { data: students, isLoading: studentsLoading } = useCollection<any>(studentsQuery);

  const transactionsQuery = useMemoFirebase(
    () => query(collection(db, 'schools', 'school-001', 'transactions'), orderBy('createdAt', 'desc')),
    [db]
  );
  const { data: transactions, isLoading: txLoading } = useCollection<any>(transactionsQuery);



  const learners = (students ?? []) as any[];
  const ledger = (transactions ?? []) as any[];

  const metrics = React.useMemo(() => {
    const verified = ledger.filter((row) => row.status === 'Verified');
    const collected = verified.reduce((sum, row) => sum + Number(row.amount ?? 0), 0);
    const pending = ledger
      .filter((row) => row.status === 'Pending')
      .reduce((sum, row) => sum + Number(row.amount ?? 0), 0);
    const outstanding = learners.reduce((sum, learner) => sum + Number(learner.balance ?? 0), 0);
    // The register carries the authoritative billed/paid totals; the ledger is a sample.
    const registerPaid = learners.reduce((sum, learner) => sum + Number(learner.totalPaid ?? 0), 0);
    const billed = registerPaid + outstanding;
    const authoritativeCollected = learners.some((learner) => learner.totalPaid != null) ? registerPaid : collected;
    const rate = billed > 0 ? Math.min(100, authoritativeCollected / billed * 100) : 0;

    // The attendance screen currently stores the latest status on each learner.
    // This is not a dated daily register, so do not label it as today's data.
    const marked = learners.filter((row) => ['Present', 'Late', 'Absent'].includes(row.attendanceStatus));
    const present = marked.filter((row) => row.attendanceStatus === 'Present' || row.attendanceStatus === 'Late').length;
    const presence = marked.length > 0 ? (present / marked.length) * 100 : null;
    const outstandingCount = learners.filter((learner) => Number(learner.balance ?? 0) > 0).length;

    const followUps: FollowUpItem[] = learners
      .filter((learner) => Number(learner.balance ?? 0) > 0)
      .sort((a, b) => Number(b.balance ?? 0) - Number(a.balance ?? 0))
      .slice(0, 6)
      .map((learner) => ({
        id: learner.id,
        name: learner.name ?? 'Unnamed learner',
        className: learner.className ?? learner.class ?? 'Unassigned',
        balance: Number(learner.balance ?? 0),
        paid: Number(learner.totalPaid ?? 0),
        admissionNumber: learner.admissionNumber ?? learner.id,
      }));

    const weeklySpark = Array.from({ length: 14 }, (_, index) => {
      const day = new Date();
      day.setHours(0, 0, 0, 0);
      day.setDate(day.getDate() - (13 - index));
      const next = new Date(day.getTime() + 86_400_000);
      return ledger
        .filter((row) => {
          const created = toDate(row.createdAt);
          return created && created >= day && created < next && row.status === 'Verified';
        })
        .reduce((sum, row) => sum + Number(row.amount ?? 0), 0);
    });

    return {
      collected: authoritativeCollected,
      pending,
      outstanding,
      billed,
      rate,
      presence,
      enrolment: learners.length,
      followUps,
      outstandingCount,
      weeklySpark,
      verifiedCount: verified.length,
      disputed: ledger.filter((row) => row.status === 'Disputed').length,
    };
  }, [ledger, learners]);

  const recentLedger = React.useMemo(
    () =>
      [...ledger]
        .sort((a, b) => (toDate(b.createdAt)?.getTime() ?? 0) - (toDate(a.createdAt)?.getTime() ?? 0))
        .slice(0, 6),
    [ledger]
  );

  const greeting = React.useMemo(() => {
    const hour = new Date().getHours();
    if (locale === 'sw') {
      if (hour < 12) return 'Habari za asubuhi';
      if (hour < 16) return 'Habari za mchana';
      return 'Habari za jioni';
    }
    if (hour < 12) return 'Good morning';
    if (hour < 16) return 'Good afternoon';
    return 'Good evening';
  }, [locale]);

  // The school's own Lipa Namba / bank accounts, read from the same identity
  // document mobile's `watchIdentity()` subscribes to.
  const identityRef = useMemoFirebase(
    () => doc(db, 'schools', 'school-001', 'config', 'identity'),
    [db]
  );
  const { data: identity } = useDoc(identityRef);

  const handleStatement = React.useCallback(
    async (item: FollowUpItem) => {
      const student = learners.find((learner) => learner.id === item.id);
      if (!student) return;
      try {
        await downloadFeeStatement(student, ledger.filter((row) => row.studentId === item.id), {
          term: 'Term 2',
          academicYear: '2026',
          identity,
        });
        toast({ title: locale === 'sw' ? 'Taarifa ya ada tayari' : 'Fee statement ready', description: `${item.name} · vector PDF` });
      } catch (error) {
        toast({
          variant: 'destructive',
          title: locale === 'sw' ? 'Imeshindikana kutengeneza taarifa' : 'Could not build the statement',
          description: error instanceof Error ? error.message : 'Unknown error',
        });
      }
    },
    [learners, ledger, toast, identity]
  );

  const handleIdCards = React.useCallback(async () => {
    setExportingIds(true);
    try {
      await downloadIdCards(learners.slice(0, 12));
      toast({
        title: locale === 'sw' ? 'Vitambulisho vimetengenezwa' : 'ID cards generated',
        description: locale === 'sw' ? 'Hadi kadi 12 · karatasi A4 yenye alama za kukata.' : 'Up to 12 cards · A4 sheet with crop marks.',
      });
    } catch (error) {
      toast({
        variant: 'destructive',
        title: locale === 'sw' ? 'Usafirishaji wa kitambulisho umeshindikana' : 'ID card export failed',
        description: error instanceof Error ? error.message : 'Unknown error',
      });
    } finally {
      setExportingIds(false);
    }
  }, [learners, toast]);

  // Roles are stored as enum constants; people are not.
  const roleLabel = (role ?? 'Admin').toLowerCase().replace(/(^|[_\s-])([a-z])/g, (_, sep, char) => (sep ? ' ' : '') + char.toUpperCase());

  return (
    <div className="space-y-5">
      {/* Slim ledger header row: single primary CTA, consistent language */}
      <section data-reveal className="flex flex-col gap-4 border-b border-border pb-4 lg:flex-row lg:items-end lg:justify-between">
        <div className="min-w-0">
          <h1 className="font-headline text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            {greeting}, {roleLabel}.
          </h1>
          <p className="mt-1 text-sm text-muted-foreground">
            {locale === 'sw'
              ? 'Kagua sajili ya wanafunzi, fuatilia madeni ya ada na andaa nyaraka za shule.'
              : 'Review enrolment, follow up on balances, and prepare school documents.'}
            {DEMO_MODE ? (locale === 'sw' ? ' · Data ya majaribio' : ' · Demo sample records') : ''}
          </p>
          {!(studentsLoading || txLoading) && (
            <p className="mt-1.5 flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-muted-foreground tabular-nums">
              <span>
                {locale === 'sw' ? 'Malipo yanayosubiri uthibitisho' : 'Pending receipts'}:{' '}
                <strong className="font-semibold text-foreground">{formatTZS(metrics.pending)}</strong>
              </span>
              <span>·</span>
              <span>
                {locale === 'sw' ? 'Madeni ya kufuatilia' : 'Balances to follow up'}:{' '}
                <strong className="font-semibold text-foreground">{metrics.outstandingCount}</strong>
              </span>
            </p>
          )}
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {canAccess('finance') && (
            <Link
              href="/dashboard/finance#record-payment"
              className="inline-flex min-h-11 items-center gap-2 rounded-lg bg-primary px-4 py-2 text-sm font-medium text-primary-foreground transition-[opacity,transform] duration-150 hover:opacity-90 active:scale-[0.98] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 motion-reduce:transition-none"
            >
              <Banknote className="h-4 w-4" aria-hidden="true" />
              <span>{locale === 'sw' ? 'Rekodi malipo' : 'Record payment'}</span>
              <ArrowRight className="h-4 w-4" aria-hidden="true" />
            </Link>
          )}
          {canAccess('reports') && (
            <Link
              href="/dashboard/reports"
              className="inline-flex min-h-11 items-center gap-2 rounded-lg border border-border bg-card px-3.5 py-2 text-sm font-medium text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2"
            >
              <Receipt className="h-4 w-4 text-muted-foreground" aria-hidden="true" />
              <span>{locale === 'sw' ? 'Ripoti' : 'Reports'}</span>
            </Link>
          )}
          {canAccess('students') && (
            <button
              type="button"
              onClick={handleIdCards}
              disabled={exportingIds || learners.length === 0}
              className="inline-flex min-h-11 items-center gap-2 rounded-lg border border-border bg-card px-3.5 py-2 text-sm font-medium text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 disabled:opacity-50"
            >
              {exportingIds ? (
                <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />
              ) : (
                <Download className="h-4 w-4 text-muted-foreground" aria-hidden="true" />
              )}
              <span>{locale === 'sw' ? 'Vitambulisho' : 'ID cards'}</span>
            </button>
          )}
        </div>
      </section>

      {/* Compact 2-column mobile KPI grid -> 4-column desktop */}
      <section className="grid grid-cols-2 gap-3 xl:grid-cols-4">
        <KpiCard
          label={locale === 'sw' ? 'Makusanyo yote' : 'Collected (all time)'}
          value={metrics.collected}
          format={formatTZS}
          caption={`${metrics.verifiedCount} verified receipts`}
          icon={CircleDollarSign}
          tone="primary"
          progress={metrics.rate}
          ratioLabel="Collected"
          delay={0}
        />
        <KpiCard
          label={locale === 'sw' ? 'Deni lililobaki' : 'Outstanding'}
          value={metrics.outstanding}
          format={formatTZS}
          caption={`${metrics.outstandingCount} learners`}
          icon={Wallet}
          tone="amber"
          delay={0.04}
        />
        <KpiCard
          label={locale === 'sw' ? 'Idadi ya wanafunzi' : 'Enrolment'}
          value={metrics.enrolment}
          format={(value) => `${Math.round(value).toLocaleString('en-US')}`}
          caption={studentsLoading ? 'Syncing register...' : 'Active learners on register'}
          icon={Users}
          tone="accent"
          delay={0.08}
        />
        <KpiCard
          label={locale === 'sw' ? 'Mahudhurio leo' : 'Register presence'}
          value={metrics.presence ?? 0}
          format={(value) => `${value.toFixed(1)}%`}
          emptyLabel={metrics.presence === null ? 'Not marked' : undefined}
          caption={
            metrics.presence === null
              ? 'No attendance marked today'
              : 'Present or late among marked'
          }
          icon={ClipboardCheck}
          tone="emerald"
          progress={metrics.presence ?? undefined}
          ratioLabel={metrics.presence !== null ? 'Present' : undefined}
          delay={0.12}
        />
      </section>

      {/* Chart + follow-up queue */}
      <section className="grid grid-cols-1 gap-4 xl:grid-cols-[1.65fr_1fr]">
        <RevenueChart transactions={ledger} isLoading={txLoading} />
        <PriorityBoard items={metrics.followUps} onExport={handleStatement} />
      </section>

      {/* Ledger + quick modules */}
      <section className="grid grid-cols-1 gap-4 xl:grid-cols-[1.65fr_1fr]">
        <div data-reveal className="min-w-0 rounded-xl border border-border bg-card">
          <div className="flex items-center justify-between gap-3 border-b border-border px-4 py-3.5 sm:px-5">
            <div>
              <h3 className="text-sm font-semibold text-foreground">
                {locale === 'sw' ? 'Miamala ya hivi karibuni' : 'Latest ledger activity'}
              </h3>
              <p className="mt-0.5 text-xs text-muted-foreground">
                Recent fee receipts recorded in the school ledger
              </p>
            </div>
            <Link
              href="/dashboard/finance"
              className="inline-flex min-h-9 shrink-0 items-center gap-1 rounded-lg border border-border px-2.5 text-xs font-medium text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
            >
              Open finance <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
            </Link>
          </div>

          <div className="divide-y divide-border">
            {recentLedger.length === 0 ? (
              <EmptyState
                title={txLoading ? 'Loading ledger activity...' : 'No ledger entries yet'}
                description={
                  txLoading
                    ? 'Syncing recent transactions.'
                    : 'Record a payment in Finance to see ledger activity here.'
                }
              />
            ) : (
              recentLedger.map((row, index) => {
                const created = toDate(row.createdAt);
                return (
                  <motion.div
                    key={row.id ?? index}
                    initial={{ opacity: 0, y: 4 }}
                    animate={{ opacity: 1, y: 0 }}
                    transition={{ delay: 0.03 * index, duration: 0.2, ease: EASE_OUT_QUART }}
                    className="flex items-center gap-3 px-4 py-3 sm:px-5"
                  >
                    <span
                      className="grid h-8 w-8 shrink-0 place-items-center rounded-lg bg-muted text-muted-foreground"
                      aria-hidden="true"
                    >
                      <Receipt className="h-4 w-4" />
                    </span>
                    <div className="min-w-0 flex-1">
                      <p
                        className="truncate text-sm font-medium text-foreground"
                        title={row.studentName ?? 'Learner'}
                      >
                        {row.studentName ?? 'Learner'}
                      </p>
                      <p className="text-xs text-muted-foreground">
                        {row.feeType ?? 'Tuition'} · {row.paymentMethod ?? 'Control number'}
                        {created ? ` · ${created.toLocaleDateString('en-GB')}` : ''}
                      </p>
                    </div>
                    <div className="flex shrink-0 flex-col items-end gap-1">
                      <span className="text-sm font-semibold tabular-nums text-foreground">
                        {formatTZS(Number(row.amount ?? 0))}
                      </span>
                      <StatusBadge status={row.status ?? 'Verified'} />
                    </div>
                  </motion.div>
                );
              })
            )}
          </div>
        </div>

        <div data-reveal className="min-w-0 rounded-xl border border-border bg-card">
          <div className="border-b border-border px-4 py-3.5 sm:px-5">
            <h3 className="text-sm font-semibold text-foreground">
              {locale === 'sw' ? 'Njia za mkato' : 'Module shortcuts'}
            </h3>
            <p className="mt-0.5 text-xs text-muted-foreground">
              Jump directly to core registers
            </p>
          </div>
          <div className="divide-y divide-border px-4 sm:px-5">
            {[
              { href: '/dashboard/students', label: 'Students', module: 'students', icon: Users },
              { href: '/dashboard/analytics', label: 'Analytics', module: 'analytics', icon: GraduationCap },
              { href: '/dashboard/attendance', label: 'Attendance', module: 'attendance', icon: ClipboardCheck },
              { href: '/dashboard/reports', label: 'Reports', module: 'reports', icon: CalendarClock },
            ]
              .filter((shortcut) => canAccess(shortcut.module))
              .map((shortcut) => (
                <Link
                  key={shortcut.href}
                  href={shortcut.href}
                  className="flex min-h-11 items-center gap-3 py-3 text-sm font-medium text-foreground transition-colors hover:text-primary focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
                >
                  <shortcut.icon className="h-4 w-4 text-muted-foreground" aria-hidden="true" />
                  <span>{shortcut.label}</span>
                  <ArrowUpRight className="ml-auto h-4 w-4 text-muted-foreground" aria-hidden="true" />
                </Link>
              ))}
          </div>
          <div className="border-t border-border px-4 py-3.5 sm:px-5">
            <div className="flex items-start gap-2 text-xs leading-relaxed text-muted-foreground">
              <ShieldCheck className="mt-0.5 h-4 w-4 shrink-0 text-muted-foreground" aria-hidden="true" />
              <p>
                <span className="font-semibold tabular-nums text-foreground">{metrics.disputed}</span>{' '}
                disputed ledger entries. Review their status in Finance.
              </p>
            </div>
          </div>
        </div>
      </section>
    </div>
  );
}
