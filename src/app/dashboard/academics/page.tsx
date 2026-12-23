"use client"

import * as React from "react"
import { useState, useMemo, useEffect } from "react"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import { Badge } from "@/components/ui/badge"
import { StatusBadge } from "@/components/ui/status-badge"
import { Button } from "@/components/ui/button"
import {
  Search,
  Loader2,
  Database,
  ChevronRight,
  GraduationCap,
  Trophy,
  FileText,
  TrendingUp,
  Filter,
  Download,
  Upload,
  Users,
  Target,
  ClipboardCheck,
  CheckCircle2,
  AlertTriangle
} from "lucide-react"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog"
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue
} from "@/components/ui/select"
import { useToast } from "@/hooks/use-toast"
import { useFirestore, useCollection, useMemoFirebase, useDoc } from "@/firebase"
import { collection, query, orderBy, doc, where, addDoc, serverTimestamp, getDocs, getDoc } from "firebase/firestore"
import { getCSEEGrade, calculateCSEEDivision, calculateClassRankings, analyzeSubjectPerformance, type SubjectGrade } from "@/lib/necta-logic"
import { cn } from "@/lib/utils"
import type { Student } from "@/types/student"
import type { GradeRecord } from "@/types/grade"
import { SUBJECTS_SECONDARY } from "@/data/fixtures/tanzanian-names"
import { resolveLevel } from "@/lib/academics/config"
import { useSchoolLevel } from "@/lib/academics/use-school-level"
import { AnimatedNumber } from "@/components/ui/animated-number"
import { StatCard } from "@/components/admin/stat-card"
import { ChartPanel, SubjectAverages, DivisionSpread } from "@/components/admin/module-charts"
import { SegmentedProgress } from "@/components/ui/progress"
import { useAuth } from "@/hooks/use-auth"
import { canTeach, saveAssessment, type TeachingAssignment } from "@/lib/academics/assignments"
import { reviewGradeRecords } from "@/lib/academics/grade-review"
import { DuplicateGradeReview } from "@/components/staff/duplicate-grade-review"
import { CorrectionHistory } from "@/components/academics/correction-history"
import { marksTemplateRows, parseMarks, type MarkParseResult } from "@/lib/academics/marks-import"
import { WaveSection } from '@/components/motion/wave-section';
import { useT } from '@/lib/i18n/locale-context';

