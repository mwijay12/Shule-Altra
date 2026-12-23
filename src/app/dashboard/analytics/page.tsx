'use client';

/**
 * @fileOverview Analytics studio, cross-module intelligence with live filters and
 * vector PDF exports (merit ranking + attendance register).
 */

import * as React from 'react';
import { motion } from 'motion/react';
import { collection, limit, orderBy, query } from 'firebase/firestore';
import {
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  Line,
  Pie,
  PieChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import { Download, GraduationCap, Loader2, TrendingUp, Users } from 'lucide-react';
import { EmptyState } from '@/components/ui/empty-state';
import { formatTZS } from '@/lib/finance-engine';
import { useCollection, useFirestore, useMemoFirebase } from '@/firebase';
import { useToast } from '@/hooks/use-toast';
import { ChartFrame, RECHARTS_EASE } from '@/components/admin/chart-motion';
import { GlidingTooltip, GrowingBar, useSeriesFocus } from '@/components/motion/chart-interaction';
import { DURATION, SPRING_TACTILE } from '@/lib/motion/tokens';
import { KpiCard } from '@/components/admin/kpi-card';
import { RevenueChart, formatCompactTzs } from '@/components/admin/revenue-chart';
import { RANGE_OPTIONS, RANGE_LABEL_SW, useRange, type RangeKey } from '@/components/admin/range-context';
import { downloadClassRanking, downloadAttendanceRegister } from '@/lib/pdf/class-report';
import { MorphingChart } from '@/components/admin/charts/morphing-chart';
import { cn } from '@/lib/utils';
import { useReducedMotion } from '@/hooks/use-reduced-motion';
import { AnimatedNumber } from '@/components/ui/animated-number';
import { useT } from '@/lib/i18n/locale-context';

const PIE_COLORS = ['hsl(214 85% 58%)', 'hsl(264 82% 66%)', 'hsl(160 74% 44%)', 'hsl(38 90% 55%)', 'hsl(340 75% 60%)', 'hsl(190 80% 45%)'];

function toDate(value: any): Date | null {
  if (!value) return null;
  if (typeof value?.toDate === 'function') return value.toDate();
  if (value instanceof Date) return value;
  if (typeof value?.seconds === 'number') return new Date(value.seconds * 1000);
  return null;
}

export default function AnalyticsPage() {
  const db = useFirestore();
  const t = useT();
  const reducedMotion = useReducedMotion();
  const paymentFocus = useSeriesFocus();
  const { toast } = useToast();
  const { range, setRange, days, label } = useRange();
  const [exporting, setExporting] = React.useState<'ranking' | 'register' | null>(null);

  const studentsQuery = useMemoFirebase(
    () => query(collection(db, 'schools', 'school-001', 'students'), orderBy('name', 'asc'), limit(300)),
    [db]
  );
  const { data: students } = useCollection<any>(studentsQuery);

  const gradesQuery = useMemoFirebase(
    () => query(collection(db, 'schools', 'school-001', 'grades'), limit(1200)),
    [db]
  );
  const { data: grades } = useCollection<any>(gradesQuery);

  const transactionsQuery = useMemoFirebase(
    () => query(collection(db, 'schools', 'school-001', 'transactions'), orderBy('createdAt', 'desc'), limit(240)),
    [db]
  );
  const { data: transactions } = useCollection<any>(transactionsQuery);

  const attendanceQuery = useMemoFirebase(
    () => query(collection(db, 'schools', 'school-001', 'attendance'), limit(900)),
    [db]
  );
  const { data: attendance } = useCollection<any>(attendanceQuery);

  const learners = (students ?? []) as any[];
  const ledger = (transactions ?? []) as any[];
  const gradeRows = (grades ?? []) as any[];
  const attendanceRows = (attendance ?? []) as any[];

  const perLearner = React.useMemo(() => {
    const map = new Map<string, { total: number; count: number }>();
    gradeRows.forEach((row) => {
      const key = row.studentId;
      if (!key) return;
      const current = map.get(key) ?? { total: 0, count: 0 };
      current.total += Number(row.score ?? 0);
      current.count += 1;
      map.set(key, current);
    });
    return learners
      .map((learner) => {
        const stat = map.get(learner.id);
        const average = stat && stat.count > 0 ? stat.total / stat.count : 0;
        return {
          id: learner.id,
          name: learner.name ?? t('Haijajwa', 'Unnamed'),
          className: learner.className ?? learner.class ?? t('Haijapangwa', 'Unassigned'),
          admissionNumber: learner.admissionNumber ?? learner.id,
          average,
          division:
            average >= 75 ? 'I' : average >= 65 ? 'II' : average >= 55 ? 'III' : average >= 45 ? 'IV' : 'V',
          balance: Number(learner.balance ?? 0),
        };
      })
      .filter((row) => row.average > 0);
  }, [gradeRows, learners]);

  const classPerformance = React.useMemo(() => {
    const map = new Map<string, { total: number; count: number }>();
    perLearner.forEach((row) => {
      const current = map.get(row.className) ?? { total: 0, count: 0 };
      current.total += row.average;
      current.count += 1;
      map.set(row.className, current);
    });
    return Array.from(map.entries())
      .map(([className, stat]) => ({
        className,
        average: Number((stat.total / stat.count).toFixed(1)),
        cohort: stat.count,
      }))
      .sort((a, b) => b.average - a.average);
  }, [perLearner]);

  const paymentMix = React.useMemo(() => {
    const map = new Map<string, number>();
    ledger
      .filter((row) => row.status !== 'Failed')
      .forEach((row) => {
        const key = row.paymentMethod ?? t('Namba ya Udhibiti', 'Control Number');
        map.set(key, (map.get(key) ?? 0) + Number(row.amount ?? 0));
      });
    return Array.from(map.entries())
      .map(([name, value]) => ({ name, value }))
      .sort((a, b) => b.value - a.value)
      .slice(0, 6);
  }, [ledger]);

  const presenceTrend = React.useMemo(() => {
    const buckets: Array<{ label: string; rate: number; moves: number }> = [];
    for (let index = days - 1; index >= 0; index -= 1) {
      const day = new Date();
      day.setHours(0, 0, 0, 0);
      day.setDate(day.getDate() - index);
      const next = new Date(day.getTime() + 86_400_000);
      const rows = attendanceRows.filter((row) => {
        const created = toDate(row.createdAt) ?? (row.date ? new Date(row.date) : null);
        return created && created >= day && created < next;
      });
      const present = rows.filter((row) => row.status === 'Present').length;
      buckets.push({
        label: day.toLocaleDateString('en-GB', { day: '2-digit', month: 'short' }),
        rate: rows.length > 0 ? Number(((present / rows.length) * 100).toFixed(1)) : 0,
        moves: rows.length,
      });
    }
    return buckets;
  }, [attendanceRows, days]);

  const summary = React.useMemo(() => {
    const average = perLearner.length
      ? perLearner.reduce((sum, row) => sum + row.average, 0) / perLearner.length
      : 0;
    const verified = ledger.filter((row) => row.status !== 'Pending' && row.status !== 'Failed');
    const ledgerCollected = verified.reduce((sum, row) => sum + Number(row.amount ?? 0), 0);
    const registerPaid = learners.reduce((sum, learner) => sum + Number(learner.totalPaid ?? 0), 0);
    const collected = registerPaid > 0 ? registerPaid : ledgerCollected;
    const outstanding = learners.reduce((sum, learner) => sum + Number(learner.balance ?? 0), 0);
    const rate = collected + outstanding > 0 ? (collected / (collected + outstanding)) * 100 : 0;
    const presence = presenceTrend.filter((row) => row.moves > 0);
    const presenceRate = presence.length
      ? presence.reduce((sum, row) => sum + row.rate, 0) / presence.length
      : 0;
    const defaulters = learners.filter((learner) => Number(learner.balance ?? 0) > 0).length;
    return { average, collected, rate, presenceRate, defaulters };
  }, [perLearner, ledger, learners, presenceTrend]);

  const exportRanking = React.useCallback(async () => {
    setExporting('ranking');
    try {
      await downloadClassRanking(
        perLearner.map((row, index) => ({ ...row, rank: index + 1 })),
        { term: 'Term 2', academicYear: '2026', className: 'All streams' }
      );
      toast({ title: t('PDF ya ushindani imetengenezwa', 'Ranking PDF generated'), description: t(`${perLearner.length} wanafunzi · PDF ya vector`, `${perLearner.length} learners · vector PDF`) });
    } catch (error) {
      toast({
        variant: 'destructive',
        title: t('Kuhifadhi ushindani kumeshindwa', 'Ranking export failed'),
        description: error instanceof Error ? error.message : t('Hitilafu isiyojulikana', 'Unknown error'),
      });
    } finally {
      setExporting(null);
    }
  }, [perLearner, toast]);

  const exportRegister = React.useCallback(async () => {
    setExporting('register');
    try {
      const rows = learners.map((learner) => {
        const entries = attendanceRows.filter((row) => row.studentId === learner.id);
        const present = entries.filter((row) => row.status === 'Present').length;
        const late = entries.filter((row) => row.status === 'Late').length;
        const absent = entries.filter((row) => row.status === 'Absent').length;
        const total = entries.length;
        return {
          admissionNumber: learner.admissionNumber ?? learner.id,
          name: learner.name ?? 'Unnamed',
          className: learner.className ?? learner.class ?? 'Unassigned',
          present,
          late,
          absent,
          rate: total > 0 ? (present / total) * 100 : 0,
        };
      });
      await downloadAttendanceRegister(rows, {
        className: 'All streams',
        from: new Date(Date.now() - days * 86_400_000).toLocaleDateString('en-GB'),
        to: new Date().toLocaleDateString('en-GB'),
      });
      toast({ title: t('Sajili ya mahudhurio imetengenezwa', 'Attendance register generated'), description: t('PDF ya vector · nakala ya sajili', 'Vector PDF · registry copy') });
    } catch (error) {
      toast({
        variant: 'destructive',
        title: t('Kuhifadhi sajili kumeshindwa', 'Register export failed'),
        description: error instanceof Error ? error.message : t('Hitilafu isiyojulikana', 'Unknown error'),
      });
    } finally {
      setExporting(null);
    }
  }, [learners, attendanceRows, days, toast]);

  return (
    <div className="space-y-5">
      <section data-reveal className="flex flex-col gap-3 border-b border-border pb-4 sm:flex-row sm:items-end sm:justify-between">
        <div className="min-w-0">
          <h1 className="font-headline text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            {t('Uchambuzi', 'Analytics')}
          </h1>
          <p className="mt-1 text-sm text-muted-foreground">
            {t(RANGE_LABEL_SW[label] ?? label, label)} · <AnimatedNumber value={perLearner.length} /> {t('wanafunzi wenye tathmini zilizorekodiwa', 'learners with recorded assessments')}
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-1 rounded-lg border border-border bg-muted/40 p-1">
          {RANGE_OPTIONS.map((option) => (
            <button
              key={option.key}
              type="button"
              onClick={() => setRange(option.key as RangeKey)}
              className={cn(
                'relative min-h-9 rounded-md px-3 py-1.5 text-xs font-medium transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring',
                range === option.key
                  ? 'text-primary-foreground'
                  : 'text-muted-foreground hover:text-foreground'
              )}
            >
              {range === option.key && (
                <motion.span
                  layoutId="analytics-range-pill"
                  className="absolute inset-0 rounded-md bg-primary"
                  transition={SPRING_TACTILE}
                />
              )}
              <span className="relative z-10">{option.short}</span>
            </button>
          ))}
        </div>
      </section>

      <section className="grid grid-cols-2 gap-3 xl:grid-cols-4">
        <KpiCard
          label={t("Wastani wa kikundi", "Cohort average")}
          value={summary.average}
          format={(value) => `${value.toFixed(1)}%`}
          emptyLabel={perLearner.length === 0 ? t('Hakuna alama', 'No marks') : undefined}
          caption={perLearner.length > 0 ? t('Katika masomo yote', 'Across all subjects') : t('Ongeza alama kwenye Taaluma', 'Add marks in Academics')}
          icon={GraduationCap}
          tone="primary"
          progress={perLearner.length > 0 ? summary.average : undefined}
          ratioLabel={perLearner.length > 0 ? t('Wastani wa alama', 'Mean score') : undefined}
        />
        <KpiCard
          label={t("Kiwango cha kukusanya", "Collection rate")}
          value={summary.rate}
          format={(value) => `${value.toFixed(1)}%`}
          caption={t("Ya ada zilizobebwa", "Of billed fees")}
          icon={TrendingUp}
          tone="emerald"
          progress={summary.rate}
          ratioLabel={t("Imekusanywa", "Collected")}
        />
        <KpiCard
          label={t("Wastani wa kuwepo", "Mean presence")}
          value={summary.presenceRate}
          format={(value) => `${value.toFixed(1)}%`}
          emptyLabel={presenceTrend.length === 0 ? t('Hakuna kumbukumbu', 'No logs') : undefined}
          caption={presenceTrend.length > 0 ? t('Katika sajili zilizorekodiwa', 'Across logged registers') : t('Hakuna kumbukumbu za kila siku za mahudhurio', 'No daily attendance logs')}
          icon={Users}
          tone="accent"
          progress={presenceTrend.length > 0 ? summary.presenceRate : undefined}
          ratioLabel={presenceTrend.length > 0 ? t('Kuwepo', 'Presence') : undefined}
        />
        <KpiCard
          label={t("Wadaiwa wa ada", "Fee defaulters")}
          value={summary.defaulters}
          format={(value) => `${Math.round(value).toLocaleString('en-US')}`}
          caption={t(`Kati ya wanafunzi ${learners.length} waliosajiliwa`, `Of ${learners.length} enrolled learners`)}
          icon={Download}
          tone="amber"
        />
      </section>

      <section className="grid grid-cols-1 gap-4 xl:grid-cols-[1.6fr_1fr]">
        <RevenueChart transactions={ledger} />

        <div data-reveal className="min-w-0 rounded-xl border border-border bg-card p-4 sm:p-5">
          <h3 className="text-sm font-semibold text-foreground">{t("Mchanganyiko wa malipo", "Payment mix")}</h3>
          <p className="mt-0.5 text-xs text-muted-foreground">{t("Sehemu ya mlango kwa thamani iliyorekodiwa", "Gateway share by recorded value")}</p>
          {paymentMix.length === 0 ? (
            <EmptyState
              title={t("Hakuna miamala ya malipo bado", "No payment transactions yet")}
              description={t("Rekodi malipo lililothibitishwa kwenye Fedha kuona sehemu ya mlango.", "Record a confirmed payment in Finance to see gateway share.")}
            />
          ) : (
            <>
              <ChartFrame height={230} className="chart-series-focus mt-2 h-[230px] w-full">
                <ResponsiveContainer width="100%" height="100%">
                  <PieChart>
                    <Pie
                      data={paymentMix}
                      dataKey="value"
                      nameKey="name"
                      innerRadius="58%"
                      outerRadius="82%"
                      paddingAngle={3}
                      isAnimationActive={!reducedMotion}
                      animationDuration={DURATION.chart * 1000}
                      animationEasing={RECHARTS_EASE}
                    >
                      {paymentMix.map((entry, index) => (
                        <Cell
                          key={entry.name}
                          fill={PIE_COLORS[index % PIE_COLORS.length]}
                          stroke="transparent"
                          opacity={paymentFocus.opacityFor(entry.name)}
                          {...paymentFocus.bind(entry.name)}
                        />
                      ))}
                    </Pie>
                    <Tooltip
                      position={{ x: 0, y: 0 }}
                      wrapperStyle={{ transition: 'none', zIndex: 20 }}
                      content={<GlidingTooltip formatter={(value) => formatTZS(value)} />}
                    />
                  </PieChart>
                </ResponsiveContainer>
              </ChartFrame>
              <div className="flex flex-wrap justify-center gap-x-3 gap-y-1.5">
                {paymentMix.map((entry, index) => (
                  <button
                    key={entry.name}
                    type="button"
                    {...paymentFocus.bind(entry.name)}
                    className="flex items-center gap-1.5 rounded px-1 py-0.5 text-xs font-medium text-muted-foreground transition-opacity focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
                    style={{ opacity: paymentFocus.opacityFor(entry.name) }}
                  >
                    <span className="h-2 w-2 rounded-full" style={{ background: PIE_COLORS[index % PIE_COLORS.length] }} />
                    {entry.name}
                  </button>
                ))}
              </div>
            </>
          )}
        </div>
      </section>

      <section className="grid grid-cols-1 gap-4 xl:grid-cols-2">
        <div data-reveal className="min-w-0 rounded-xl border border-border bg-card p-4 sm:p-5">
          <div className="flex items-center justify-between gap-2">
            <div>
              <h3 className="text-sm font-semibold text-foreground">{t("Wastani wa alama kwa mkondo", "Average score by stream")}</h3>
              <p className="mt-0.5 text-xs text-muted-foreground">{t("Asilimia ya wastani ya mtihani kwa kila darasa", "Mean examination percentage per class")}</p>
            </div>
            <button
              type="button"
              onClick={exportRanking}
              disabled={exporting !== null || perLearner.length === 0}
              className="inline-flex min-h-10 shrink-0 items-center gap-1.5 rounded-lg border border-border bg-card px-3 text-xs font-medium text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
            >
              {exporting === 'ranking' ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : <Download className="h-3.5 w-3.5" />}
              {t('PDF ya Ushindani', 'Ranking PDF')}
            </button>
          </div>
          {classPerformance.length === 0 ? (
            <EmptyState
              title={t("Hakuna alama za mtihani zilizorekodiwa", "No examination marks recorded")}
              description={t("Weka alama kwenye Taaluma kuona ulinganishi wa alama za madarasa.", "Enter marks in Academics to see class score comparisons.")}
            />
          ) : (
            <ChartFrame height={260} className="mt-3 h-[260px] w-full">
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={classPerformance} margin={{ top: 8, right: 8, bottom: 0, left: -16 }}>
                  <CartesianGrid strokeDasharray="3 6" stroke="hsl(var(--border))" vertical={false} />
                  <XAxis
                    dataKey="className"
                    tick={{ fontSize: 11, fill: 'hsl(var(--muted-foreground))' }}
                    axisLine={false}
                    tickLine={false}
                  />
                  <YAxis
                    domain={[0, 100]}
                    tickFormatter={(v) => `${v}%`}
                    tick={{ fontSize: 11, fill: 'hsl(var(--muted-foreground))' }}
                    axisLine={false}
                    tickLine={false}
                    width={44}
                  />
                  <Tooltip
                    position={{ x: 0, y: 0 }}
                    wrapperStyle={{ transition: 'none', zIndex: 20 }}
                    content={<GlidingTooltip formatter={(value) => `${value}%`} />}
                    cursor={{ fill: 'hsl(var(--muted) / 0.4)' }}
                  />
                  <Bar
                    dataKey="average"
                    fill="hsl(var(--primary))"
                    isAnimationActive={false}
                    shape={(props: any) => <GrowingBar {...props} radius={6} />}
                  />
                </BarChart>
              </ResponsiveContainer>
            </ChartFrame>
          )}
        </div>

        <div data-reveal className="min-w-0 rounded-xl border border-border bg-card p-4 sm:p-5">
          <div className="flex items-center justify-between gap-2">
            <div>
              <h3 className="text-sm font-semibold text-foreground">{t("Mwenendo wa kuwepo", "Presence trend")}</h3>
              <p className="mt-0.5 text-xs text-muted-foreground">{t("Kiwango cha mahudhurio cha kila siku katika tarehe zilizorekodiwa", "Daily attendance rate across logged dates")}</p>
            </div>
            <button
              type="button"
              onClick={exportRegister}
              disabled={exporting !== null || learners.length === 0}
              className="inline-flex min-h-10 shrink-0 items-center gap-1.5 rounded-lg border border-border bg-card px-3 text-xs font-medium text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50"
            >
              {exporting === 'register' ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : <Download className="h-3.5 w-3.5" />}
              {t('PDF ya Sajili', 'Register PDF')}
            </button>
          </div>
          {presenceTrend.length === 0 ? (
            <EmptyState
              title={t("Hakuna kumbukumbu za mahudhurio za kila siku bado", "No daily attendance logs yet")}
              description={t("Wasilisha sajili za kila siku kwenye Mahudhurio kuchora mienendo ya kuwepo.", "Submit daily registers in Attendance to chart presence trends.")}
            />
          ) : (
            <MorphingChart
              className="mt-3"
              title={t("Mwenendo wa kuwepo", "Presence trend")}
              caption={t("Kiwango cha mahudhurio cha kila siku katika tarehe zilizorekodiwa", "Daily attendance rate across logged dates")}
              defaultShape="line"
              height={230}
              labels={presenceTrend.map((row) => row.label)}
              titles={presenceTrend.map((row) => row.label)}
              values={presenceTrend.map((row) => row.rate)}
              format={(value) => `${value.toFixed(1)}%`}
              formatAxis={(value) => `${Math.round(value)}%`}
            />
          )}
        </div>
      </section>
    </div>
  );
}
