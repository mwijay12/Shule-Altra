"use client"

import * as React from "react"
import { useState, useMemo } from "react"
import {
  Plus,
  Search,
  Filter,
  Download,
  Loader2,
  FileText,
  Upload,
  Home,
  Bus,
  Zap,
  Sparkles,
  ChevronRight,
  ScanLine,
  Camera,
  IdCard,
  QrCode,
  Images
} from "lucide-react"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table"
import { Badge } from "@/components/ui/badge"
import { Avatar, AvatarFallback, AvatarImage } from "@/components/ui/avatar"
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from "@/components/ui/card"
import {
  Sheet,
  SheetContent,
  SheetHeader,
  SheetTitle,
  SheetDescription,
  SheetClose,
  SheetFooter
} from "@/components/ui/sheet"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle, DialogTrigger } from "@/components/ui/dialog"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { cn } from "@/lib/utils"
import { useToast } from "@/hooks/use-toast"
import { useT } from "@/lib/i18n/locale-context"
import { useFirestore, useCollection, useMemoFirebase, useDoc, useUser } from "@/firebase"
import { collection, doc, query, orderBy, setDoc, serverTimestamp, where, getDocs, getDoc } from "firebase/firestore"
import { scanStudentRegistration } from "@/ai/flows/scan-student-registration-flow"
import { exportReportCardToWord, exportToExcel } from "@/lib/export-utils"
import { buildReportCardData } from "@/lib/report-card-builder"
import { useForm } from "react-hook-form"
import { zodResolver } from "@hookform/resolvers/zod"
import { studentSchema, demoStudentSchema, type StudentFormData } from "@/lib/validations/student"
import { uploadStudentPhoto, deleteStudentPhoto } from "@/lib/storage"
import { PHOTO_POLICY_LABEL, PHOTO_POLICY_NOTE, photoCaptureAllowed, photoPolicy } from "@/lib/media/policy"
import {
  BULK_PHOTO_HINT,
  describeBulkPhotoPlan,
  type BulkPhotoStatus,
} from "@/lib/media/bulk-photos"
import { useBulkPhotoImport } from "@/hooks/use-bulk-photo-import"
import { Checkbox } from "@/components/ui/checkbox"
import { Progress } from "@/components/ui/progress"
import type { Student } from "@/types/student"
import { DEMO_MODE } from "@/lib/demo/config"
import { DEFAULT_CLASS, LEVELS, academicLevelLabel, classOptions, resolveLevel } from "@/lib/academics/config"
import { A_LEVEL_COMBINATIONS } from "@/lib/academics/level"
import { classFee } from "@/lib/demo/seed-data"
import { AnimatedNumber } from "@/components/ui/animated-number"
import { RegisterSplit, FeesByClass, ChartPanel } from "@/components/admin/module-charts"
import { StatusManagement } from "@/components/students/status-management"
import { studentStatus } from "@/lib/student-status"
import { useAuth } from "@/hooks/use-auth"
import { EditStudentDetails } from "@/components/students/edit-details"
import { buildLocalNarrative } from "@/lib/demo/ai-fallback"

/** Colour codes for the bulk-import plan, one per outcome. */
const PHOTO_STATUS_STYLE: Record<BulkPhotoStatus, string> = {
  ready: "border-emerald-200 bg-emerald-50 text-emerald-700",
  replace: "border-orange-200 bg-orange-50 text-orange-700",
  unmatched: "border-red-200 bg-red-50 text-destructive",
  duplicate: "border-red-200 bg-red-50 text-destructive",
  unsupported: "border-red-200 bg-red-50 text-destructive",
  oversize: "border-red-200 bg-red-50 text-destructive",
}