export default function AcademicsPage() {
  const { toast } = useToast()
  const t = useT()
  const db = useFirestore()
  const { user, role } = useAuth()
  const isAdmin = role === 'ADMIN' || role === 'SUPER_ADMIN'
  const isTeacher = role === 'TEACHER'
  const assignmentsQuery = useMemoFirebase(() => isTeacher && user ? query(collection(db, 'schools', 'school-001', 'staff', user.uid, 'teachingAssignments')) : null, [db, isTeacher, user])
  const { data: assignments, isLoading: assignmentsLoading, error: assignmentsError } = useCollection<TeachingAssignment>(assignmentsQuery)

  const level = useSchoolLevel()
  // UI State
  const [searchTerm, setSearchTerm] = useState("")
  const [activeClass, setActiveClass] = useState("Form 4")
  // Follow the school's own tiers: a Primary demo lands on Standard 7 and an
  // A-Level demo on Form 6; the O-Level default stays Form 4.
  useEffect(() => {
    if (!level.tiers.includes(activeClass)) setActiveClass(level.tiers[level.tiers.length - 1])
  }, [level, activeClass])
  // Grading columns follow the school's level: the demo's ten taught O-Level
  // subjects stay as-is; Primary grades the PSLE set, A-Level GS + principals.
  const gradingSubjects: string[] = level.id === 'o_level' ? SUBJECTS_SECONDARY : [...level.subjects]
  const [activeTerm, setActiveTerm] = useState("Term 2")
  const [activeExam, setActiveExam] = useState("Annual")
  // A stable initial value avoids server/client hydration differences; after
  // mounting, use the browser year until the user selects another year.
  const [activeYear, setActiveYear] = useState("2026")
  useEffect(() => {
    const year = new Date().getFullYear()
    if (year >= 2000 && year <= 2100) setActiveYear(String(year))
  }, [])
  const [gradingStudent, setGradingStudent] = useState<Student | null>(null)
  const [isSaving, setIsSaving] = useState(false)
  const [isExporting, setIsExporting] = useState<string | null>(null)
  const [importOpen, setImportOpen] = useState(false)
  const [importing, setImporting] = useState(false)
  const [importFileName, setImportFileName] = useState<string | null>(null)
  const [importResult, setImportResult] = useState<MarkParseResult | null>(null)

  // Data Fetching
  const studentsQuery = useMemoFirebase(() => query(collection(db, "schools", "school-001", "students"), orderBy("name", "asc")), [db])
  const { data: students, isLoading: studentsLoading } = useCollection<Student>(studentsQuery)

  const gradesQuery = useMemoFirebase(() =>
    query(
      collection(db, "schools", "school-001", "grades"),
      where("term", "==", activeTerm),
      where("examType", "==", activeExam)
    ), [db, activeTerm, activeExam])
  const { data: grades, isLoading: gradesLoading, error: gradesError } = useCollection<GradeRecord>(gradesQuery)

  const scopedGrades = useMemo(() => (grades ?? []).filter(g => g.academicYear === activeYear), [grades, activeYear])
  const gradeReview = useMemo(() => reviewGradeRecords(grades ?? [], new Set((students ?? []).filter(s => s.class === activeClass).map(s => s.id)), activeYear), [grades, students, activeClass, activeYear])
  const hasDuplicateMarks = gradeReview.duplicates.length > 0 || gradeReview.missingYear.length > 0


  // Filtered Students for the Ledger
  const filteredStudents = useMemo(() => {
    if (!students) return []
    return students.filter(s =>
      s.class === activeClass && (
        s.name.toLowerCase().includes(searchTerm.toLowerCase()) ||
        s.id.toLowerCase().includes(searchTerm.toLowerCase())
      )
    )
  }, [searchTerm, students, activeClass])

  // Process Rankings
  const rankings = useMemo(() => {
    if (!students || !grades || hasDuplicateMarks) return []

    const studentsInClass = students.filter(s => s.class === activeClass)
    const rankingInput = studentsInClass.map(s => {
      const studentGrades = scopedGrades.filter(g => g.studentId === s.id)
      const subjects: SubjectGrade[] = studentGrades.map(g => {
        const necta = getCSEEGrade(g.score)
        return { subject: g.subject, score: g.score, grade: necta.grade, points: necta.points }
      })
      return { id: s.id, name: s.name, subjects }
    }).filter(r => r.subjects.length > 0)

    return calculateClassRankings(rankingInput)
  }, [students, grades, scopedGrades, activeClass, hasDuplicateMarks])

  // Process Subject Performance
  const subjectPerformance = useMemo(() => {
    if (!grades || !students || hasDuplicateMarks) return []

    const studentsInClassIds = students.filter(s => s.class === activeClass).map(s => s.id)
    const classGrades = scopedGrades.filter(g => studentsInClassIds.includes(g.studentId))

    return gradingSubjects.map(subject => {
      const subGrades = classGrades.filter(g => g.subject === subject).map(g => {
        const necta = getCSEEGrade(g.score)
        return { subject: g.subject, score: g.score, grade: necta.grade, points: necta.points }
      })

      if (subGrades.length === 0) return null
      const stats = analyzeSubjectPerformance(subGrades)
      return { subject, ...stats }
    }).filter(Boolean)
  }, [grades, scopedGrades, students, activeClass, hasDuplicateMarks])

  const classPerformance = (subjectPerformance ?? []) as Array<{
    subject: string; averageScore: number; passRate: number; totalStudents: number;
  }>;
  const markedCandidates = rankings.length;
  const classAverage = classPerformance.length > 0
    ? classPerformance.reduce((sum, p) => sum + p.averageScore, 0) / classPerformance.length
    : 0;
  const classPassRate = classPerformance.length > 0
    ? classPerformance.reduce((sum, p) => sum + p.passRate, 0) / classPerformance.length
    : 0;
  const divisionOne = rankings.filter((r: any) => String(r.division) === 'I').length;

  const handleSaveGrade = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    if (!gradingStudent) return

    setIsSaving(true)
    const formData = new FormData(e.currentTarget)
    const score = parseFloat(formData.get("score") as string)
    const subject = formData.get("subject") as string

    if (!Number.isFinite(score) || score < 0 || score > 100) {
      toast({ variant: "destructive", title: t("Alama isiyo sahihi", "Invalid Score"), description: t("Lazima iwe kati ya 0 na 100.", "Score must be between 0 and 100.") })
      setIsSaving(false)
      return
    }

    try {
      if (!user || (!isAdmin && (!isTeacher || assignmentsLoading || assignmentsError || !canTeach(assignments ?? [], gradingStudent.class, subject)))) throw new Error(t('Hujapangwa kwenye darasa na somo hili.', 'You are not assigned to this class and subject.'))
      if (gradesLoading || gradesError || !grades) throw new Error(t('Alama za sasa hazikupakikwa. Jaribu tena kabla ya kurekodi alama.', 'The current marks could not be loaded. Try again before recording a mark.'))
      if (grades.some(g => g.studentId === gradingStudent.id && g.subject === subject && (!g.academicYear || g.academicYear === activeYear))) throw new Error(t('Alama ya somo na mtihani huu tayari ipo. Omba msimamizi aikague.', 'A mark for this subject and exam already exists. Ask an administrator to review it.'))
      const identitySnap = await getDoc(doc(db, "schools", "school-001", "config", "identity"))
      await saveAssessment(db, { studentId: gradingStudent.id, className: gradingStudent.class, subject, score, term: activeTerm, examType: activeExam, year: activeYear, actorUid: user.uid, level: resolveLevel(identitySnap.exists() ? identitySnap.data() : undefined).id })
      toast({ title: t("Tathmini imerekodiwa", "Assessment recorded"), description: t(`Alama imeongezwa kwa ${gradingStudent.name}.`, `Mark added for ${gradingStudent.name}.`) })
      setGradingStudent(null)
    } catch (err) {
      toast({ variant: "destructive", title: t("Imeshindwa kuhifadhi alama", "Could not save mark"), description: err instanceof Error ? err.message : t("Angalia muunganisho na ruhusa zako.", "Check your connection and permissions.") })
    } finally {
      setIsSaving(false)
    }
  }

  const handleExportReport = async (student: Student) => {
    setIsExporting(student.id)
    try {
      if (gradesLoading || gradesError || !grades) throw new Error(t('Alama hazipatikani. Jaribu tena.', 'Marks are not available. Try again.'))
      if (grades.some(g => g.studentId === student.id && !g.academicYear)) throw new Error(t('Baadhi ya alama hazina mwaka wa masomo. Omba msimamizi aiziangalie kabla ya kuhifadhi.', 'Some marks have no academic year. Ask an administrator to review them before exporting.'))
      const rows = grades.filter(g => g.studentId === student.id && g.academicYear === activeYear)
      const bySubject = new Map<string, number>()
      for (const row of rows) {
        if (bySubject.has(row.subject)) throw new Error(t('Zimepatikana alama zilizorudia kwa mtihani huu. Zitatue kabla ya kuhifadhi ripoti.', 'Duplicate marks found for this exam. Resolve them before exporting a report.'))
        bySubject.set(row.subject, row.score)
      }

      if (bySubject.size === 0) {
        toast({
          variant: "destructive",
          title: t("Bado hakuna tathmini", "No assessments yet"),
          description: t(`Rekodi alama za somo kwa ${student.name} kabla ya kutoa karata ya ripoti.`, `Record subject scores for ${student.name} before issuing a report card.`),
        })
        return
      }

      const { downloadReportCard } = await import("@/lib/pdf/report-card")
      const identitySnap = await getDoc(doc(db, "schools", "school-001", "config", "identity"))
      await downloadReportCard({
        student: {
          id: student.id,
          name: student.name,
          className: student.class,
          admissionNumber: (student as any).admissionNumber ?? student.id,
          gender: student.gender,
        },
        level: resolveLevel(identitySnap.exists() ? identitySnap.data() : undefined).id,
        grades: Array.from(bySubject.entries()).map(([subject, score]) => ({ subject, score })),
        term: `${activeTerm} · ${activeExam}`,
        academicYear: activeYear,

      })
      toast({
        title: t("PDF ya karata ya ripoti tayari", "Report card PDF ready"),
        description: t(`${student.name} · mtihani uliochaguliwa pekee. Darasa halihesabiwi.`, `${student.name} · selected exam only. Division is not calculated.`),
      })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Kuhifadhi kumeshindwa", "Export Failed"), description: err.message || t("Hakuna data ya tathmini iliyopatikana.", "No assessment data found.") })
    } finally {
      setIsExporting(null)
    }
  }

  const handleExportWord = async (student: Student) => {
    setIsExporting(student.id)
    try {
      const [{ buildReportCardData }, { exportReportCardToWord }] = await Promise.all([
        import("@/lib/report-card-builder"),
        import("@/lib/export-utils"),
      ])
      const data = await buildReportCardData(db, "school-001", student.id, activeTerm, activeExam)
      await exportReportCardToWord(data)
      toast({ title: t("Nakala ya Word tayari", "Word transcript ready"), description: t(`Nakala inayohaririwa imesafirishwa kwa ${student.name}.`, `Editable copy exported for ${student.name}.`) })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Kuhifadhi kumeshindwa", "Export Failed"), description: err.message || t("Hakuna data ya tathmini iliyopatikana.", "No assessment data found.") })
    } finally {
      setIsExporting(null)
    }
  }

  /**
   * The sheet a teacher fills in: their class, their subjects, one row each.
   * Downloading a template beats explaining a template.
   */
  const handleDownloadMarksTemplate = async () => {
    const XLSX = await import("xlsx")
    const classStudents = (students ?? [])
      .filter((student) => student.class === activeClass)
      .map((student) => ({ id: student.id, name: student.name, class: student.class }))
    const rows = marksTemplateRows(classStudents, gradingSubjects, {
      term: activeTerm,
      examType: activeExam,
    })
    const sheet = XLSX.utils.json_to_sheet(rows)
    const book = XLSX.utils.book_new()
    XLSX.utils.book_append_sheet(book, sheet, "Marks")
    XLSX.writeFile(book, `marks-${activeClass.replace(/\s+/g, "-").toLowerCase()}-${activeTerm.replace(/\s+/g, "-").toLowerCase()}.xlsx`)
    toast({
      title: t("Kiolezo tayari", "Template ready"),
      description: t(`Wanafunzi ${classStudents.length} × masomo ${gradingSubjects.length} · jaza safu ya Alama kisha upakie tena.`, `${classStudents.length} learners × ${gradingSubjects.length} subjects · fill the Score column and upload it back.`),
    })
  }

  const handleMarksFile = async (event: React.ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0]
    event.target.value = ""
    if (!file) return
    setImportFileName(file.name)
    try {
      const XLSX = await import("xlsx")
      const workbook = XLSX.read(await file.arrayBuffer(), { type: "array" })
      const firstSheet = workbook.Sheets[workbook.SheetNames[0]]
      const raw = XLSX.utils.sheet_to_json<Record<string, unknown>>(firstSheet, { defval: "" })
      const result = parseMarks(
        raw,
        (students ?? []).map((student) => ({ id: student.id, name: student.name, class: student.class })),
        { term: activeTerm, examType: activeExam, subjects: gradingSubjects }
      )
      setImportResult(result)
      toast({
        title: result.stats.errors > 0 ? t("Karata imesomwa na matatizo", "Sheet read with problems") : t("Karata tayari", "Sheet ready"),
        description: t(`Alama ${result.stats.valid} kwa wanafunzi ${result.stats.learners} · hitilafu ${result.stats.errors}, tahadhari ${result.stats.warnings}.`, `${result.stats.valid} marks for ${result.stats.learners} learners · ${result.stats.errors} error(s), ${result.stats.warnings} warning(s).`),
        variant: result.stats.errors > 0 ? "destructive" : "default",
      })
    } catch (error: any) {
      setImportResult(null)
      toast({
        variant: "destructive",
        title: t("Imeshindwa kusoma faili hiyo", "Could not read that file"),
        description: error?.message ?? t("Tumia kiolezo cha .xlsx kilichopakuliwa.", "Use the downloaded .xlsx template."),
      })
    }
  }

  const handleCommitMarks = async () => {
    if (!isAdmin || !importResult || importResult.rows.length === 0 || !db) return
    setImporting(true)
    try {
      // Chunks of 100 so a 1,500-row sheet does not open 1,500 writes at once.
      const rows = importResult.rows
      for (let start = 0; start < rows.length; start += 100) {
        const chunk = rows.slice(start, start + 100)
        await Promise.all(
          chunk.map((row) =>
            addDoc(collection(db, "schools", "school-001", "grades"), {
              studentId: row.studentId,
              studentName: row.studentName,
              class: row.className,
              subject: row.subject,
              score: row.score,
              term: row.term,
              examType: row.examType,
              academicYear: activeYear,
              recordedBy: "Marks import",
              createdAt: serverTimestamp(),
            })
          )
        )
      }
      toast({
        title: t("Alama zimeingizwa", "Marks imported"),
        description: t(`Tathmini ${rows.length} kwa wanafunzi ${importResult.stats.learners} · karata za ripoti ziko tayari kutozwa.`, `${rows.length} assessments across ${importResult.stats.learners} learners · report cards are ready to issue.`),
      })
      setImportOpen(false)
      setImportResult(null)
      setImportFileName(null)
    } catch (error: any) {
      toast({
        variant: "destructive",
        title: t("Uingizaji umezimishwa", "Import stopped"),
        description: error?.message ?? t("Baadhi ya safu hazikuandikika.", "Some rows could not be written."),
      })
    } finally {
      setImporting(false)
    }
  }

  return (
    <div className="space-y-6 max-w-full mx-auto pb-20 px-1 font-body">
      {isTeacher && <p className="rounded-xl bg-muted/40 p-4 text-sm text-muted-foreground">{t("Unaweza kuongeza alama kwa masomo yaliyopangwa kwa darasa lako pekee. Omba msimamizi akague akaunti yako. Uingizaji wa wingi haupatikani kwa muda.", "You can add marks only for subjects assigned to your class. Ask an administrator to assign your account. Bulk import is temporarily unavailable.")}</p>}
      {hasDuplicateMarks && <section role="alert" className="rounded-xl bg-destructive/10 p-4 text-sm text-destructive space-y-3"><p>{t("Alama zilizorudia au alama bila mwaka wa masomo zinahitaji ukaguzi kwa", "Duplicate marks or marks without an academic year need review for")} {activeClass}, {activeTerm}, {activeExam}, {activeYear}. {t("Ushindani wa madarasa na muhtasari vimezimwa. Ripoti nyingine bazo zinaweza kuhitaji ukaguzi.", "Class rankings and summaries are suppressed. Other reports may still need review.")}</p>
        {isAdmin && <details><summary className="cursor-pointer font-semibold">{t("Ona rekodi za kukagua", "View records to review")} ({gradeReview.duplicates.length} {t("vikundi vya kurudia", "duplicate groups")}, {gradeReview.missingYear.length} {t("mwaka unakosekana", "missing year")})</summary><p className="mt-2 mb-3">{t("Linganisha rekodi na alama za asili kabla ya kufanya mabadiliko. Rekodi zenye mwaka unakosekana huonyeshwa kwa ukaguzi pekee.", "Compare records with the original marks before making changes. Missing-year records are shown for review only.")}</p><div className="max-h-96 overflow-y-auto space-y-3"><DuplicateGradeReview groups={gradeReview.duplicates} students={students ?? []} /><ul className="space-y-2">{gradeReview.missingYear.map(g => <li key={g.id} className="break-all rounded border border-destructive/20 p-2">{students?.find(s => s.id === g.studentId)?.name ?? g.studentId} · {g.subject} · {g.score} · {t("mwaka unakosekana", "year missing")} · {t("rekodi", "record")}: {g.id}</li>)}</ul></div></details>}</section>}
      {isAdmin && <p className="rounded-xl bg-muted/40 p-4 text-sm text-muted-foreground">{t("Uingizaji wa alama na ripoti za Word hazipatikani kwa muda wakati ukaguzi wa alama zinazorudia unaendelea. Ripoti za PDF za tathmini hazihesabu darasa.", "Marks import and Word reports are temporarily unavailable while duplicate handling is reviewed. PDF assessment reports do not calculate division.")}</p>}
      {isAdmin && <CorrectionHistory students={students ?? []} />}
      {/* Slim ledger header */}
      <WaveSection as="div" className="flex flex-col items-start justify-between gap-4 border-b border-border pb-4 sm:flex-row sm:items-end">
        <div className="min-w-0">
          <h1 data-wave="heading" className="font-headline text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            {t("Taaluma", "Academics")}
          </h1>
          <p data-wave="subcopy" className="mt-1 text-sm text-muted-foreground">
            {activeClass} · <AnimatedNumber value={filteredStudents.length} /> {t("Wagombea", "Candidates")} · {activeTerm} · {activeExam} · {activeYear}
          </p>
        </div>
        <div className="flex w-full flex-wrap items-center gap-2 sm:w-auto">
          <Select value={activeClass} onValueChange={setActiveClass}>
            <SelectTrigger aria-label={t("Darasa la taaluma", "Academic class")} className="min-h-11 w-auto min-w-[110px] rounded-lg border border-input bg-card px-3 text-sm font-medium">
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              {level.tiers.map((className) => <SelectItem key={className} value={className}>{className}</SelectItem>)}
            </SelectContent>
          </Select>
          {isAdmin && (
            <Button
              variant="outline"
              disabled
              title={t("Haipatikani wakati ukaguzi wa alama zinazorudia unaendelea", "Unavailable while duplicate handling is reviewed")}
              className="min-h-11 rounded-lg px-3.5 text-sm font-medium"
            >
              <Upload className="mr-1.5 h-4 w-4" /> {t("Ingiza alama", "Import marks")}
            </Button>
          )}
          <Select value={activeYear} onValueChange={setActiveYear}>
            <SelectTrigger aria-label={t("Mwaka wa masomo", "Academic year")} className="min-h-11 w-auto min-w-[92px] rounded-lg border border-input bg-card px-3 text-sm font-medium">
              <SelectValue placeholder={t("Mwaka wa masomo", "Academic year")} />
            </SelectTrigger>
            <SelectContent>
              {Array.from({ length: 101 }, (_, i) => String(2100 - i)).map(year => <SelectItem key={year} value={year}>{year}</SelectItem>)}
            </SelectContent>
          </Select>
          <Select value={activeTerm} onValueChange={setActiveTerm}>
            <SelectTrigger className="min-h-11 w-auto min-w-[100px] rounded-lg border border-input bg-card px-3 text-sm font-medium">
              <SelectValue placeholder={t("Muhula", "Term")} />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="Term 1">{t("Muhula wa 1", "Term 1")}</SelectItem>
              <SelectItem value="Term 2">{t("Muhula wa 2", "Term 2")}</SelectItem>
              <SelectItem value="Term 3">{t("Muhula wa 3", "Term 3")}</SelectItem>
            </SelectContent>
          </Select>
          <Select value={activeExam} onValueChange={setActiveExam}>
            <SelectTrigger className="min-h-11 w-auto min-w-[112px] rounded-lg border border-input bg-card px-3 text-sm font-medium">
              <SelectValue placeholder={t("Mtihani", "Exam")} />
            </SelectTrigger>
            <SelectContent>
              <SelectItem value="Mid-Term">{t("Katikati ya Muhula", "Mid-Term")}</SelectItem>
              <SelectItem value="Annual">{t("Mwaka", "Annual")}</SelectItem>
              <SelectItem value="Mock">{t("Majaribio", "Mock")}</SelectItem>
            </SelectContent>
          </Select>
        </div>
      </WaveSection>

      {!hasDuplicateMarks && <><div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <StatCard index={0} label={t("Wagombea", "Candidates")} value={filteredStudents.length} icon={Users} tone="primary" sub={`${activeClass} · ${activeTerm}`} />
        <StatCard
          index={1}
          label={t("Wastani wa darasa", "Class mean")}
          value={classAverage}
          format={(n) => n.toFixed(1)}
          suffix="%"
          emptyLabel={classPerformance.length === 0 ? t('Hakuna alama', 'No marks') : undefined}
          icon={Target}
          tone="accent"
          progress={classPerformance.length > 0 ? classAverage : undefined}
          ratioLabel={classPerformance.length > 0 ? t('Wastani wa alama', 'Mean score') : undefined}
          sub={classPerformance.length > 0 ? t(`masomo ${classPerformance.length} yamepewa alama`, `${classPerformance.length} subjects marked`) : t('Ongeza alama chini', 'Add marks below')}
        />
        <StatCard
          index={2}
          label={t("Kiwango cha kufaulu", "Pass rate")}
          value={classPassRate}
          format={(n) => n.toFixed(1)}
          suffix="%"
          emptyLabel={classPerformance.length === 0 ? 'No marks' : undefined}
          icon={ClipboardCheck}
          tone="emerald"
          progress={classPerformance.length > 0 ? classPassRate : undefined}
          ratioLabel={classPerformance.length > 0 ? t('Darasa D au bora zaidi', 'Grade D or better') : undefined}
          sub={t("Kizingamuzi: Darasa D+", "Threshold: Grade D+")}
        />
        <StatCard
          index={3}
          label={t("Darasa I", "Division I")}
          value={divisionOne}
          emptyLabel={markedCandidates === 0 ? t('Haijapangwa', 'Not ranked') : undefined}
          icon={Trophy}
          tone="amber"
          progress={markedCandidates ? (divisionOne / markedCandidates) * 100 : undefined}
          ratioLabel={markedCandidates > 0 ? t('Sehemu ya waliochanganywa', 'Share of ranked') : undefined}
          sub={markedCandidates > 0 ? t(`wagombea ${markedCandidates} wamepangwa`, `${markedCandidates} candidates ranked`) : t('hakuna wagombea waliochanganywa', 'No ranked candidates')}
        />
      </div>

      <div className="grid gap-4 lg:grid-cols-3">
        <ChartPanel title={t("Wastani wa alama kwa somo", "Mean score by subject")} hint={t(`${activeClass} · ${activeExam}. Rangi ya amber iko chini ya alama ya 45%.`, `${activeClass} · ${activeExam}. Amber sits below the 45% pass mark.`)} className="lg:col-span-2" data-reveal>
          <SubjectAverages performance={classPerformance} />
        </ChartPanel>
        <ChartPanel title={t("Madarasa yaliyotolewa", "Divisions awarded")} hint={t("Masomo mazuri saba, kanuni za CSEE.", "Best seven subjects, CSEE rules.")} data-reveal>
          <DivisionSpread rankings={rankings} />
        </ChartPanel>
      </div>

      </>}
      <Tabs defaultValue="ledger" className="space-y-5">
        <TabsList className="flex h-auto w-full flex-wrap justify-start gap-1 rounded-xl border border-border bg-muted/40 p-1 sm:w-fit">
          <TabsTrigger value="ledger" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Daftari la Kupima", "Grading Ledger")}</TabsTrigger>
          <TabsTrigger value="rankings" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Ushindani wa Darasa", "Class Rankings")}</TabsTrigger>
          <TabsTrigger value="performance" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Uchambuzi wa Somo", "Subject Analysis")}</TabsTrigger>
        </TabsList>

        <TabsContent value="ledger" className="space-y-4">
          <Card className="overflow-hidden rounded-xl border border-border bg-card">
            <CardHeader className="flex flex-col items-start justify-between gap-3 border-b border-border bg-muted/20 p-4 sm:flex-row sm:items-center sm:p-5">
              <CardTitle className="text-base font-semibold text-foreground">{t("Sajili ya Tathmini", "Assessment Register")}</CardTitle>
              <div className="relative w-full sm:w-72">
                <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" />
                <Input
                  placeholder={t("Tafuta mgombea...", "Find candidate...")}
                  className="min-h-11 rounded-lg bg-card pl-9 text-sm"
                  value={searchTerm}
                  onChange={(e) => setSearchTerm(e.target.value)}
                />
              </div>
            </CardHeader>
            <CardContent className="overflow-x-auto p-0">
              {studentsLoading ? (
                <div className="p-16 text-center"><Loader2 className="inline h-6 w-6 animate-spin text-primary" /></div>
              ) : (
                <Table className="min-w-[760px]">
                  <TableHeader className="bg-muted/20">
                    <TableRow className="h-11 border-b border-border">
                      <TableHead className="pl-5 text-xs font-semibold">{t("Mgombea", "Candidate")}</TableHead>
                      <TableHead className="text-xs font-semibold">{t("Hali", "Status")}</TableHead>
                      <TableHead className="text-right text-xs font-semibold">{t("Alama Zilizorekodiwa", "Marks Recorded")}</TableHead>
                      <TableHead className="pr-5 text-right text-xs font-semibold">{t("Vitendo", "Actions")}</TableHead>
                    </TableRow>
                  </TableHeader>
                  <TableBody>
                    {filteredStudents.map((student) => {
                      const studentGradesCount = scopedGrades.filter(g => g.studentId === student.id).length;
                      return (
                        <TableRow key={student.id} className="border-b border-border last:border-none hover:bg-muted/30">
                          <TableCell className="py-3.5 pl-5">
                            <p className="truncate text-sm font-medium text-foreground" title={student.name}>{student.name}</p>
                            <p className="font-mono text-xs text-muted-foreground">{student.id} · {student.class}</p>
                          </TableCell>
                          <TableCell>
                            <StatusBadge status={student.status || 'Active'} />
                          </TableCell>
                          <TableCell className="text-right text-sm font-medium tabular-nums text-foreground">{studentGradesCount}</TableCell>
                          <TableCell className="pr-5 text-right">
                            <div className="flex justify-end gap-2">
                              <Button variant="outline" size="sm" disabled={!isAdmin && (!isTeacher || assignmentsLoading || !!assignmentsError || !(assignments ?? []).some(a => a.className === student.class))} className="min-h-9 rounded-lg text-xs font-medium" onClick={() => setGradingStudent(student)}>
                                {t("Ongeza Tathmini", "Add Assessment")} <ChevronRight className="ml-1 h-3.5 w-3.5" />
                              </Button>
                              <Button
                                size="sm"
                                className="min-h-9 rounded-lg bg-primary px-3 text-xs font-medium text-primary-foreground hover:bg-primary/90"
                                onClick={() => handleExportReport(student)}
                                disabled={isExporting === student.id || gradesLoading || !!gradesError}
                                title={t("Mtihani na mwaka uliochaguliwa; darasa halihesabiwi", "Selected exam and year; division not calculated")}
                              >
                                {isExporting === student.id ? <Loader2 className="h-3.5 w-3.5 animate-spin" /> : <Download className="mr-1 h-3.5 w-3.5" />}
                                {t("PDF ya Karata ya Ripoti", "Report Card PDF")}
                              </Button>
                              <Button
                                variant="ghost"
                                size="sm"
                                className="min-h-9 rounded-lg px-2.5 text-xs font-medium text-muted-foreground"
                                disabled
                                title={t("Haipatikani wakati hesabu za ripoti zinafunguliwa", "Unavailable while report calculations are reviewed")}
                              >
                                DOCX
                              </Button>
                            </div>
                          </TableCell>
                        </TableRow>
                      )
                    })}
                  </TableBody>
                </Table>
              )}
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="rankings" className="space-y-6">
          <Card className="border-none shadow-xl bg-card/60 rounded-[2.5rem] overflow-hidden">
            <CardHeader className="bg-muted/20 border-b p-8 flex flex-col sm:flex-row justify-between items-center gap-6">
              <div className="flex items-center gap-4">
                <div className="p-4 rounded-3xl bg-primary text-white shadow-xl"><Trophy className="h-6 w-6" /></div>
                <div>
                  <CardTitle className="text-xl font-semibold">{t("Utendaji wa Darasa", "Class performance")}</CardTitle>
                  <CardDescription className="text-[13px] font-bold text-primary/60">{t("Ushindani wa merit wa NECTA", "NECTA merit ranking")}</CardDescription>
                </div>
              </div>
              <Select value={activeClass} onValueChange={setActiveClass}>
                <SelectTrigger className="w-48 h-12 rounded-full border-none bg-white shadow-inner font-semibold text-[13px]">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {level.tiers.map((className) => <SelectItem key={className} value={className}>{className}</SelectItem>)}
                </SelectContent>
              </Select>
            </CardHeader>
            <CardContent className="p-0 overflow-x-auto">
              {rankings.length === 0 ? (
                <div className="p-20 text-center opacity-30 flex flex-col items-center gap-4">
                  <FileText className="h-12 w-12" />
                  <p className="text-[13px] font-semibold">{hasDuplicateMarks ? t('Ushindani haupatikani hadi rekodi zikaguliwe.', 'Rankings unavailable until records are reviewed.') : t('Hakuna data ya tathmini iliyogundulika.', 'No assessment data detected.')}</p>
                </div>
              ) : (
                <Table className="min-w-[800px]">
                  <TableHeader className="bg-muted/10">
                    <TableRow className="h-14">
                      <TableHead className="pl-10 text-[12px] font-semibold">{t("Nafasi", "Rank")}</TableHead>
                      <TableHead className="text-[12px] font-semibold">{t("Mgombea", "Candidate")}</TableHead>
                      <TableHead className="text-[12px] font-semibold text-center">{t("Darasa", "Division")}</TableHead>
                      <TableHead className="text-[12px] font-semibold text-center">{t("Pointi", "Points")}</TableHead>
                      <TableHead className="text-[12px] font-semibold text-right pr-10">{t("Wastani wa Alama", "Average Score")}</TableHead>
                    </TableRow>
                  </TableHeader>
                  <TableBody>
                    {rankings.map((r, i) => (
                      <TableRow key={r.studentId} className="group border-b last:border-none hover:bg-primary/[0.02]">
                        <TableCell className="pl-10">
                          <div className={cn(
                            "h-10 w-10 rounded-full flex items-center justify-center font-black text-xs",
                            i === 0 ? "bg-yellow-100 text-yellow-700 shadow-sm" :
                            i === 1 ? "bg-slate-100 text-slate-700" :
                            i === 2 ? "bg-orange-100 text-orange-700" : "bg-muted text-muted-foreground"
                          )}>
                            {r.rank}
                          </div>
                        </TableCell>
                        <TableCell className="py-5">
                          <p className="font-semibold text-sm text-foreground/80">{r.studentName}</p>
                          <p className="text-[12px] font-mono font-bold text-muted-foreground">{r.studentId}</p>
                        </TableCell>
                        <TableCell className="text-center">
                          <Badge className={cn(
                            "px-4 py-1 rounded-full text-[13px] font-black border-none shadow-sm",
                            r.division === 'I' ? "bg-green-100 text-green-700" :
                            r.division === '0' ? "bg-destructive/10 text-destructive" : "bg-blue-50 text-blue-600"
                          )}>{t("DARASA", "DIV")} {r.division}</Badge>
                        </TableCell>
                        <TableCell className="text-center font-semibold text-xs text-primary">{r.totalPoints}</TableCell>
                        <TableCell className="text-right pr-10 font-bold text-sm text-foreground/70">{r.averageScore}%</TableCell>
                      </TableRow>
                    ))}
                  </TableBody>
                </Table>
              )}
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="performance" className="space-y-6">
          <div className="grid gap-6 md:grid-cols-2 lg:grid-cols-3">
             {subjectPerformance.map((p) => (
               <Card key={p!.subject} className="border-none shadow-xl bg-card rounded-[2.5rem] group hover:-translate-y-1 transition-[transform,box-shadow] overflow-hidden">
                 <div className={cn(
                   "h-2 w-full",
                   p!.passRate > 80 ? "bg-green-500" : p!.passRate > 50 ? "bg-blue-500" : "bg-destructive"
                 )} />
                 <CardHeader className="p-8 pb-4">
                   <CardTitle className="text-xl font-semibold text-primary tracking-tight">{p!.subject}</CardTitle>
                   <CardDescription className="text-[13px] font-bold text-primary/40">{activeClass}</CardDescription>
                 </CardHeader>
                 <CardContent className="p-8 pt-0 space-y-6">
                    <div className="grid grid-cols-2 gap-4">
                       <div className="p-4 rounded-2xl bg-muted/20 border border-muted shadow-inner">
                          <p className="text-[11px] font-semibold text-muted-foreground mb-1">{t("Wastani", "Average")}</p>
                          <p className="text-2xl font-semibold text-primary"><AnimatedNumber value={p!.averageScore} format={(n) => n.toFixed(1)} suffix="%" /></p>
                       </div>
                       <div className="p-4 rounded-2xl bg-muted/20 border border-muted shadow-inner">
                          <p className="text-[11px] font-semibold text-muted-foreground mb-1">{t("Kiwango cha Kufaulu", "Pass Rate")}</p>
                          <p className="text-2xl font-semibold text-green-600"><AnimatedNumber value={p!.passRate} suffix="%" /></p>
                       </div>
                    </div>
                    <div className="space-y-2">
                       <div className="flex justify-between items-center text-[12px] font-semibold text-muted-foreground">
                          <span>{t("Mgawanyo wa Madarasa", "Grade spread")}</span>
                          <span>{t(`${p!.totalStudents} Wagombea`, `${p!.totalStudents} Candidates`)}</span>
                       </div>
                       <SegmentedProgress
                         label={t(`Mgawanyo wa madarasa ya ${p!.subject}`, `${p!.subject} grade distribution`)}
                         segments={[
                           { value: p!.gradeDistribution.A / p!.totalStudents * 100, className: "bg-green-500", label: "A" },
                           { value: p!.gradeDistribution.B / p!.totalStudents * 100, className: "bg-blue-500", label: "B" },
                           { value: p!.gradeDistribution.C / p!.totalStudents * 100, className: "bg-orange-500", label: "C" },
                           { value: p!.gradeDistribution.D / p!.totalStudents * 100, className: "bg-red-500", label: "D" },
                           { value: p!.gradeDistribution.F / p!.totalStudents * 100, className: "bg-destructive", label: "F" },
                         ]}
                       />
                    </div>
                 </CardContent>
               </Card>
             ))}
          </div>
        </TabsContent>
      </Tabs>

      {/* Grading DIALOG Node */}
      <Dialog open={!!gradingStudent} onOpenChange={(open) => !open && setGradingStudent(null)}>
        <DialogContent className="rounded-[2.5rem] p-0 overflow-hidden max-w-md border-none shadow-2xl">
          <DialogHeader className="bg-primary/5 p-8 border-b text-center">
            <DialogTitle className="text-xl font-semibold text-primary">{t("Kuingiza Tathmini", "Assessment Entry")}</DialogTitle>
            <DialogDescription className="text-[13px] font-bold">{gradingStudent?.name}</DialogDescription>
          </DialogHeader>
          <form onSubmit={handleSaveGrade} className="p-8 space-y-6">
            <div className="space-y-2">
              <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Somo", "Subject")}</Label>
              <Select name="subject" required>
                <SelectTrigger className="h-12 rounded-xl bg-muted/20 border-none font-bold">
                  <SelectValue placeholder={t("Tambua somo...", "Identify subject...")} />
                </SelectTrigger>
                <SelectContent className="rounded-xl">
                  {gradingSubjects.filter(s => isAdmin || (isTeacher && canTeach(assignments ?? [], gradingStudent?.class ?? '', s))).map(s => <SelectItem key={s} value={s}>{s}</SelectItem>)}
                </SelectContent>
              </Select>
            </div>
            <div className="space-y-2">
              <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Alama Halisi (%)", "Raw Score (%)")}</Label>
              <Input
                name="score"
                type="number"
                placeholder="0 - 100"
                min={0}
                max={100}
                required
                className="h-12 rounded-xl bg-muted/20 border-none font-semibold text-lg px-6 shadow-inner"
              />
            </div>
            <div className="p-6 rounded-2xl bg-primary/5 border border-primary/10">
              <p className="text-[12px] font-semibold text-primary mb-1">{t("Tathmini", "Assessment")}</p>
              <p className="text-[13px] font-bold text-muted-foreground leading-relaxed tracking-tighter">
                {t("Inarekodiwa kwa", "Recording for")} {activeTerm} · {activeExam} · {activeYear}. {t("Alama zilizoipo zinahitaji ukaguzi wa msimamizi; uingizaji na alama za zamani bazo zinaweza kuwa na zinazorudia.", "Existing marks require administrator review; imports and legacy marks may still contain duplicates.")}
              </p>
            </div>
            <Button type="submit" disabled={isSaving} className="min-h-11 w-full rounded-lg bg-primary text-sm font-medium text-primary-foreground hover:bg-primary/90">
              {isSaving ? <Loader2 className="mr-2 h-4 w-4 animate-spin" /> : <GraduationCap className="mr-2 h-4 w-4" />}
              {t("Hifadhi alama", "Save marks")}
            </Button>
          </form>
        </DialogContent>
      </Dialog>

      {/* MARKS IMPORT: the sheet is the input, the register is the referee. */}
      <Dialog open={importOpen} onOpenChange={(open) => { setImportOpen(open); if (!open) { setImportResult(null); setImportFileName(null) } }}>
        <DialogContent className="max-w-3xl overflow-hidden rounded-xl border border-border p-0 shadow-lg">
          <DialogHeader className="border-b border-border bg-muted/20 p-5 sm:p-6">
            <DialogTitle className="text-lg font-semibold tracking-tight text-foreground">{t("Ingiza alama kutoka Excel", "Import marks from Excel")}</DialogTitle>
            <DialogDescription className="text-xs text-muted-foreground">
              {activeClass} · {activeTerm} · {activeExam}. {t("Hakuna kitu kinachoandikwa hadi ubonyeze ingiza.", "Nothing is written until you press import.")}
            </DialogDescription>
          </DialogHeader>

          <div className="max-h-[70vh] space-y-5 overflow-y-auto p-5 sm:p-6">
            <div className="flex flex-col gap-3 sm:flex-row">
              <Button
                variant="outline"
                onClick={() => void handleDownloadMarksTemplate()}
                className="min-h-11 flex-1 rounded-lg text-sm font-medium"
              >
                <Download className="mr-2 h-4 w-4" /> {t("Pakua kiolezo", "Download template")}
              </Button>
              <label className="min-h-11 flex-1 cursor-pointer">
                <span className="flex min-h-11 items-center justify-center rounded-lg bg-primary text-sm font-medium text-primary-foreground hover:bg-primary/90">
                  <Upload className="mr-2 h-4 w-4" /> {t("Chagua karata iliyojazwa", "Choose filled sheet")}
                </span>
                <input
                  type="file"
                  accept=".xlsx,.xls,.csv"
                  className="hidden"
                  onChange={handleMarksFile}
                />
              </label>
            </div>

            <p className="text-xs text-muted-foreground">
              {t("Safu: Namba ya Kujiunga · Somo · Alama (Muhula na Mtihani hutoka kwenye vichujio kama karata haivuni).", "Columns: Admission No · Subject · Score (Term and Exam are taken from the selectors if the sheet omits them).")}
              {importFileName ? ` · ${importFileName}` : ""}
            </p>

            {importResult ? (
              <div className="space-y-5">
                <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
                  {[
                    { label: t("Safu zilizosomwa", "Rows read"), value: importResult.stats.read },
                    { label: t("Alama zilizotayari", "Marks ready"), value: importResult.stats.valid },
                    { label: t("Wanafunzi", "Learners"), value: importResult.stats.learners },
                    { label: t("Wastani", "Average"), value: importResult.stats.average === null ? t("Hakuna alama", "No marks") : `${importResult.stats.average}%` },
                  ].map((cell) => (
                    <div key={cell.label} className="rounded-xl border border-border bg-muted/20 p-3.5">
                      <p className="text-xs font-medium text-muted-foreground">{cell.label}</p>
                      <p className="mt-1 text-lg font-semibold tabular-nums text-foreground">{typeof cell.value === "number" ? <AnimatedNumber value={cell.value} /> : cell.value}</p>
                    </div>
                  ))}
                </div>

                {importResult.issues.length > 0 ? (
                  <div className="space-y-2">
                    <p className="flex items-center gap-2 text-[12px] font-semibold text-muted-foreground">
                      <AlertTriangle className="h-3.5 w-3.5 text-orange-500" />
                      {t(`hitilafu ${importResult.stats.errors}`, `${importResult.stats.errors} error(s)`)} · {t(`tahadhari ${importResult.stats.warnings}`, `${importResult.stats.warnings} warning(s)`)}
                    </p>
                    <div className="max-h-40 space-y-1 overflow-y-auto rounded-2xl border border-border/60 bg-white p-3">
                      {importResult.issues.slice(0, 40).map((issue, index) => (
                        <p key={`${issue.row}-${index}`} className="text-[12px] font-medium leading-relaxed text-muted-foreground">
                          <span className={issue.severity === "error" ? "font-black text-destructive" : "font-black text-orange-600"}>
                            {t("safu", "row")} {issue.row}
                          </span>{" "}
                          {issue.message}
                        </p>
                      ))}
                      {importResult.issues.length > 40 ? (
                        <p className="text-[12px] font-semibold text-muted-foreground">
                          +{importResult.issues.length - 40} {t("zaidi", "more")}
                        </p>
                      ) : null}
                    </div>
                    <p className="text-[12px] font-bold text-muted-foreground/80">
                      {t("Safu zenye hitilafu hupuuzwa. Zilizobaki bado zinaingizwa.", "Rows with errors are skipped. The rest still import.")}
                    </p>
                  </div>
                ) : (
                  <p className="flex items-center gap-2 text-[12px] font-semibold text-emerald-600">
                    <CheckCircle2 className="h-3.5 w-3.5" /> {t("Kila safu ni safi", "Every row is clean")}
                  </p>
                )}

                {importResult.rows.length > 0 ? (
                  <div className="overflow-hidden rounded-2xl border border-border/60">
                    <Table>
                      <TableHeader className="bg-muted/30">
                        <TableRow>
                          <TableHead className="text-[11px] font-semibold">{t("Mwanafunzi", "Learner")}</TableHead>
                          <TableHead className="text-[11px] font-semibold">{t("Somo", "Subject")}</TableHead>
                          <TableHead className="text-[11px] font-semibold text-center">{t("Alama", "Score")}</TableHead>
                        </TableRow>
                      </TableHeader>
                      <TableBody>
                        {importResult.rows.slice(0, 6).map((row) => (
                          <TableRow key={`${row.studentId}-${row.subject}`}>
                            <TableCell className="py-2 text-[13px] font-semibold text-foreground/80">{row.studentName}</TableCell>
                            <TableCell className="py-2 text-[13px] font-bold text-muted-foreground">{row.subject}</TableCell>
                            <TableCell className="py-2 text-center text-[14px] font-bold tabular-nums text-primary">{row.score}</TableCell>
                          </TableRow>
                        ))}
                      </TableBody>
                    </Table>
                    {importResult.rows.length > 6 ? (
                      <p className="bg-muted/10 px-4 py-2 text-[11px] font-semibold text-muted-foreground">
                        +{importResult.rows.length - 6} {t("safu zaidi", "more rows")}
                      </p>
                    ) : null}
                  </div>
                ) : null}

                <Button
                  disabled={importing || importResult.rows.length === 0}
                  onClick={() => void handleCommitMarks()}
                  className="h-12 w-full rounded-xl colorful-gradient text-[14px] font-semibold text-white shadow-xl"
                >
                  {importing ? <Loader2 className="mr-2 h-4 w-4 animate-spin" /> : <CheckCircle2 className="mr-2 h-4 w-4" />}
                  {t(`Ingiza alama ${importResult.rows.length}`, `Import ${importResult.rows.length} marks`)}
                </Button>
              </div>
            ) : (
              <p className="rounded-2xl border border-dashed border-border/70 bg-muted/10 px-4 py-6 text-center text-[13px] font-bold text-muted-foreground">
                {t("Pakua kiolezo, jaza safu ya Alama, kisha upakie tena.", "Download the template, fill the Score column, upload it back.")}
              </p>
            )}
          </div>
        </DialogContent>
      </Dialog>
    </div>
  )
}
