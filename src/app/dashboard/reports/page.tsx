"use client";

/**
 * @fileOverview Reports centre, every "generate" action produces a real vector
 * PDF (letterhead + crest, metadata, summary cards, tables, signatures).
 */

import { useMemo, useState } from "react";
import Link from "next/link";
import { currencySpec } from "@/lib/money";
import { Card, CardContent } from "@/components/ui/card";
import { StatCard } from "@/components/admin/stat-card";
import { ChartPanel, FeesByClass, AttendanceByClass } from "@/components/admin/module-charts";
import { Button } from "@/components/ui/button";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { useToast } from "@/hooks/use-toast";
import { useAuth } from "@/hooks/use-auth";
import {
  GENERATED_DOCUMENTS,
  ROLE_LABEL,
  canGenerateDocument,
  canOpenDocument,
  type DocRole,
} from "@/lib/documents/registry";
import {
  DollarSign,
  GraduationCap,
  Package,
  Users,
  Download,
  FileText,
  Loader2,
  TrendingUp,
  AlertTriangle,
  History,
  Zap,
  ShieldCheck,
  Receipt,
  ClipboardList,
  IdCard,
  Building2,
  UtensilsCrossed,
} from "lucide-react";
import { Badge } from "@/components/ui/badge";
import { useFirestore, useCollection, useMemoFirebase } from "@/firebase";
import { collection, orderBy, query, limit, getDocsFromServer } from "firebase/firestore";
import {
  buildAttendanceRows,
  buildPerLearnerScores,
  buildReportPayload,
} from "@/lib/reports/builders";
import { DEMO_MODE } from '@/lib/demo/config';
import { buildExpenseRegisterReport } from '@/lib/finance/expense-report';
import type { ExpenseRow } from '@/lib/finance/expenses';
import { WaveSection } from '@/components/motion/wave-section';
import { useT } from "@/lib/i18n/locale-context";
import { ROLE_LABEL_SW } from "@/lib/documents/registry";

interface ReportItem {
  id: string;
  title: string;
  description: string;
  icon: React.ElementType;
  badge?: string;
}

const REPORT_SW: Record<string, { title: string; description: string }> = {
  "fee-ledger": { title: "Daftari la Kukusanya Ada", description: "Kila malipo yaliyorekodiwa na kitambulisho cha mlango, njia na hali ya kulinganisha." },
  "recorded-expenses": { title: "Sajili ya matumizi yaliyorekodiwa", description: "Maingizo mapya ya matumizi yaliyolipwa na kufutwa; hayajumuoshi maombi ya zamani ya fedha ndogo." },
  "expenditure": { title: "Maombi ya zamani ya fedha ndogo", description: "Maombi ya zamani ya fedha ndogo pekee; hadi rekodi 200, tofauti na sajili mpya." },
  defaulters: { title: "Sajili ya Wadaiwa wa Ada", description: "Salio la kulipwa kwa mpangilio wa merit, tayari kwa orodha ya mkusanyaji ada." },
  "class-rank": { title: "Ushindani wa Utendaji wa Darasa", description: "Wastani wa kikundi, darasa na hali ya ada kwa mpangilio wa merit." },
  "subject-analysis": { title: "Uchambuzi wa somo", description: "Wastani wa alama, kiwango cha kufaulu na mgawanyo wa madarasa kwa kila somo." },
  "master-sheet": { title: "Karata Kuu ya Madarasa", description: "Matriksi ya mlalo wa kila mwanafunzi dhidi ya kila somo lililotathminiwa." },
  "canteen-log": { title: "Kumbukumbu ya Matumizi ya Kantini", description: "Mauzo ya pochi bila pesa kwa mwanafunzi, kifaa na thamani." },
  "asset-register": { title: "Sajili ya Mali", description: "Daftari la ukaguzi lililothibitishwa la mali ya shule, hali na thamani ya kitabu." },
  "staff-attendance": { title: "Muhtasari wa Wafanyakazi", description: "Orodha ya wafanyakazi na idara, mawasiliano na hali ya ajira." },
  "student-attendance": { title: "Sajili ya Mahudhurio ya Wanafunzi", description: "Kuwepo, kuchelewa na ukosefu wa kila mwanafunzi wakati wa muhula." },
};