export default function StudentsPage() {
  const { toast } = useToast()
  const t = useT()
  const db = useFirestore()
  const [searchTerm, setSearchTerm] = useState("")
  const [tierFilter, setTierFilter] = useState("all")
  const [typeFilter, setTypeFilter] = useState("all")
  const [statusFilter, setStatusFilter] = useState("current")
  const { role } = useAuth()
  const [selectedStudent, setSelectedStudent] = useState<Student | null>(null)
  const [sheetStudentId, setSheetStudentId] = useState<string | null>(null)
  const openedRowRef = React.useRef<HTMLElement | null>(null)
  const selectedSheetRef = React.useRef<string | null>(null)
  const [photoBusy, setPhotoBusy] = useState(false)
  const photoInputRef = React.useRef<HTMLInputElement | null>(null)
  const photoPolicyValue = photoPolicy()
  const canCapturePhoto = photoCaptureAllowed()
  const [isGeneratingAi, setIsGeneratingAi] = useState(false)
  const [isScanning, setIsScanning] = useState(false)
  const [isScanOpen, setIsScanOpen] = useState(false)
  const [isManualEnrolling, setIsManualEnrolling] = useState(false)
  const [isExportingReport, setIsExportingReport] = useState(false)
  const [aiSummary, setAiSummary] = useState<string | null>(null)
  const [photoFile, setPhotoFile] = useState<File | null>(null)
  const [photoPreview, setPhotoPreview] = useState<string | null>(null)
  const [isSaving, setIsSaving] = useState(false)

  const { user } = useUser()

  const identityRef = useMemoFirebase(() => doc(db, "schools", "school-001", "config", "identity"), [db])
  const { data: identity } = useDoc(identityRef)

  const studentsQuery = useMemoFirebase(() => query(collection(db, "schools", "school-001", "students"), orderBy("name", "asc")), [db])
  const { data: firestoreStudents, isLoading } = useCollection<Student>(studentsQuery)

  const isDemo = identity?.demoMode === true

  // The seeded offline registry is authoritative. Never append a second,
  // hand-written roster: it disagreed with the timetable and survived purges.
  const students = useMemo(() => firestoreStudents || [], [firestoreStudents])

  const {
    isPhotoImportOpen,
    onImportOpenChange,
    photoImportPlan,
    photoConsentAttested,
    setPhotoConsentAttested,
    photoImportBusy,
    photoImportProgress,
    photoImportFailures,
    handlePhotoFolder,
    handleCommitPhotoImport,
  } = useBulkPhotoImport({
    db,
    schoolId: "school-001",
    students,
    policy: photoPolicyValue,
    canCapture: canCapturePhoto,
    attestedBy: user?.email ?? "school administrator",
  })

  const filteredStudents = useMemo(() => {
    return students.filter(s => {
      const matchesSearch =
        s.name.toLowerCase().includes(searchTerm.toLowerCase()) ||
        s.id.toLowerCase().includes(searchTerm.toLowerCase())
      const matchesTier = tierFilter === "all" || s.class === tierFilter
      const matchesType = typeFilter === "all" || s.type === typeFilter
      const status = studentStatus(s.status)
      const matchesStatus = statusFilter === "all" || (statusFilter === "current" ? status !== "Archived" : status === statusFilter)
      return matchesSearch && matchesTier && matchesType && matchesStatus
    })
  }, [searchTerm, students, tierFilter, typeFilter, statusFilter])

  const availableTiers = useMemo(() => classOptions(identity?.tiers), [identity?.tiers])
  // The register announces its own level — Primary shows Standard tiers and a
  // Primary caption, never a stale O-Level label.
  const levelLabel = useMemo(() => academicLevelLabel(resolveLevel(identity).id), [identity])

  const { register, handleSubmit, formState: { errors }, reset, setValue, watch } = useForm<StudentFormData>({
    resolver: zodResolver(DEMO_MODE ? demoStudentSchema : studentSchema),
    defaultValues: {
      class: DEFAULT_CLASS,
      type: 'Day',
      gender: 'Male'
    }
  })

  const onPhotoChange = (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0]
    if (file) {
      setPhotoFile(file)
      setPhotoPreview(URL.createObjectURL(file))
    }
  }

  const handleManualEnroll = async (data: StudentFormData) => {
    setIsSaving(true)
    try {
      if (!data.combination && (LEVELS.a_level.tiers as readonly string[]).includes(data.class)) {
        throw new Error(t("A-Level inahitaji muunganisho (mf. PCM, HGE).", "An A-Level learner needs a combination (e.g. PCM, HGE)."))
      }
      if ((await getDoc(doc(db, "schools", "school-001", "students", data.id))).exists()) {
        throw new Error("That student ID already exists. Choose a different ID.")
      }
      let photoUrl = ""
      if (photoFile) {
        photoUrl = await uploadStudentPhoto("school-001", data.id, photoFile)
      }

      const studentData = {
        ...data,
        searchName: data.name,
        status: "Active",
        conductPoints: 100,
        balance: 0,
        // Multi-tier fees: a new learner owes their class's annual fee, not
        // a flat school-wide rate.
        totalFeesExpected: classFee(resolveLevel(identity).id, data.class),
        photoUrl,
        enrollmentDate: data.enrollmentDate || new Date().toISOString().split('T')[0],
        createdAt: serverTimestamp()
      }

      await setDoc(doc(db, "schools", "school-001", "students", data.id), studentData)

      setIsManualEnrolling(false)
      reset()
      setPhotoFile(null)
      setPhotoPreview(null)
      toast({ title: t("Mwanafunzi amesajiliwa", "Student Enrolled"), description: t(`${data.name} ameongezwa kwenye sajili.`, `${data.name} added to the register.`) })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Usajili umeshindikana", "Enrollment Failed"), description: err.message })
    } finally {
      setIsSaving(false)
    }
  }

  const handleSmartEnroll = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0]
    e.target.value = ""
    if (!file || DEMO_MODE) return
    setIsScanning(true)
    const reader = new FileReader()
    reader.onerror = () => { setIsScanning(false); toast({ variant: "destructive", title: t("Imeshindikana kufungua faili", "Could not read the file") }) }
    reader.onloadend = async () => {
      if (reader.error || typeof reader.result !== "string") return
      try {
        const result = await scanStudentRegistration({ photoDataUri: reader.result })
        reset({ name: result.name, id: result.id, class: availableTiers.includes(result.academicLevel) ? result.academicLevel : DEFAULT_CLASS,
          type: 'Day', gender: result.gender === 'F' ? 'Female' : 'Male', guardianPhone: result.parentContact || '', dateOfBirth: '', guardianName: '', combination: '' })
        setIsScanOpen(false)
        setIsManualEnrolling(true)
        toast({ title: t("Angalia taarifa zilizotolewa", "Review extracted details"), description: t("Kagua kila sehemu, ikiwemo darasa na jinsia, kabla ya kuhifadhi. Bado hakuna mtu aliyesajiliwa.", "Check every field, including class and gender, before saving. Nothing has been enrolled yet.") })
      } catch {
        toast({ variant: "destructive", title: t("Uchunguzi umeshindikana", "Scan failed"), description: t("Uchunguzi wa mtandaoni haukuweza kusoma fomu hiyo. Unaweza kumsajili mwanafunzi mkono.", "The online AI scan could not read that form. You can enrol the student manually.") })
      } finally { setIsScanning(false) }
    }
    reader.readAsDataURL(file)
  }

  const handleGenerateAiSummary = async () => {
    if (!selectedStudent) return
    setIsGeneratingAi(true)
    try {
      const snapshot = await getDocs(query(collection(db, "schools", "school-001", "grades"), where("studentId", "==", selectedStudent.id)))
      if (selectedSheetRef.current !== selectedStudent.id) return
      setAiSummary(buildLocalNarrative({
        studentName: selectedStudent.name, classLevel: selectedStudent.class,
        conductPoints: selectedStudent.conductPoints, attendanceStatus: selectedStudent.attendanceStatus,
        scores: snapshot.docs.map(row => ({ subject: row.data().subject, score: row.data().score })),
      }))
      toast({ title: t("Maoni ya ndani yameandaliwa", "Local comment drafted"), description: t("Yamejengwa kwenye data iliyorekodiwa katika vipimo vilivyopo. Kagua kabla ya kutumia.", "Based on recorded data across available assessments. Review before use.") })
    } catch {
      toast({ variant: "destructive", title: t("Imeshindikana kupakia rekodi za vipimo", "Could not load assessment records"), description: t("Angalia muunganisho au ruhusa zako kisha jaribu tena.", "Check your connection or permissions and try again.") })
    } finally { setIsGeneratingAi(false) }
  }

  const handleDownloadReportCardPdf = async () => {
    if (!selectedStudent) return
    setIsExportingReport(true)
    try {
      const gradesSnap = await getDocs(
        query(
          collection(db, "schools", "school-001", "grades"),
          where("studentId", "==", selectedStudent.id)
        )
      )
      const grades = gradesSnap.docs.map((snap) => {
        const row = snap.data() as any
        return { subject: row.subject ?? "Subject", score: Number(row.score ?? 0), examType: row.examType }
      })
      if (grades.length === 0) {
        toast({
          variant: "destructive",
          title: t("Hakuna rekodi za vipimo", "No assessment rows"),
          description: t("Rekodi alama za masomo kabla ya kutoa ripoti ya darasa.", "Record subject scores before issuing a report card."),
        })
        return
      }
      const { downloadReportCard } = await import("@/lib/pdf/report-card")
      const identitySnap = await getDoc(doc(db, "schools", "school-001", "config", "identity"))
      await downloadReportCard({
        student: {
          id: selectedStudent.id,
          name: selectedStudent.name,
          className: selectedStudent.class,
          admissionNumber: (selectedStudent as any).admissionNumber ?? selectedStudent.id,
          gender: selectedStudent.gender,
        },
        level: resolveLevel(identitySnap.exists() ? identitySnap.data() : undefined).id,
        grades,
        term: "Term 2",
        academicYear: "2026",
        teacherRemark: `${typeof selectedStudent.conductPoints === "number" ? `Conduct score: ${selectedStudent.conductPoints} points.` : "Conduct score not recorded."} ${aiSummary ? aiSummary.replace(/<[^>]*>/g, " ").slice(0, 300) : ""}`.trim(),
      })
      toast({
        title: t("PDF ya ripoti ya darasa tayari", "Report card PDF ready"),
        description: `${selectedStudent.name} · vector PDF · upimaji wa NECTA`,
      })
    } catch (err: any) {
      toast({
        variant: "destructive",
        title: t("Usafirishaji wa PDF umeshindikana", "PDF export failed"),
        description: err?.message ?? t("Imeshindikana kuunganisha ripoti ya darasa.", "Could not assemble the report card."),
      })
    } finally {
      setIsExportingReport(false)
    }
  }

  /**
   * One click on a row is enough. The profile sheet is where the school reads a
   * learner: photograph, guardian, balance, ID card, transcript. Making that
   * three clicks deep (row → button → sheet) is how a register stops being used.
   */
  const openStudentSheet = (student: Student) => {
    selectedSheetRef.current = student.id
    setSelectedStudent(student)
    setAiSummary(null)
    setSheetStudentId(student.id)
  }

  /**
   * Attach or replace a learner's photograph from the register itself.
   *
   * The file goes through the same `uploadStudentPhoto` boundary the enrollment
   * form uses (Firebase Storage in production, a local data URL in the demo),
   * so swapping in Cloudinary later touches one file, not this screen.
   */
  const handlePhotoUpload = async (event: React.ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0]
    event.target.value = ""
    if (!file || !selectedStudent) return
    setPhotoBusy(true)
    try {
      const photoUrl = await uploadStudentPhoto("school-001", selectedStudent.id, file)
      // Consent is recorded with the photograph, not assumed from it.
      await setDoc(
        doc(db, "schools", "school-001", "students", selectedStudent.id),
        {
          photoUrl,
          photoUpdatedAt: serverTimestamp(),
          photoConsent: { granted: true, by: "guardian", at: serverTimestamp() },
        },
        { merge: true }
      )
      toast({
        title: t("Picha imeambatishwa", "Photograph attached"),
        description: `${selectedStudent.name} · inaonekana kwenye sajili, wasifu na kitambulisho kilichochapishwa.`,
      })
    } catch (err: any) {
      toast({
        variant: "destructive",
        title: t("Imeshindikana kuhifadhi picha", "Could not store the photograph"),
        description: err?.message ?? t("Hitari isiyojulikani ya hifadhi", "Unknown storage error"),
      })
    } finally {
      setPhotoBusy(false)
    }
  }

  /**
   * Withdrawing consent deletes the photograph, the PDPA right to erasure is
   * a button here, not a support ticket. Marks, attendance and fees stay.
   */
  const handleRemovePhoto = async () => {
    if (!selectedStudent) return
    setPhotoBusy(true)
    try {
      await deleteStudentPhoto("school-001", selectedStudent.id, selectedStudent.photoUrl).catch(() => undefined)
      await setDoc(
        doc(db, "schools", "school-001", "students", selectedStudent.id),
        {
          photoUrl: "",
          photoConsent: { granted: false, by: "guardian", revokedAt: serverTimestamp() },
        },
        { merge: true }
      )
      toast({
        title: t("Picha imeondolewa", "Photograph removed"),
        description: `${selectedStudent.name} sasa anachapishwa kwa herufi za mwanzo. Rekodi za kitaaluma na ada hazijaguswa.`,
      })
    } catch (err: any) {
      toast({
        variant: "destructive",
        title: t("Imeshindikana kuondoa picha", "Could not remove the photograph"),
        description: err?.message ?? t("Hitari isiyojulikani ya hifadhi", "Unknown storage error"),
      })
    } finally {
      setPhotoBusy(false)
    }
  }

  const handleDownloadIdCard = async () => {
    if (!selectedStudent) return
    try {
      const { downloadIdCards } = await import("@/lib/pdf/id-card")
      await downloadIdCards(
        [
          {
            id: selectedStudent.id,
            name: selectedStudent.name,
            className: selectedStudent.class,
            admissionNumber: (selectedStudent as any).admissionNumber ?? selectedStudent.id,
            gender: selectedStudent.gender,
            parentPhone: selectedStudent.guardianPhone,
            balance: selectedStudent.balance,
            photoUrl: selectedStudent.photoUrl,
          },
        ]
      )
      toast({ title: t("Kitambulisho kimetengenezwa", "ID card generated"), description: t("Karatasi A4 yenye alama za kukata · vector kamili.", "A4 sheet with crop marks · fully vector.") })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Usafirishaji wa kitambulisho umeshindikana", "ID export failed"), description: err?.message ?? t("Hitari isiyojulikana", "Unknown error") })
    }
  }

  const handleDownloadReport = async () => {
    if (!selectedStudent) return
    setIsExportingReport(true)
    try {
      const data = await buildReportCardData(db, "school-001", selectedStudent.id, "Term 3", "Annual")
      await exportReportCardToWord(data)
      toast({ title: t("Ripoti imesafirishwa", "Transcript exported"), description: t(`Imehifadhiwa kwa ${selectedStudent.name}.`, `Saved for ${selectedStudent.name}.`) })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Hitari la kusafirishwa", "Export Error"), description: err.message || t("Imeshindikana kuunganisha jedwali la ripoti.", "Failed to assemble report matrix.") })
    } finally {
      setIsExportingReport(false)
    }
  }

  return (
    <div className="space-y-5 pb-16 font-body">
      <div className="flex flex-col items-start justify-between gap-4 border-b border-border pb-4 sm:flex-row sm:items-end">
        <div className="min-w-0">
          <h1 className="font-headline text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            {t("Sajili ya Wanafunzi", "Student Directory")}
          </h1>
          <p className="mt-1 text-sm text-muted-foreground">
            <AnimatedNumber value={students.length} /> {t(`${levelLabel.split(" · ")[0]} wanafunzi kwenye leseni`, `${levelLabel.split(" · ")[0]} learners on the register`)}
            {isDemo ? ` · ${levelLabel}` : ''}
          </p>
        </div>
        <div className="flex w-full flex-wrap items-center gap-2 sm:w-auto">
          <Button variant="outline" onClick={() => exportToExcel(students, "Shule_Altra_Students")} className="min-h-11 rounded-lg px-3.5 text-xs font-medium">
            <Download className="mr-1.5 h-4 w-4" /> {t("Safirisha Daftari", "Export Ledger")}
          </Button>

          <Dialog
            open={isPhotoImportOpen}
            onOpenChange={onImportOpenChange}
          >
            <DialogTrigger asChild>
              <Button
                variant="outline"
                disabled={!canCapturePhoto}
                title={canCapturePhoto ? t("Linganisha folda ya picha kwa namba ya usajili", "Match a folder of photographs by admission number") : PHOTO_POLICY_NOTE.none}
                className="min-h-11 rounded-lg px-3.5 text-xs font-medium disabled:opacity-50"
              >
                <Images className="mr-1.5 h-4 w-4" /> {t("Ingiza picha", "Import photos")}
              </Button>
            </DialogTrigger>
            <DialogContent className="max-h-[90vh] max-w-2xl overflow-y-auto rounded-xl border border-border p-0 shadow-lg">
              <DialogHeader className="sticky top-0 z-10 border-b border-border bg-card p-5 sm:p-6">
                <DialogTitle className="text-lg font-semibold tracking-tight text-foreground">
                  {t("Ingiza picha", "Import photographs")}
                </DialogTitle>
                <DialogDescription className="text-xs text-muted-foreground">
                  {PHOTO_POLICY_LABEL[photoPolicyValue]}. {t("Hakuna kitakachohifadhiwa kabla ya kubonyeza ingiza.", "Nothing is stored until you press import.")}
                </DialogDescription>
              </DialogHeader>

              <div className="space-y-6 p-6 sm:p-8">
                <p className="rounded-2xl border border-dashed border-border/70 bg-muted/10 px-4 py-3 text-[12px] font-bold leading-relaxed text-muted-foreground">
                  {BULK_PHOTO_HINT}
                </p>

                <label className="flex items-start gap-3 rounded-2xl border border-border/60 bg-white p-4">
                  <Checkbox
                    checked={photoConsentAttested}
                    onCheckedChange={(value) => setPhotoConsentAttested(value === true)}
                    disabled={!canCapturePhoto || photoImportBusy}
                    className="mt-0.5"
                  />
                  <span className="space-y-1">
                    <span className="block text-[13px] font-semibold text-foreground">
                      {t("Kila mlezaji amekubali picha hii", "Each guardian has agreed to this photograph")}
                    </span>
                    <span className="block text-[12px] font-medium leading-relaxed text-muted-foreground">
                      {t("Ridhaa inarekodiwa kila mwanafunzi, na akaunti yako, jina la faili na muda. Mlezaji anaweza kuiondoa baadaye kwenye wasifu wa mwanafunzi, na faili hufutwa. Picha za wanaoondoka huondolewa baada ya siku 90.", "Consent is recorded with every learner, with your account, the file name and the time. A guardian can withdraw it later from the learner's profile, and the file is deleted. Photographs of leavers are removed after 90 days.")}
                    </span>
                  </span>
                </label>

                <label
                  className={cn(
                    "flex h-14 items-center justify-center rounded-2xl text-[13px] font-black uppercase tracking-widest shadow-lg",
                    canCapturePhoto && photoConsentAttested && !photoImportBusy
                      ? "colorful-gradient cursor-pointer text-white"
                      : "cursor-not-allowed bg-muted text-muted-foreground"
                  )}
                >
                  <Upload className="mr-2 h-4 w-4" />
                  {photoImportPlan ? t("Chagua folda nyingine", "Choose a different folder") : t("Chagua folda ya picha", "Choose a folder of photographs")}
                  <input
                    type="file"
                    multiple
                    accept="image/jpeg,image/png,image/webp"
                    className="hidden"
                    disabled={!canCapturePhoto || !photoConsentAttested || photoImportBusy}
                    onChange={handlePhotoFolder}
                  />
                </label>

                {photoImportPlan ? (
                  <div className="space-y-4">
                    <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                      {[
                        { label: t("Tayari", "Ready"), value: photoImportPlan.counts.ready, tone: "text-emerald-600" },
                        { label: t("Inabadilisha", "Replacing"), value: photoImportPlan.counts.replace, tone: "text-orange-600" },
                        {
                          label: t("Hailingani", "Unmatched"),
                          value: photoImportPlan.counts.unmatched,
                          tone: "text-destructive",
                        },
                        {
                          label: t("Imekataliwa", "Refused"),
                          value:
                            photoImportPlan.counts.duplicate +
                            photoImportPlan.counts.unsupported +
                            photoImportPlan.counts.oversize,
                          tone: "text-destructive",
                        },
                      ].map((cell) => (
                        <div key={cell.label} className="rounded-2xl border border-border/60 bg-muted/20 p-3">
                          <p className="text-[11px] font-semibold text-muted-foreground">
                            {cell.label}
                          </p>
                          <p className={cn("mt-1 text-xl font-black tabular-nums", cell.tone)}><AnimatedNumber value={cell.value} /></p>
                        </div>
                      ))}
                    </div>

                    <p className="text-[12px] font-semibold text-muted-foreground">
                      {describeBulkPhotoPlan(photoImportPlan)}
                    </p>

                    {photoImportPlan.rows.length > 0 ? (
                      <div className="max-h-56 space-y-1 overflow-y-auto rounded-2xl border border-border/60 bg-white p-2">
                        {[...photoImportPlan.importable, ...photoImportPlan.blocked].map((row) => (
                          <div
                            key={row.fileName}
                            className="flex flex-col gap-1 rounded-xl px-3 py-2 sm:flex-row sm:items-center sm:justify-between"
                          >
                            <div className="min-w-0">
                              <p className="truncate text-[13px] font-semibold text-foreground/80">
                                {row.fileName}
                              </p>
                              <p className="text-[12px] font-medium leading-relaxed text-muted-foreground">{row.note}</p>
                            </div>
                            <Badge
                              variant="outline"
                              className={cn(
                                "shrink-0 self-start rounded-full px-2.5 py-0.5 text-[11px] font-black uppercase sm:self-auto",
                                PHOTO_STATUS_STYLE[row.status]
                              )}
                            >
                              {row.status}
                            </Badge>
                          </div>
                        ))}
                      </div>
                    ) : null}

                    {photoImportBusy || photoImportProgress.total > 0 ? (
                      <div className="space-y-2">
                        <Progress
                          value={
                            photoImportProgress.total === 0
                              ? 0
                              : Math.round((photoImportProgress.done / photoImportProgress.total) * 100)
                          }
                          className="h-2 rounded-full bg-muted/50"
                        />
                        <p className="text-[12px] font-semibold text-muted-foreground">
                          <AnimatedNumber value={photoImportProgress.done} /> / {photoImportProgress.total} {t("zimehifadhiwa", "stored")}
                        </p>
                      </div>
                    ) : null}

                    {photoImportFailures.length > 0 ? (
                      <div className="space-y-1 rounded-2xl border border-red-200 bg-red-50 p-3">
                        <p className="text-[12px] font-semibold text-destructive">
                          {photoImportFailures.length} {t("hazikuweza kuhifadhiwa", "could not be stored")}
                        </p>
                        {photoImportFailures.slice(0, 8).map((failure) => (
                          <p key={failure} className="text-[12px] font-medium leading-relaxed text-muted-foreground">
                            {failure}
                          </p>
                        ))}
                        {photoImportFailures.length > 8 ? (
                          <p className="text-[12px] font-semibold text-muted-foreground">
                            +{photoImportFailures.length - 8} {t("zaidi", "more")}
                          </p>
                        ) : null}
                      </div>
                    ) : null}

                    <Button
                      disabled={
                        photoImportBusy || photoImportPlan.importable.length === 0 || !photoConsentAttested
                      }
                      onClick={() => void handleCommitPhotoImport()}
                      className="h-12 w-full rounded-xl colorful-gradient text-[14px] font-semibold text-white shadow-xl"
                    >
                      {photoImportBusy ? (
                        <Loader2 className="mr-2 h-4 w-4 animate-spin" />
                      ) : (
                        <Camera className="mr-2 h-4 w-4" />
                      )}
                      {photoImportBusy
                        ? t("Inahifadhi picha…", "Storing photographs…")
                        : t(`Ingiza picha ${photoImportPlan.importable.length}`, `Import ${photoImportPlan.importable.length} photograph${photoImportPlan.importable.length === 1 ? "" : "s"}`)}
                    </Button>

                    {photoImportPlan.blocked.length > 0 ? (
                      <p className="text-[12px] font-bold text-muted-foreground/80">
                        t("Faili zisizolingana na zilizokataliwa huachwa. Zote nyingine bado huingizwa.", "Unmatched and refused files are skipped. Everything else still imports.")
                      </p>
                    ) : null}
                  </div>
                ) : (
                  <p className="rounded-2xl border border-dashed border-border/70 bg-muted/10 px-4 py-6 text-center text-[13px] font-bold text-muted-foreground">
                    t("Weka alama kwenye kisanduku cha ridhaa, kisha chagua folda. Utapanga mpango kabla kitu chochote kuhifadhiwa.", "Tick the consent box, then pick the folder. You will see the plan before anything is stored.")
                  </p>
                )}
              </div>
            </DialogContent>
          </Dialog>

          <Dialog open={isScanOpen} onOpenChange={setIsScanOpen}>
            <DialogTrigger asChild>
              <Button variant="outline" className="min-h-11 rounded-lg px-3.5 text-xs font-medium">
                <ScanLine className="mr-1.5 h-4 w-4" /> {t("Usajili wa Akili (AI)", "AI Smart Enroll")}
              </Button>
            </DialogTrigger>
            <DialogContent className="max-w-md rounded-xl border border-border p-6 shadow-lg">
              <DialogHeader className="mb-4">
                <DialogTitle className="text-lg font-semibold">{t("Sajili kutoka fomu iliyochanganuliwa", "Enroll from a scanned form")}</DialogTitle>
                <DialogDescription className="text-xs text-muted-foreground">{DEMO_MODE ? t("Uchunguzi haupatikani kwenye majaribio ya nje ya mtandao. Tumia usajili wa mkono badala yake.", "Scanning is unavailable in the offline demo. Use manual enrolment instead.") : t("AI ya mtandaoni hutolea taarifa za rasimu; kagua kila sehemu kabla ya kuhifadhi. Picha hutumwa kwa mtoa huduma wa AI.", "Online AI extracts draft details; check every field before saving. The image is sent to the AI provider.")}</DialogDescription>
              </DialogHeader>
              <div className="space-y-4 text-center">
                <div className="flex flex-col items-center gap-3 rounded-xl border border-dashed border-border bg-muted/20 p-6">
                  {isScanning ? <Loader2 className="h-8 w-8 animate-spin text-primary" /> : <Camera className="h-8 w-8 text-muted-foreground" />}
                  <p className="text-xs font-medium text-muted-foreground">{isScanning ? t("Inachambua fomu...", "Analyzing form...") : t("Changanua fomu ya usajili", "Scan registration form")}</p>
                  <label className={cn("cursor-pointer", DEMO_MODE && "cursor-not-allowed opacity-50")}>
                    <Button variant="default" disabled={isScanning || DEMO_MODE} className="pointer-events-none min-h-11 rounded-lg bg-primary px-5 text-sm font-medium">{t("Chagua Hati", "Select Document")}</Button>
                    <input type="file" className="hidden" accept="image/*" onChange={handleSmartEnroll} disabled={isScanning || DEMO_MODE} />
                  </label>
                </div>
              </div>
            </DialogContent>
          </Dialog>

          <Dialog open={isManualEnrolling} onOpenChange={setIsManualEnrolling}>
            <DialogTrigger asChild>
              <Button className="min-h-11 rounded-lg bg-primary px-4 text-sm font-medium text-primary-foreground hover:bg-primary/90">
                <Plus className="mr-1.5 h-4 w-4" /> {t("Sajili Mwanafunzi", "Enroll Student")}
              </Button>
            </DialogTrigger>
            <DialogContent className="max-h-[90vh] max-w-lg overflow-y-auto rounded-xl border border-border p-0 shadow-lg">
              <DialogHeader className="sticky top-0 z-10 border-b border-border bg-card p-5 sm:p-6">
                <DialogTitle className="text-lg font-semibold text-foreground">{t("Usajili wa Mkono", "Manual Enrollment")}</DialogTitle>
                <DialogDescription className="text-xs text-muted-foreground">{DEMO_MODE ? t("Kujiunga O-Level · Kidato cha 1–4 · Kidato cha 1 kimechagua kiotomatiki", "O-Level admission · Form 1–4 · Form 1 selected by default") : t("Kujiunga · chagua darasa lililopangwa na shule", "Admission · choose the school’s configured tier")}</DialogDescription>
              </DialogHeader>
              <form onSubmit={handleSubmit(handleManualEnroll)} className="p-8 space-y-6">
                <div className="flex flex-col items-center gap-4 mb-4">
                   <div className="relative group">
                      <div className="h-24 w-24 rounded-full bg-muted flex items-center justify-center overflow-hidden border-2 border-primary/10 shadow-inner">
                         {photoPreview ? <img src={photoPreview} alt="Preview" className="h-full w-full object-cover" /> : <Camera className="h-8 w-8 text-muted-foreground" />}
                      </div>
                      <label className="absolute bottom-0 right-0 p-1.5 rounded-full bg-primary text-white cursor-pointer shadow-lg hover:scale-110 transition-transform">
                         <Upload className="h-3 w-3" />
                         <input type="file" className="hidden" accept="image/*" onChange={onPhotoChange} />
                      </label>
                   </div>
                   <p className="text-[11px] font-semibold text-muted-foreground">t("Pakia Picha ya Mgombea", "Upload Candidate Photo")</p>
                </div>

                <div className="grid grid-cols-2 gap-4">
                  <div className="space-y-1">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Jina Rasmi", "Legal Name")}</Label>
                    <Input {...register('name')} placeholder={t("mf. JUMA HAMISI", "e.g. JUMA HAMISI")} className={cn("h-12 rounded-xl bg-muted/20 border-none font-bold uppercase px-5 shadow-inner", errors.name && "ring-1 ring-destructive")} />
                    {errors.name && <p className="text-[11px] text-destructive font-semibold mt-1 ml-1">{errors.name.message}</p>}
                  </div>
                  <div className="space-y-1">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Kitambulisho cha Mgombea", "Candidate ID")}</Label>
                    <Input {...register('id')} placeholder="e.g. ALT-2026-001" className={cn("h-12 rounded-xl bg-muted/20 border-none font-mono font-black px-5 shadow-inner", errors.id && "ring-1 ring-destructive")} />
                    {errors.id && <p className="text-[11px] text-destructive font-semibold mt-1 ml-1">{errors.id.message}</p>}
                  </div>
                </div>

                <div className="grid grid-cols-2 gap-4">
                  <div className="space-y-1">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Tarehe ya Kuzaliwa", "Date of Birth")}</Label>
                    <Input {...register('dateOfBirth')} type="date" className={cn("h-12 rounded-xl bg-muted/20 border-none font-bold px-5 shadow-inner", errors.dateOfBirth && "ring-1 ring-destructive")} />
                    {errors.dateOfBirth && <p className="text-[11px] text-destructive font-semibold mt-1 ml-1">{errors.dateOfBirth.message}</p>}
                  </div>
                  <div className="space-y-1">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Jinsia", "Gender")}</Label>
                    <Select value={watch('gender')} onValueChange={(v) => setValue('gender', v as 'Male' | 'Female', { shouldValidate: true })}>
                      <SelectTrigger className="h-12 rounded-xl bg-muted/20 border-none font-semibold text-xs px-5 shadow-inner">
                        <SelectValue />
                      </SelectTrigger>
                      <SelectContent className="rounded-xl">
                        <SelectItem value="Male">{t("Kiume", "Male")}</SelectItem>
                        <SelectItem value="Female">{t("Kike", "Female")}</SelectItem>
                      </SelectContent>
                    </Select>
                  </div>
                </div>

                <div className="grid grid-cols-2 gap-4">
                  <div className="space-y-1">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Darasa", "Academic Tier")}</Label>
                    <Select value={watch('class')} onValueChange={(v) => setValue('class', v as StudentFormData['class'], { shouldValidate: true })}>
                      <SelectTrigger className="h-12 rounded-xl bg-muted/20 border-none font-semibold text-xs px-5 shadow-inner">
                        <SelectValue />
                      </SelectTrigger>
                      <SelectContent className="rounded-xl">
                        {availableTiers.map((t) => (
                          <SelectItem key={t} value={t}>{t}</SelectItem>
                        ))}
                      </SelectContent>
                    </Select>
                  </div>
                  <div className="space-y-1">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Aina ya Kuishi", "Residence")}</Label>
                    <Select value={watch('type')} onValueChange={(v) => setValue('type', v as 'Day' | 'Boarder', { shouldValidate: true })}>
                      <SelectTrigger className="h-12 rounded-xl bg-muted/20 border-none font-semibold text-xs px-5 shadow-inner">
                        <SelectValue />
                      </SelectTrigger>
                      <SelectContent className="rounded-xl">
                        <SelectItem value="Boarder">{t("Mgeni wa bweni", "Boarder")}</SelectItem>
                        <SelectItem value="Day">{t("Mwanafunzi wa mchana", "Day Student")}</SelectItem>
                      </SelectContent>
                    </Select>
                  </div>
                </div>

                {(LEVELS.a_level.tiers as readonly string[]).includes(watch('class')) && (
                  <div className="space-y-1">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Muunganisho wa Masomo", "Subject Combination")}</Label>
                    <Select value={watch('combination') ?? ''} onValueChange={(v) => setValue('combination', v, { shouldValidate: true })}>
                      <SelectTrigger className="h-12 rounded-xl bg-muted/20 border-none font-semibold text-xs px-5 shadow-inner">
                        <SelectValue placeholder={t("Chagua muunganisho (mf. PCM)", "Pick a combination (e.g. PCM)")} />
                      </SelectTrigger>
                      <SelectContent className="rounded-xl max-h-72 overflow-y-auto">
                        {LEVELS.a_level.combinations!.map((code) => (
                          <SelectItem key={code} value={code}>{code} · {A_LEVEL_COMBINATIONS[code].join(', ')}</SelectItem>
                        ))}
                      </SelectContent>
                    </Select>
                  </div>
                )}

                <div className="grid grid-cols-2 gap-4">
                   <div className="space-y-1">
                      <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Jina la Mlezaji", "Guardian Name")}</Label>
                      <Input {...register('guardianName')} placeholder={t("Jina Kamili", "Full Name")} className={cn("h-12 rounded-xl bg-muted/20 border-none font-bold px-5 shadow-inner", errors.guardianName && "ring-1 ring-destructive")} />
                      {errors.guardianName && <p className="text-[11px] text-destructive font-semibold mt-1 ml-1">{errors.guardianName.message}</p>}
                   </div>
                   <div className="space-y-1">
                      <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Simu ya Mlezaji", "Guardian Phone")}</Label>
                      <Input {...register('guardianPhone')} placeholder="07XXXXXXXX" className={cn("h-12 rounded-xl bg-muted/20 border-none font-bold px-5 shadow-inner", errors.guardianPhone && "ring-1 ring-destructive")} />
                      {errors.guardianPhone && <p className="text-[11px] text-destructive font-semibold mt-1 ml-1">{errors.guardianPhone.message}</p>}
                   </div>
                </div>
                <div className="space-y-1">
                  <label htmlFor="enroll-guardian-email" className="text-[12px] font-semibold text-muted-foreground">{t("Barua pepe ya mlezaji (hiari)", "Guardian email (optional)")}</label>
                  <Input id="enroll-guardian-email" type="email" {...register('guardianEmail')} placeholder="parent@example.com" aria-invalid={!!errors.guardianEmail} />
                  {errors.guardianEmail && <p className="text-[11px] text-destructive" role="alert">{errors.guardianEmail.message}</p>}
                </div>

                <Button type="submit" disabled={isSaving} className="w-full h-14 rounded-2xl colorful-gradient font-semibold text-xs shadow-xl mt-4">
                  {isSaving ? <Loader2 className="h-5 w-5 animate-spin" /> : t("Hifadhi mwanafunzi", "Save student")}
                </Button>
              </form>
            </DialogContent>
          </Dialog>
        </div>
      </div>

      <div className="grid gap-4 lg:grid-cols-2" data-reveal>
        <ChartPanel title={t("Muundo wa sajili", "Register composition")} hint={t("Wabweni na wanafunzi wa mchana, Kidato cha 1–4", "Boarding and day scholars across Form 1–4")}>
          <RegisterSplit students={students ?? []} />
        </ChartPanel>
        <ChartPanel title={t("Inadaiwa kwa darasa", "Outstanding by class")} hint={t("Madeni bado wazi, makubwa kwanza", "Balances still open, largest first")}>
          <FeesByClass students={students ?? []} />
        </ChartPanel>
      </div>


      <Card className="overflow-hidden rounded-xl border border-border bg-card">
        <CardHeader className="flex flex-col justify-between gap-3 border-b border-border bg-muted/20 p-4 sm:flex-row sm:items-center sm:p-5">
          <div className="relative flex-1 sm:max-w-sm">
            <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" />
            <Input
              placeholder={t("Tafuta mwanafunzi kwa jina au ID...", "Find student by name or ID...")}
              className="min-h-11 rounded-lg bg-card pl-9 text-sm"
              value={searchTerm}
              onChange={(e) => setSearchTerm(e.target.value)}
            />
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <span className="hidden items-center gap-1 px-1 text-xs font-medium text-muted-foreground sm:flex">
              <Filter className="h-3.5 w-3.5" aria-hidden="true" />
            </span>
            <Select value={tierFilter} onValueChange={setTierFilter}>
              <SelectTrigger className="min-h-11 w-[140px] rounded-lg border border-input bg-card text-xs font-medium">
                <SelectValue placeholder={t("Darasa", "Academic Tier")} />
              </SelectTrigger>
              <SelectContent className="rounded-lg">
                <SelectItem value="all">{t("Madarasa yote", "All Tiers")}</SelectItem>
                {availableTiers.map((tier) => (
                  <SelectItem key={tier} value={tier}>{tier}</SelectItem>
                ))}
              </SelectContent>
            </Select>
            <Select value={typeFilter} onValueChange={setTypeFilter}>
              <SelectTrigger className="min-h-11 w-[140px] rounded-lg border border-input bg-card text-xs font-medium">
                <SelectValue placeholder={t("Kuishi", "Boarding")} />
              </SelectTrigger>
              <SelectContent className="rounded-lg">
                <SelectItem value="all">{t("Wanafunzi wote", "All Students")}</SelectItem>
                <SelectItem value="Boarder">{t("Wabweni", "Boarders")}</SelectItem>
                <SelectItem value="Day">{t("Wanafunzi wa mchana", "Day Students")}</SelectItem>
              </SelectContent>
            </Select>
            <Select value={statusFilter} onValueChange={setStatusFilter}>
              <SelectTrigger aria-label={t("Chuja kwa hali ya mwanafunzi", "Filter by student status")} className="min-h-11 w-[148px] rounded-lg border border-input bg-card text-xs font-medium"><SelectValue /></SelectTrigger>
              <SelectContent><SelectItem value="current">{t("Sajili ya sasa", "Current register")}</SelectItem><SelectItem value="Active">{t("Hai", "Active")}</SelectItem><SelectItem value="Suspended">{t("Imesimamishwa", "Suspended")}</SelectItem><SelectItem value="Archived">{t("Imehifadhiwa", "Archived")}</SelectItem><SelectItem value="all">{t("Hali zote", "All statuses")}</SelectItem></SelectContent>
            </Select>
            <span className="inline-flex min-h-11 items-center rounded-lg border border-border bg-card px-3 text-xs font-medium tabular-nums text-muted-foreground">
              <AnimatedNumber value={filteredStudents.length} /> / {students.length}
            </span>
          </div>
        </CardHeader>
        <CardContent className="overflow-x-auto p-0">
          {isLoading ? (
            <div className="flex flex-col items-center gap-3 p-16 text-center">
              <Loader2 className="h-6 w-6 animate-spin text-primary" />
              <p className="text-sm text-muted-foreground">{t("Inapakia sajili...", "Loading the register...")}</p>
            </div>
          ) : (
            <Table className="min-w-[740px]">
              <TableHeader className="bg-muted/20">
                <TableRow className="h-11 border-b border-border">
                  <TableHead className="pl-5 text-xs font-semibold">{t("Mwanafunzi", "Student")}</TableHead>
                  <TableHead className="text-xs font-semibold">{t("Darasa", "Academic Tier")}</TableHead>
                  <TableHead className="text-xs font-semibold">{t("Bweni / usafiri", "Boarding / transport")}</TableHead>
                  <TableHead className="text-right text-xs font-semibold">{t("Maadili", "Conduct")}</TableHead>
                  <TableHead className="pr-5 text-right text-xs font-semibold">{t("Wasifu", "Profile")}</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody className="sd-stagger-rows">
                {filteredStudents.map((student) => (
                  <TableRow
                    key={student.id}
                    onClick={(event) => { openedRowRef.current = event.currentTarget; openStudentSheet(student) }}
                    onKeyDown={(event) => {
                      if (event.target === event.currentTarget && (event.key === "Enter" || event.key === " ")) {
                        event.preventDefault()
                        openedRowRef.current = event.currentTarget
                        openStudentSheet(student)
                      }
                    }}
                    role="button"
                    tabIndex={0}
                    aria-label={`Open ${student.name}`}
                    className="group cursor-pointer border-b border-border transition-colors last:border-none hover:bg-muted/30 focus-visible:bg-muted/50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-ring"
                  >
                    <TableCell className="py-3.5 pl-5">
                      <div className="flex items-center gap-3">
                        <Avatar className="h-10 w-10 shrink-0 overflow-hidden rounded-full border border-border">
                          <AvatarImage src={student.photoUrl || (student as any).photo} className="object-cover" />
                          <AvatarFallback className="bg-muted text-xs font-semibold text-foreground">{student.name?.charAt(0)}</AvatarFallback>
                        </Avatar>
                        <div className="min-w-0 flex flex-col">
                          <span className="max-w-[220px] truncate text-sm font-medium text-foreground group-hover:text-primary" title={student.name}>{student.name}</span>
                          <span className="font-mono text-xs text-muted-foreground">{student.id} · {studentStatus(student.status)}</span>
                        </div>
                      </div>
                    </TableCell>
                    <TableCell>
                      <span className="rounded-md border border-border bg-muted/40 px-2 py-0.5 text-xs font-medium text-foreground">
                        {student.class}{student.combination ? ` · ${student.combination}` : ''}
                      </span>
                    </TableCell>
                    <TableCell>
                      <div className="flex items-center gap-1.5 text-xs text-muted-foreground">
                        {student.type === "Boarder" ? <Home className="h-3.5 w-3.5 shrink-0" /> : <Bus className="h-3.5 w-3.5 shrink-0" />}
                        <span>
                          {student.type === "Boarder" ? (student.hostel || t("Bweni liliopangwa", "Assigned Wing")) : (student.route || t("Njia ya usafiri", "Fleet Route"))}
                        </span>
                      </div>
                    </TableCell>
                    <TableCell className="text-right text-sm font-medium tabular-nums text-foreground">
                      {typeof student.conductPoints === "number" && Number.isFinite(student.conductPoints) ? `${student.conductPoints} ${t("PTI", "PTS")}` : t("Haijakwepo", "Not recorded")}
                    </TableCell>
                    <TableCell className="pr-5 text-right">
                      <span className="inline-flex items-center text-xs font-medium text-primary">
                        {t("Angalia wasifu", "View profile")} <ChevronRight className="ml-1 h-3.5 w-3.5" />
                      </span>
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          )}
        </CardContent>
      </Card>
      {/* Keep the portal outside the clickable row: events from its controls must not reopen it. */}
      <Sheet open={sheetStudentId !== null} onOpenChange={(open) => { if (!open) { selectedSheetRef.current = null; setSheetStudentId(null) } }}>
                        <SheetContent className="w-full sm:max-w-2xl overflow-y-auto p-0 border-l-0 shadow-2xl" onCloseAutoFocus={(event) => {
                          if (openedRowRef.current?.isConnected) { event.preventDefault(); openedRowRef.current.focus() }
                        }}>
                          <div className="bg-primary/5 p-10 border-b relative overflow-hidden">
                            <div className="absolute top-0 right-0 p-8 opacity-5 rotate-12">
                              <Zap className="h-48 w-48" />
                            </div>
                            <SheetHeader className="text-left flex-row items-center gap-8 relative z-10">
                              <div className="relative shrink-0">
                                <Avatar className="h-28 w-24 rounded-[2rem] shadow-2xl border-4 border-white overflow-hidden">
                                  <AvatarImage src={selectedStudent?.photoUrl || (selectedStudent as any)?.photo} className="object-cover" />
                                  <AvatarFallback className="text-3xl font-semibold text-primary bg-white">{selectedStudent?.name?.charAt(0)}</AvatarFallback>
                                </Avatar>
                                {canCapturePhoto ? (
                                  <button
                                    type="button"
                                    onClick={() => photoInputRef.current?.click()}
                                    disabled={photoBusy}
                                    title={selectedStudent?.photoUrl ? t("Badilisha picha", "Replace photograph") : t("Ambatisha picha", "Attach a photograph")}
                                    className="absolute -bottom-2 -right-2 grid h-9 w-9 place-items-center rounded-full border-2 border-white bg-primary text-white shadow-lg transition-transform hover:scale-105 disabled:opacity-60"
                                  >
                                    {photoBusy ? <Loader2 className="h-4 w-4 animate-spin" /> : <Camera className="h-4 w-4" />}
                                  </button>
                                ) : null}
                                <input
                                  ref={photoInputRef}
                                  type="file"
                                  accept="image/*"
                                  className="hidden"
                                  onChange={handlePhotoUpload}
                                />
                              </div>
                              <div className="space-y-3">
                                <SheetTitle className="text-2xl font-headline font-semibold text-primary tracking-tighter">{selectedStudent?.name}</SheetTitle>
                                <SheetDescription className="sr-only">{t("Wasifu wa mwanafunzi, maadili na nyaraka", "Student profile, conduct and documents")}</SheetDescription>
                                <div className="flex flex-wrap gap-2">
                                  <Badge className="rounded-full bg-white text-primary border-none shadow-md px-4 py-1 text-[12px] font-semibold">{selectedStudent?.class}</Badge>
                                  <span className="text-[12px] font-mono font-semibold text-muted-foreground px-3 py-1 bg-white rounded-lg shadow-inner">{selectedStudent?.id}</span>
                                </div>
                                <div className="space-y-1">
                                  <p className="text-[11px] font-semibold text-muted-foreground">
                                    {PHOTO_POLICY_LABEL[photoPolicyValue]}
                                  </p>
                                  <p className="max-w-xs text-[11px] font-medium leading-relaxed text-muted-foreground/80">
                                    {PHOTO_POLICY_NOTE[photoPolicyValue]}
                                  </p>
                                  {canCapturePhoto && selectedStudent?.photoUrl ? (
                                    <button
                                      type="button"
                                      onClick={() => void handleRemovePhoto()}
                                      disabled={photoBusy}
                                      className="text-[11px] font-semibold text-destructive underline-offset-2 hover:underline disabled:opacity-50"
                                    >
                                      {t("Ondoa picha na kubatilisha ridhaa", "Remove photograph & withdraw consent")}
                                    </button>
                                  ) : null}
                                </div>
                              </div>
                            </SheetHeader>
                          </div>

                          <div className="p-10 space-y-10">
                            <Tabs defaultValue="logistics" className="space-y-8">
                              <TabsList className="bg-muted/40 p-1 rounded-2xl h-12 grid w-full grid-cols-4 shadow-inner">
                                <TabsTrigger value="logistics" className="rounded-xl text-[11px] font-semibold">{t("Usafiri na bweni", "Logistics")}</TabsTrigger>
                                <TabsTrigger value="academic" className="rounded-xl text-[11px] font-semibold">{t("Kitaaluma", "Academic")}</TabsTrigger>
                                <TabsTrigger value="conduct" className="rounded-xl text-[11px] font-semibold">{t("Stahihi", "Merit")}</TabsTrigger>
                                <TabsTrigger value="id-card" className="rounded-xl text-[11px] font-semibold">{t("Kitambulisho", "ID card")}</TabsTrigger>
                              </TabsList>

                              <TabsContent value="logistics" className="space-y-8">
                                {selectedStudent && <EditStudentDetails key={selectedStudent.id} student={selectedStudent} classOptions={availableTiers} onSaved={patch => setSelectedStudent(current => current && current.id === selectedStudent.id ? { ...current, ...patch, searchName: patch.name } : current)} />}
                                <p className="text-sm text-muted-foreground">{t(selectedStudent?.type === 'Boarder' ? 'Bweni' : 'Njia ya usafiri', selectedStudent?.type === 'Boarder' ? 'Hostel wing' : 'Transport route')}: {selectedStudent?.type === 'Boarder' ? selectedStudent?.hostel || t('Haijakwepo', 'Not recorded') : selectedStudent?.route || t('Haijakwepo', 'Not recorded')}</p>
                                {selectedStudent && user && (role === 'ADMIN' || role === 'SUPER_ADMIN') && <StatusManagement key={selectedStudent.id} student={selectedStudent} actor={{ uid: user.uid, email: user.email ?? '' }} onSaved={status => setSelectedStudent(current => current && current.id === selectedStudent.id ? { ...current, status } : current)} />}
                              </TabsContent>

                              <TabsContent value="academic" className="space-y-8 animate-in fade-in slide-in-from-bottom-2">
                                <Card className="border-none shadow-inner bg-muted/10 rounded-[2.5rem] overflow-hidden">
                                  <CardHeader className="bg-primary/5 p-8 flex flex-row items-center justify-between">
                                    <div className="space-y-1">
                                      <CardTitle className="text-base font-semibold text-primary">{t("Maoni ya ripoti", "Report comment")}</CardTitle>
                                      <CardDescription className="text-[12px] font-bold text-primary/60">{t("Rasimu ya ndani kutoka vipimo vilivyorekodiwa na hali", "Local draft from recorded assessments and status")}</CardDescription>
                                    </div>
                                    <Button onClick={handleGenerateAiSummary} disabled={isGeneratingAi} className="rounded-full colorful-gradient h-10 px-6 font-semibold text-[12px] shadow-lg">
                                      {isGeneratingAi ? <Loader2 className="h-3 w-3 animate-spin mr-2" /> : <Sparkles className="h-3 w-3 mr-2" />} {t("Andika rasimu", "Draft comment")}
                                    </Button>
                                  </CardHeader>
                                  <CardContent className="p-8 min-h-[200px]">
                                    {aiSummary ? (
                                      <label className="block space-y-2 text-xs font-semibold text-muted-foreground">{t("Kagua na hariri rasimu", "Review and edit the draft")}<textarea aria-label={t("Maoni ya ripoti", "Report comment")} value={aiSummary} onChange={event => setAiSummary(event.target.value)} rows={7} className="w-full rounded-xl border border-input bg-background p-3 text-sm font-normal text-foreground" /></label>
                                    ) : (
                                      <div className="flex flex-col items-center justify-center h-[150px] text-center space-y-4 opacity-30">
                                        <Sparkles className="h-10 w-10 text-primary" />
                                        <p className="text-[12px] font-semibold">{t("Tayari kutoa", "Ready for Generation")}</p>
                                      </div>
                                    )}
                                  </CardContent>
                                </Card>
                                <Button
                                  variant="outline"
                                  className="w-full h-14 rounded-2xl border-primary/10 text-primary font-semibold text-xs hover:bg-primary/5 group"
                                  disabled
                                  title={t("Haipatikani wakati makadirio ya ripoti yanakaguliwa", "Unavailable while report calculations are reviewed")}
                                >
                                  {isExportingReport ? <Loader2 className="h-5 w-5 animate-spin mr-2" /> : <FileText className="mr-2 h-5 w-5" />}
                                  {t("Ripoti Rasmi ya Ufaulu (DOCX)", "Official Performance Transcript (DOCX)")}
                                </Button>
                                <Button
                                  className="w-full h-14 rounded-2xl colorful-gradient text-white font-semibold text-xs shadow-lg shadow-primary/20"
                                  disabled
                                  title={t("Tumia Taaluma kuchagua mtihani kabla ya kusafirisha PDF", "Use Academics to select the exam before exporting a PDF")}
                                >
                                  {isExportingReport ? <Loader2 className="h-5 w-5 animate-spin mr-2" /> : <Download className="mr-2 h-5 w-5" />}
                                  {t("Ripoti ya darasa · tumia Taaluma", "Report card · use Academics")}
                                </Button>
                              </TabsContent>

                              <TabsContent value="conduct" className="space-y-4 animate-in fade-in slide-in-from-bottom-2">
                                <Card className="rounded-2xl border-border bg-card">
                                  <CardHeader>
                                    <CardTitle className="text-base">{t("Pointi za maadili", "Conduct points")}</CardTitle>
                                    <CardDescription>{t("Alama za maadili zilizorekodiwa kwa mwanafunzi huyu. Hii si nafasi ya kitaaluma.", "Recorded conduct score for this student. This is not an academic merit ranking.")}</CardDescription>
                                  </CardHeader>
                                  <CardContent>
                                    {typeof selectedStudent?.conductPoints === "number" && Number.isFinite(selectedStudent.conductPoints) ? (
                                      <p className="text-2xl font-semibold text-primary">{selectedStudent.conductPoints} <span className="text-sm font-medium text-muted-foreground">{t("pointi", "points")}</span></p>
                                    ) : (
                                      <p className="text-sm text-muted-foreground">{t("Hakuna alama za maadili zilizorekodiwa kwa mwanafunzi huyu.", "No conduct score recorded for this student.")}</p>
                                    )}
                                  </CardContent>
                                </Card>
                              </TabsContent>

                              <TabsContent value="id-card" className="space-y-8 animate-in fade-in slide-in-from-bottom-2 text-center">
                                <div className="p-10 bg-muted/20 rounded-[3rem] border-2 border-dashed border-primary/10 flex flex-col items-center gap-8">
                                   <div className="w-[320px] h-[480px] bg-white rounded-[2rem] shadow-2xl overflow-hidden flex flex-col border border-muted relative">
                                      <div className="h-24 bg-primary p-6 flex items-center justify-between">
                                         <div className="h-10 w-10 bg-white rounded-lg flex items-center justify-center shadow-lg"><Zap className="h-6 w-6 text-primary fill-primary" /></div>
                                         <div className="text-right">
                                            <p className="text-[10px] font-semibold text-white">{identity?.name || "Shule Altra"}</p>
                                            <p className="text-[10px] font-bold text-white/60">{t("Kitambulisho cha mwanafunzi", "Learner identity card")}</p>
                                         </div>
                                      </div>
                                      <div className="flex-1 flex flex-col items-center pt-10 px-8 text-center space-y-6">
                                         <Avatar className="h-32 w-32 rounded-[2rem] border-4 border-primary/10 shadow-xl shadow-primary/5">
                                            <AvatarImage src={selectedStudent?.photoUrl || (selectedStudent as any)?.photo} className="object-cover" />
                                            <AvatarFallback className="text-3xl font-semibold text-primary bg-primary/5">{selectedStudent?.name?.charAt(0)}</AvatarFallback>
                                         </Avatar>
                                         <div className="space-y-1">
                                            <p className="text-sm font-semibold text-muted-foreground">{t("Mwanafunzi", "Student")}</p>
                                            <h4 className="text-lg font-semibold text-primary leading-tight">{selectedStudent?.name}</h4>
                                         </div>
                                         <div className="grid grid-cols-2 w-full gap-4 pt-4 border-t border-muted">
                                            <div className="text-left">
                                               <p className="text-[10px] font-semibold text-muted-foreground">{t("Namba ya Kitambulisho", "ID Number")}</p>
                                               <p className="text-[13px] font-bold text-foreground/80 font-mono">{selectedStudent?.id}</p>
                                            </div>
                                            <div className="text-right">
                                               <p className="text-[10px] font-semibold text-muted-foreground">{t("Darasa", "Academic Tier")}</p>
                                               <p className="text-[13px] font-bold text-foreground/80">{selectedStudent?.class}{selectedStudent?.combination ? ` · ${selectedStudent.combination}` : ''}</p>
                                            </div>
                                         </div>
                                         <div className="pt-6">
                                            <div className="p-3 bg-muted/30 rounded-2xl shadow-inner inline-block"><QrCode className="h-14 w-14 text-primary opacity-60" /></div>
                                            <p className="text-[10px] font-semibold text-muted-foreground mt-2">{t("Ufunguo wa uthibitisho", "Verification key")}</p>
                                         </div>
                                      </div>
                                      <div className="h-3 bg-accent" />
                                   </div>

                                   <div className="space-y-4 w-full max-w-xs">
                                      <Button className="w-full h-14 rounded-2xl colorful-gradient font-semibold text-xs shadow-xl" onClick={handleDownloadIdCard}>
                                         <IdCard className="mr-2 h-4 w-4" /> {t("Safirisha kitambulisho · PDF", "Export learner ID · PDF")}
                                      </Button>
                                      <p className="text-[11px] font-bold text-muted-foreground">
                                        {t("Karatasi A4 tayari kuchapisha · alama za kukata · QR ya kitambulisho", "Print-ready A4 sheet · crop marks · learner ID QR")}
                                      </p>
                                   </div>
                                </div>
                              </TabsContent>
                            </Tabs>
                          </div>
                          <SheetFooter className="p-8 border-t bg-muted/10">
                            <SheetClose asChild><Button variant="outline" className="w-full sm:w-auto">{t("Funga maelezo ya mwanafunzi", "Close student details")}</Button></SheetClose>
                          </SheetFooter>
                        </SheetContent>
      </Sheet>
    </div>
  )
}