const PRINTABLE_SW: Record<string, { title: string; detail: string }> = {
  ranking: { title: "Ushindani wa merit wa darasa", detail: "Wastani wa kikundi, madarasa na hali ya ada kwa mpangilio wa merit." },
  register: { title: "Sajili ya mahudhurio", detail: "Kuwepo, kuchelewa na ukosefu wa kila mwanafunzi wakati wa muhula." },
  statements: { title: "Taarifa za ada (8 za juu)", detail: "Taarifa tayari kwa mkusanyaji ada kwa salio kubwa la kulipwa." },
  ids: { title: "Vitambulisho vya wanafunzi", detail: "Karata ya A4 yenye alama za kukata, nembo na QR ya kitambulisho." },
};

const SAMPLE_SW: Record<string, string> = {
  "Fee statement": "Taarifa ya ada",
  "Report card": "Karata ya ripoti",
  Ranking: "Ushindani",
  Register: "Sajili",
  "ID sheet": "Karata ya kitambulisho",
  Timetable: "Ratiba",
  "Ledger report": "Ripoti ya daftari",
};

const financialReports: ReportItem[] = [
  { id: "fee-ledger", title: "Fee Collection Ledger", description: "Every captured payment with gateway reference, method and reconciliation status.", icon: DollarSign },
  { id: "recorded-expenses", title: "Recorded expense register", description: "New paid-expense entries and voids; excludes legacy petty-cash requests.", icon: TrendingUp },
  { id: "expenditure", title: "Legacy petty-cash requests", description: "Older petty-cash requests only; up to 200 records, separate from the new register.", icon: TrendingUp },
  { id: "defaulters", title: "Fee Defaulters Register", description: "Outstanding balances in merit order, ready for the bursar's recovery list.", icon: AlertTriangle },
];

const academicReports: ReportItem[] = [
  { id: "class-rank", title: "Class Performance Ranking", description: "Cohort averages, division and fee status in merit order.", icon: GraduationCap },
  { id: "subject-analysis", title: "Subject analysis", description: "Mean score, pass rate and grade spread for every subject.", icon: FileText },
  { id: "master-sheet", title: "Master Grade Sheet", description: "Landscape matrix of every learner against every assessed subject.", icon: ClipboardList, badge: "A4 landscape" },
];

const operationsReports: ReportItem[] = [
  { id: "canteen-log", title: "Canteen Usage Log", description: "Cashless wallet sales by learner, item and value.", icon: UtensilsCrossed },
  { id: "asset-register", title: "Asset Register", description: "Verified audit ledger of school property, condition and book value.", icon: Package },
];

const adminReports: ReportItem[] = [
  { id: "staff-attendance", title: "Staff Establishment Summary", description: "Personnel roster with department, contact and employment state.", icon: Users },
  { id: "student-attendance", title: "Student Attendance Register", description: "Per-learner presence, lateness and absence over the term.", icon: Building2 },
];


export default function ReportsPage() {
  const { toast } = useToast();
  const t = useT();
  const [loadingId, setLoadingId] = useState<string | null>(null);
  const db = useFirestore();

  const studentsQuery = useMemoFirebase(
    () => query(collection(db, "schools", "school-001", "students"), orderBy("name", "asc")),
    [db]
  );
  const { data: students } = useCollection<any>(studentsQuery);

  const gradesQuery = useMemoFirebase(
    () => query(collection(db, "schools", "school-001", "grades"), limit(3000)),
    [db]
  );
  const { data: grades } = useCollection<any>(gradesQuery);

  const attendanceQuery = useMemoFirebase(
    () => query(collection(db, "schools", "school-001", "attendance"), limit(1500)),
    [db]
  );
  const { data: attendance } = useCollection<any>(attendanceQuery);

  const transactionsQuery = useMemoFirebase(
    () => query(collection(db, "schools", "school-001", "transactions"), orderBy("createdAt", "desc"), limit(240)),
    [db]
  );
  const { data: transactions } = useCollection<any>(transactionsQuery);

  const pettyQuery = useMemoFirebase(
    () => query(collection(db, "schools", "school-001", "petty_cash"), limit(200)),
    [db]
  );
  const { data: petty } = useCollection<any>(pettyQuery);

  const canteenQuery = useMemoFirebase(
    () => query(collection(db, "schools", "school-001", "canteen_sales"), limit(300)),
    [db]
  );
  const { data: canteen } = useCollection<any>(canteenQuery);

  const assetsQuery = useMemoFirebase(
    () => query(collection(db, "schools", "school-001", "assets"), limit(300)),
    [db]
  );
  const { data: assets } = useCollection<any>(assetsQuery);

  const staffQuery = useMemoFirebase(
    () => query(collection(db, "schools", "school-001", "staff"), limit(200)),
    [db]
  );
  const { data: staff } = useCollection<any>(staffQuery);

  const learners = (students || []) as any[];
  const ledger = (transactions || []) as any[];
  const gradeRows = (grades || []) as any[];
  const attendanceRows = (attendance || []) as any[];

  const totalCollected = learners.reduce((sum, student) => sum + Number(student.totalPaid || 0), 0);
  const totalOutstanding = learners.reduce((sum, student) => sum + Number(student.balance || 0), 0);
  const collectionRate =
    totalCollected + totalOutstanding > 0
      ? Math.round((totalCollected / (totalCollected + totalOutstanding)) * 100)
      : 0;

  const overallPassRate = gradeRows.length > 0
    ? gradeRows.filter((row) => Number(row.score) >= 45).length / gradeRows.length * 100
    : 0;

  const perLearnerScores = useMemo(
    () => buildPerLearnerScores(learners, gradeRows),
    [learners, gradeRows]
  );

  const reportData = useMemo(
    () => ({
      learners,
      ledger,
      gradeRows,
      attendanceRows,
      petty: (petty || []) as any[],
      canteen: (canteen || []) as any[],
      assets: (assets || []) as any[],
      staff: (staff || []) as any[],
      perLearnerScores,
      collectionRate,
    }),
    [learners, ledger, gradeRows, attendanceRows, petty, canteen, assets, staff, perLearnerScores, collectionRate]
  );

  const buildRankingRows = () =>
    perLearnerScores.map((row, index) => ({ ...row, rank: index + 1 }));

  const attendanceSummary = () => buildAttendanceRows(learners, attendanceRows);

  const generate = async (report: ReportItem) => {
    setLoadingId(report.id);
    try {
      if (report.id === "recorded-expenses") {
        // Fetch both collections at export time. In live mode server reads fail
        // rather than silently exporting incomplete cached data.
        const [expensesSnap, voidsSnap] = await Promise.all([
          getDocsFromServer(collection(db, "schools", "school-001", "expense_entries")),
          getDocsFromServer(collection(db, "schools", "school-001", "expense_voids")),
        ])
        const expenses = expensesSnap.docs.map(d => ({ ...d.data(), id: d.id })) as ExpenseRow[]
        const payload = buildExpenseRegisterReport(expenses, new Set(voidsSnap.docs.map(d => d.id)), new Date(), DEMO_MODE)
        const { downloadTabularReport } = await import("@/lib/pdf/tabular-report")
        await downloadTabularReport(payload, `recorded-expenses-${new Date().toISOString().slice(0, 10)}.pdf`)
      } else if (report.id === "class-rank") {
        const { downloadClassRanking } = await import("@/lib/pdf/class-report");
        const rows = buildRankingRows();
        if (rows.length === 0) throw new Error(t("Hakuna rekodi za tathmini zilizopatikana kwa muhula huu.", "No assessment records found for this term."));
        await downloadClassRanking(rows, { term: "Term 2", academicYear: "2026", className: "All streams" });
      } else if (report.id === "student-attendance") {
        const { downloadAttendanceRegister } = await import("@/lib/pdf/class-report");
        await downloadAttendanceRegister(attendanceSummary(), {
          className: "All streams",
          from: new Date(Date.now() - 90 * 86_400_000).toLocaleDateString("en-GB"),
          to: new Date().toLocaleDateString("en-GB"),
        });
      } else {
        const { downloadTabularReport } = await import("@/lib/pdf/tabular-report");
        const payload = buildReportPayload(report.id, reportData);
        if (!payload) throw new Error(t("Ripoti hii bado hajasaniidwa.", "This report is not configured yet."));
        const fileName = `${report.id}-${new Date().toISOString().slice(0, 10)}.pdf`;
        await downloadTabularReport(payload, fileName);
      }
      toast({
        title: t(`${report.title} tayari`, `${report.title} ready`),
        description: t("PDF ya vector imetengenezwa · karatasi ya barua, nembo na maandishi yanayochaguliwa.", "Vector PDF generated · letterhead, crest and selectable text."),
      });
    } catch (error) {
      toast({
        variant: "destructive",
        title: t(`${report.title} imeshindwa`, `${report.title} failed`),
        description: error instanceof Error ? error.message : t("Hitilafu isiyotarajiwa ya kuhifadhi", "Unexpected export error"),
      });
    } finally {
      setLoadingId(null);
    }
  };

  const { role: authRole, canAccess } = useAuth();
  const CURRENCY = currencySpec();
  const role = (authRole ?? null) as DocRole | null;

  const printables = [
    {
      id: "ranking",
      title: t("Ushindani wa merit wa darasa", "Class merit ranking"),
      detail: t("Wastani wa kikundi, madarasa na hali ya ada kwa mpangilio wa merit.", "Cohort averages, divisions and fee status in merit order."),
      icon: GraduationCap,
      run: async () => {
        const { downloadClassRanking } = await import("@/lib/pdf/class-report");
        return downloadClassRanking(buildRankingRows(), { term: "Term 2", academicYear: "2026", className: "All streams" });
      },
    },
    {
      id: "register",
      title: t("Sajili ya mahudhurio", "Attendance register"),
      detail: t("Kuwepo, kuchelewa na ukosefu wa kila mwanafunzi wakati wa muhula.", "Per-learner presence, lateness and absence over the term."),
      icon: ClipboardList,
      run: async () => {
        const { downloadAttendanceRegister } = await import("@/lib/pdf/class-report");
        return downloadAttendanceRegister(attendanceSummary(), {
          className: "All streams",
          from: new Date(Date.now() - 90 * 86_400_000).toLocaleDateString("en-GB"),
          to: new Date().toLocaleDateString("en-GB"),
        });
      },
    },
    {
      id: "statements",
      title: t("Taarifa za ada (8 za juu)", "Fee statements (top 8)"),
      detail: t("Taarifa tayari kwa mkusanyaji ada kwa salio kubwa la kulipwa.", "Bursar-ready statements for the largest outstanding balances."),
      icon: Receipt,
      run: async () => {
        const { downloadFeeStatement } = await import("@/lib/pdf/fee-statement");
        const debtors = [...learners]
          .filter((learner) => Number(learner.balance ?? 0) > 0)
          .sort((a, b) => Number(b.balance ?? 0) - Number(a.balance ?? 0))
          .slice(0, 8);
        for (const learner of debtors) {
          await downloadFeeStatement(learner, ledger.filter((row) => row.studentId === learner.id), {
            term: "Term 2",
            academicYear: "2026",
          });
        }
      },
    },
    {
      id: "ids",
      title: t("Vitambulisho vya wanafunzi", "Learner ID cards"),
      detail: t("Karata ya A4 yenye alama za kukata, nembo na QR ya kitambulisho.", "A4 sheet with crop marks, crest and learner ID QR."),
      icon: IdCard,
      run: async () => {
        const { downloadIdCards } = await import("@/lib/pdf/id-card");
        return downloadIdCards(learners.slice(0, 12));
      },
    },
  ];

  const allowedPrintables = printables.filter((job) => canGenerateDocument(role, job.id));

  const runPrintable = async (job: (typeof printables)[number]) => {
    if (!canGenerateDocument(role, job.id)) {
      const policy = GENERATED_DOCUMENTS[job.id];
      toast({
        variant: "destructive",
        title: t("Si hati yako ya kutengeneza", "Not your document to build"),
        description: t(`“${job.title}” ina ${policy?.reason.toLowerCase() ?? "data zilizozuiwa"}, hivyo ibaki kwa ${(policy?.roles ?? [])
          .map((allowed) => ROLE_LABEL_SW[allowed] ?? ROLE_LABEL[allowed])
          .join(", ")}.`, `“${job.title}” carries ${policy?.reason.toLowerCase() ?? "restricted data"}, so it stays with ${(policy?.roles ?? [])
          .map((allowed) => ROLE_LABEL[allowed])
          .join(", ")}.`),
      });
      return;
    }
    setLoadingId(job.id);
    try {
      await job.run();
      toast({ title: t(`${job.title} tayari`, `${job.title} ready`), description: t("PDF ya vector imepakuliwa.", "Vector PDF downloaded.") });
    } catch (error) {
      toast({
        variant: "destructive",
        title: t(`${job.title} imeshindwa`, `${job.title} failed`),
        description: error instanceof Error ? error.message : t("Hitilafu isiyotarajiwa ya kuhifadhi", "Unexpected export error"),
      });
    } finally {
      setLoadingId(null);
    }
  };

  const renderReportList = (reports: ReportItem[]) => (
    <div className="grid gap-3 md:grid-cols-2">
      {reports.map((report) => (
        <Card key={report.id} className="rounded-xl border border-border bg-card">
          <CardContent className="flex items-start gap-3.5 p-4 sm:p-5">
            <span className="grid h-9 w-9 shrink-0 place-items-center rounded-lg bg-primary/10 text-primary" aria-hidden="true">
              <report.icon className="h-4 w-4" />
            </span>
            <div className="min-w-0 flex-1">
              <div className="flex flex-wrap items-center gap-2">
                <h3 className="text-sm font-semibold text-foreground">{t(REPORT_SW[report.id]?.title ?? report.title, report.title)}</h3>
                {report.badge && (
                  <span className="rounded-md border border-border bg-muted px-2 py-0.5 text-[11px] font-medium text-muted-foreground">
                    {report.badge}
                  </span>
                )}
              </div>
              <p className="mt-1 mb-3 text-xs leading-relaxed text-muted-foreground">{t(REPORT_SW[report.id]?.description ?? report.description, report.description)}</p>
              <Button
                size="sm"
                variant="outline"
                onClick={() => generate(report)}
                disabled={loadingId === report.id}
                className="min-h-10 rounded-lg px-3.5 text-xs font-medium"
              >
                {loadingId === report.id ? (
                  <Loader2 className="mr-1.5 h-3.5 w-3.5 animate-spin" />
                ) : (
                  <Download className="mr-1.5 h-3.5 w-3.5" />
                )}
                {loadingId === report.id ? t("Inatengeneza PDF...", "Building PDF...") : t("Tengeneza PDF", "Generate PDF")}
              </Button>
            </div>
          </CardContent>
        </Card>
      ))}
    </div>
  );

  return (
    <div className="mx-auto max-w-[1440px] space-y-5 px-4 py-5 font-body sm:px-6 lg:px-8">
      <WaveSection as="div" className="flex flex-col items-start justify-between gap-4 border-b border-border pb-4 sm:flex-row sm:items-end">
        <div className="min-w-0">
          <h1 data-wave="heading" className="font-headline text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            {t("Kituo cha Ripoti", "Reports Center")}
          </h1>
          <p data-wave="subcopy" className="mt-1 text-sm text-muted-foreground">
            {t("Tengeneza nyaraka za PDF za vector na karatasi ya barua ya shule na maandishi yanayochaguliwa.", "Generate vector PDF documents with school letterhead and selectable text.")}
          </p>
        </div>
        {canAccess('audit') ? (
          <Button asChild variant="outline" className="min-h-11 rounded-lg px-4 text-sm font-medium">
            <Link href="/dashboard/audit">
              <History className="mr-2 h-4 w-4" /> {t("Njia ya ukaguzi", "Audit trail")}
            </Link>
          </Button>
        ) : null}
      </WaveSection>

      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
        <StatCard
          index={0}
          label={t("Jumla ya kukusanya ada", "Total fee collection")}
          value={totalCollected}
          prefix={`${CURRENCY.code} `}
          tone="primary"
          icon={DollarSign}
          progress={collectionRate}
          ratioLabel={t("Imekusanywa", "Collected")}
          sub={t(`${collectionRate}% ya ada zilizobebwa`, `${collectionRate}% of billed fees`)}
        />
        <StatCard
          index={1}
          label={t("Kiwango cha jumla cha kufaulu", "Overall pass rate")}
          value={overallPassRate}
          format={(n) => n.toFixed(1)}
          suffix="%"
          emptyLabel={gradeRows.length === 0 ? t('Hakuna alama', 'No marks') : undefined}
          tone="emerald"
          icon={GraduationCap}
          progress={gradeRows.length > 0 ? overallPassRate : undefined}
          ratioLabel={gradeRows.length > 0 ? t('Kiwango cha kufaulu', 'Pass rate') : undefined}
          sub={gradeRows.length > 0 ? t(`${gradeRows.length} alama zilizorekodiwa`, `${gradeRows.length} recorded marks`) : t('Ongeza alama kwenye Taaluma', 'Add marks in Academics')}
        />
        <StatCard
          index={2}
          label={t("Bado haijalipwa", "Still outstanding")}
          value={totalOutstanding}
          prefix={`${CURRENCY.code} `}
          tone={totalOutstanding > 0 ? 'amber' : 'emerald'}
          icon={Receipt}
          className="col-span-2 sm:col-span-1"
          sub={t(`${learners.filter((l) => Number(l.balance) > 0).length} wanafunzi wana salio`, `${learners.filter((l) => Number(l.balance) > 0).length} learners carry a balance`)}
        />
      </div>

      <div className="grid gap-4 lg:grid-cols-2">
        <ChartPanel title={t("Iliyokusanywa dhidi ya inayodaiwa", "Collected against owed")} hint={t("Kwa kila darasa, kutoka sajili halisi.", "Per class, from the live register.")} data-reveal>
          <FeesByClass students={learners} />
        </ChartPanel>
        <ChartPanel title={t("Kuwepo kwa darasa", "Presence by class")} hint={t("Kutoka sajili iliyorekodiwa.", "From the recorded register.")} data-reveal>
          <AttendanceByClass students={attendanceRows.length > 0 ? learners : []} />
        </ChartPanel>
      </div>

      <div className="space-y-3">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="text-base font-semibold tracking-tight text-foreground">
              {t("Nyaraka za shule zinazochapishwa", "Printable school documents")}
            </h2>
            <p className="text-xs text-muted-foreground">
              {t("Hujengwa upande wa mteja kama faili za PDF za kawaida zenye maandishi yanayochaguliwa.", "Built client-side as standard PDF files with selectable text.")}
            </p>
          </div>
        </div>

        <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
          {allowedPrintables.map((job) => (
            <div key={job.id} className="flex flex-col gap-3 rounded-xl border border-border bg-card p-4">
              <div className="flex items-start gap-3">
                <span className="grid h-9 w-9 shrink-0 place-items-center rounded-lg bg-primary/10 text-primary">
                  <job.icon className="h-4 w-4" />
                </span>
                <div className="min-w-0">
                  <p className="text-sm font-semibold text-foreground">{t(PRINTABLE_SW[job.id]?.title ?? job.title, job.title)}</p>
                  <p className="mt-1 text-xs leading-relaxed text-muted-foreground">{t(PRINTABLE_SW[job.id]?.detail ?? job.detail, job.detail)}</p>
                </div>
              </div>
              <Button
                size="sm"
                onClick={() => runPrintable(job)}
                disabled={loadingId !== null}
                className="mt-auto min-h-10 w-full rounded-lg bg-primary text-xs font-medium text-primary-foreground hover:bg-primary/90"
              >
                {loadingId === job.id ? <Loader2 className="mr-1.5 h-3.5 w-3.5 animate-spin" /> : <Download className="mr-1.5 h-3.5 w-3.5" />}
                {loadingId === job.id ? t("Inatengeneza...", "Building...") : t("Pakua PDF", "Download PDF")}
              </Button>
            </div>
          ))}
        </div>

        {allowedPrintables.length < printables.length && (
          <p className="flex items-start gap-2 rounded-lg border border-border bg-muted/40 px-3 py-2 text-xs leading-relaxed text-muted-foreground">
            <ShieldCheck className="mt-0.5 h-4 w-4 shrink-0 text-primary" />
            {t(`${printables.length - allowedPrintables.length} ya wasanidi hawa wamefichwa kwa wadhifa wako`, `${printables.length - allowedPrintables.length} of these builders are hidden for your role`)}
            ({role ? ROLE_LABEL_SW[role] ?? ROLE_LABEL[role] : t("mgeni", "guest")}). {t("Taarifa za ada zinahitaji ruhusa ya fedha, na karata za kitambulisho zinahitaji msimamizi.", "Fee statements require finance access, and ID sheets require an administrator.")}
          </p>
        )}

        <div className="flex flex-wrap items-center gap-2 pt-1">
          <span className="text-xs font-medium text-muted-foreground">{t("Violezo vya rejea:", "Reference samples:")}</span>
          {[
            { file: "fee-statement.pdf", label: "Fee statement" },
            { file: "report-card.pdf", label: "Report card" },
            { file: "class-ranking.pdf", label: "Ranking" },
            { file: "attendance-register.pdf", label: "Register" },
            { file: "learner-id-cards.pdf", label: "ID sheet" },
            { file: "timetable.pdf", label: "Timetable" },
            { file: "reports/fee-ledger.pdf", label: "Ledger report" },
          ].map((sample) => {
            const allowed = canOpenDocument(role, sample.file);
            return allowed ? (
              <a
                key={sample.file}
                href={`/printables/${sample.file}`}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex min-h-9 items-center rounded-lg border border-border bg-card px-2.5 text-xs font-medium text-foreground transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
              >
                {t(SAMPLE_SW[sample.label] ?? sample.label, sample.label)}
              </a>
            ) : (
              <span
                key={sample.file}
                title={t("Imezuiwa kwa wadhifa mwingine", "Restricted to another role")}
                className="inline-flex min-h-9 items-center gap-1 rounded-lg border border-dashed border-border px-2.5 text-xs font-medium text-muted-foreground"
              >
                <ShieldCheck className="h-3 w-3" />
                {t(SAMPLE_SW[sample.label] ?? sample.label, sample.label)}
              </span>
            );
          })}
        </div>
      </div>

      <Tabs defaultValue="financial" className="px-1 space-y-6">
        <TabsList className="bg-muted/40 p-1.5 rounded-2xl w-full flex h-auto border border-border/60 overflow-x-auto gap-1">
          <TabsTrigger value="financial" className="rounded-xl font-semibold text-[12px] flex-1 py-3">{t("Fedha", "Financial")}</TabsTrigger>
          <TabsTrigger value="academic" className="rounded-xl font-semibold text-[12px] flex-1 py-3">{t("Taaluma", "Academic")}</TabsTrigger>
          <TabsTrigger value="operations" className="rounded-xl font-semibold text-[12px] flex-1 py-3">{t("Uendeshaji", "Operations")}</TabsTrigger>
          <TabsTrigger value="admin" className="rounded-xl font-semibold text-[12px] flex-1 py-3">{t("Utawala", "Admin")}</TabsTrigger>
        </TabsList>

        <TabsContent value="financial" className="mt-4 animate-in fade-in slide-in-from-bottom-2 duration-300">
          {renderReportList(financialReports)}
        </TabsContent>
        <TabsContent value="academic" className="mt-4 animate-in fade-in slide-in-from-bottom-2 duration-300">
          {renderReportList(academicReports)}
        </TabsContent>
        <TabsContent value="operations" className="mt-4 animate-in fade-in slide-in-from-bottom-2 duration-300">
          {renderReportList(operationsReports)}
        </TabsContent>
        <TabsContent value="admin" className="mt-4 animate-in fade-in slide-in-from-bottom-2 duration-300">
          {renderReportList(adminReports)}
        </TabsContent>
      </Tabs>
    </div>
  );
}
