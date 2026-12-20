
"use client"

import * as React from "react"
import { useState, useMemo, useEffect } from "react"
import {
  Search,
  Clock,
  CalendarDays,
  UserCheck,
  Database,
  CloudOff,
  MessageCircle,
  Zap,
  AlertCircle,
  Loader2
} from "lucide-react"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { StatusBadge } from "@/components/ui/status-badge"
import { StatCard } from "@/components/admin/stat-card"
import { recordAudit } from "@/lib/audit/record"
import { AttendanceByClass, RegisterSplit, ChartPanel } from "@/components/admin/module-charts"
import { useToast } from "@/hooks/use-toast"
import { cn } from "@/lib/utils"
import { useFirestore, useCollection, useMemoFirebase, useDoc } from "@/firebase"
import { collection, query, orderBy, doc, writeBatch } from "firebase/firestore"
import { updateDocumentNonBlocking } from "@/firebase/non-blocking-updates"
import { triggerN8nWebhook } from "@/lib/n8n"
import { WaveSection } from '@/components/motion/wave-section';
import { useT } from "@/lib/i18n/locale-context"

export default function AttendancePage() {
  const { toast } = useToast()
  const t = useT()
  const db = useFirestore()
  const [searchTerm, setSearchTerm] = useState("")
  const [classFilter, setClassFilter] = useState("all")
  const [streamFilter, setStreamFilter] = useState("all")
  const [markingAll, setMarkingAll] = useState(false)
  const [activeDate, setActiveDate] = useState('')
  useEffect(() => {
    // Computed on the client to avoid a hydration mismatch between server locale and browser locale
    setActiveDate(new Date().toLocaleDateString('en-GB'))
  }, [])

  // Pull real students from Firestore
  const studentsQuery = useMemoFirebase(() => query(collection(db, "schools", "school-001", "students"), orderBy("name", "asc")), [db])
  const { data: students, isLoading } = useCollection(studentsQuery)

  // Pull identity for Tier Config
  const identityRef = useMemoFirebase(() => doc(db, "schools", "school-001", "config", "identity"), [db])
  const { data: identity } = useDoc(identityRef)

  // Only offer classes and streams actually present in the student records.
  // The existing demo has no stream field, so never invent stream assignments.
  const classOptions = useMemo(() => Array.from(new Set((students ?? []).map(s => String(s.class ?? "").trim()).filter(Boolean))).sort((a, b) => a.localeCompare(b, undefined, { numeric: true })), [students])
  const classStudents = useMemo(() => (students ?? []).filter(s => classFilter === "all" || String(s.class ?? "").trim() === classFilter), [students, classFilter])
  const streamOptions = useMemo(() => Array.from(new Set(classStudents.map(s => typeof s.stream === "string" ? s.stream.trim() : "").filter(Boolean))).sort((a, b) => a.localeCompare(b, undefined, { numeric: true })), [classStudents])
  const filteredStudents = useMemo(() => {
    const search = searchTerm.trim().toLowerCase()
    return classStudents.filter(s => {
      const stream = typeof s.stream === "string" ? s.stream.trim() : ""
      const matchesStream = streamFilter === "all" || (streamFilter === "__unassigned__" ? !stream : stream === streamFilter)
      return matchesStream && (!search || String(s.name ?? "").toLowerCase().includes(search) || String(s.id ?? "").toLowerCase().includes(search))
    })
  }, [classStudents, searchTerm, streamFilter])

  const markedStudents = (students ?? []).filter(s => ["Present", "Late", "Absent"].includes(s.attendanceStatus))
  const presenceRate = markedStudents.length > 0
    ? markedStudents.filter(s => s.attendanceStatus === "Present" || s.attendanceStatus === "Late").length / markedStudents.length * 100
    : 0

  const handleStatusChange = async (studentId: string, newStatus: string) => {
    const time = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
    updateDocumentNonBlocking(doc(db, "schools", "school-001", "students", studentId), {
      attendanceStatus: newStatus,
      lastAttendanceUpdate: time
    })

    if (newStatus === "Absent") {
      // The webhook returns false when automation is disabled or unconfigured , 
      // do not claim an alert went out when nothing was sent.
      const forwarded = await triggerN8nWebhook("attendance-update", {
        studentId,
        status: "Absent",
        parentContact: students?.find(s => s.id === studentId)?.guardianPhone || students?.find(s => s.id === studentId)?.contact
      })
      toast({
        title: t("Kutokuwepo kumerekodiwa", "Absence logged"),
        description: forwarded
          ? t("Kimetumwa kwenye webhook ya otomatiki kwa kufuatilia mlezaji.", "Forwarded to the automation webhook for guardian follow-up.")
          : t("Kimehifadhiwa kwenye sajili. Otomatiki imezimwa, hivyo hakujatumwa tahadhari.", "Saved to the register. Automation is off, so no alert was sent."),
      })
    }
  }

  const handleMarkAllPresent = async () => {
    const targets = filteredStudents.filter(s => s.attendanceStatus !== "Present")
    if (!targets.length || markingAll) return
    if (!window.confirm(t(`Weka alama kuwa wapo wanafunzi ${targets.length} kati ya ${filteredStudents.length} waliofanana? Hii itabadilisha hali yao ya mahudhurio ya sasa.`, `Mark ${targets.length} of the ${filteredStudents.length} matching students present? This will replace their current attendance status.`))) return
    setMarkingAll(true)
    const time = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })
    let saved = 0
    try {
      // Firestore limits a batch to 500 writes. Commit in smaller chunks and
      // report partial success honestly if a later batch fails.
      for (let offset = 0; offset < targets.length; offset += 400) {
        const chunk = targets.slice(offset, offset + 400)
        const batch = writeBatch(db)
        chunk.forEach(s => batch.update(doc(db, "schools", "school-001", "students", s.id), { attendanceStatus: "Present", lastAttendanceUpdate: time }))
        await batch.commit()
        saved += chunk.length
      }
      toast({ title: t("Mahudhurio yamesasishwa", "Attendance updated"), description: t(`Wanafunzi ${saved} waliofanana wamewekwa kuwa wapo.`, `${saved} matching students marked present.`) })
    } catch {
      toast({ variant: "destructive", title: t("Imeshindikana kusasisha kila mwanafunzi", "Could not update every student"), description: t(`Masasisho ${saved} kati ya ${targets.length} yamefanikiwa. Angalia sajili kisha jaribu tena.`, `${saved} of ${targets.length} updates succeeded. Check the register and try again.`) })
    } finally {
      if (saved) void recordAudit({ action: 'update', path: 'schools/school-001/students', summary: `Marked ${saved} filtered learners present at ${time}.`, label: `${saved} learners` })
      setMarkingAll(false)
    }
  }

  return (
    <div className="relative mx-auto max-w-full space-y-5 overflow-x-hidden pb-16">
      <WaveSection as="div" className="flex flex-col items-start justify-between gap-4 border-b border-border pb-4 sm:flex-row sm:items-end">
        <div className="min-w-0">
          <h1 data-wave="heading" className="font-headline text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            {t("Daftari la Kila Siku", "Daily Register")}
          </h1>
          <p data-wave="subcopy" className="mt-1 text-sm text-muted-foreground">
            {identity?.name || t("Shule", "School")} · {activeDate || t("Leo", "Today")}
          </p>
        </div>
        <div className="flex w-full shrink-0 flex-wrap gap-2 sm:w-auto">
          <Button
            onClick={handleMarkAllPresent}
            disabled={markingAll || isLoading || !filteredStudents.some(s => s.attendanceStatus !== "Present")}
            className="min-h-11 flex-1 rounded-lg bg-primary px-4 text-sm font-medium text-primary-foreground hover:bg-primary/90 sm:flex-none"
          >
            {markingAll ? <Loader2 className="mr-2 h-4 w-4 animate-spin" /> : <UserCheck className="mr-2 h-4 w-4" />}
            {t("Weka waliofanana kuwa wapo", "Mark matching present")}
          </Button>
        </div>
      </WaveSection>

      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        {[
          {
            label: t("Kuwepo", "Presence"),
            value: presenceRate,
            format: (n: number) => n.toFixed(1),
            suffix: "%",
            emptyLabel: markedStudents.length === 0 ? t("Haijawekwa alama", "Not marked") : undefined,
            sub: markedStudents.length ? t(`Kati ya ${markedStudents.length} waliowekwa · shule nzima`, `Among ${markedStudents.length} marked · whole school`) : t("Hakuna rekodi zilizowekwa alama", "No marked records"),
            tone: "emerald" as const,
            icon: Zap,
            progress: markedStudents.length ? presenceRate : undefined,
            ratioLabel: markedStudents.length ? t("Wapo au wamechelewa", "Present or late") : undefined,
          },
          { label: t("Hawapo", "Absent"), value: students?.filter(s => s.attendanceStatus === "Absent").length || 0, sub: t("Fuatilia", "Follow up"), tone: "rose" as const, icon: AlertCircle },
          { label: t("Mawasiliano ya walezi", "Guardian contacts"), value: students?.filter(s => s.guardianPhone || s.contact)?.length || 0, sub: t("Kwenye rekodi", "On file"), tone: "primary" as const, icon: MessageCircle },
          { label: t("Kwenye sajili", "On the register"), value: students?.length || 0, sub: t("Shule nzima", "Whole school"), tone: "accent" as const, icon: Database },
        ].map((stat, i) => (
          <StatCard key={stat.label} index={i} {...stat} />
        ))}
      </div>

      <Card className="overflow-hidden rounded-xl border border-border bg-card">
        <CardHeader className="border-b border-border bg-muted/20 p-4 sm:p-5">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <span className="grid h-9 w-9 shrink-0 place-items-center rounded-lg bg-primary/10 text-primary" aria-hidden="true">
                <CalendarDays className="h-4 w-4" />
              </span>
              <div>
                <CardTitle className="text-base font-semibold text-foreground">{t("Sajili ya wanafunzi", "Student register")} · {activeDate}</CardTitle>
                <CardDescription className="text-xs text-muted-foreground">{t("Hali ya mwisho iliyorekodiwa, si historia ya mahudhurio kwa tarehe.", "Latest recorded status, not a dated attendance history.")}</CardDescription>
              </div>
            </div>
            <p className="text-xs font-medium tabular-nums text-muted-foreground" aria-live="polite">
              {isLoading ? t("Inapakia wanafunzi...", "Loading students...") : t(`${filteredStudents.length} kati ya ${students?.length ?? 0} wanafunzi wanaonekana`, `${filteredStudents.length} of ${students?.length ?? 0} students shown`)}
            </p>
          </div>
          <div className="grid gap-3 pt-4 sm:grid-cols-2 lg:grid-cols-[minmax(200px,1fr)_minmax(150px,0.6fr)_minmax(150px,0.6fr)]">
            <label className="space-y-1 text-xs font-medium text-muted-foreground">
              <span>{t("Tafuta kwa jina au ID", "Search by name or ID")}</span>
              <div className="relative">
                <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2" />
                <Input placeholder={t("Tafuta mwanafunzi...", "Find student...")} className="min-h-11 rounded-lg bg-card pl-9" value={searchTerm} onChange={e => setSearchTerm(e.target.value)} />
              </div>
            </label>
            <label className="space-y-1 text-xs font-medium text-muted-foreground">
              <span>{t("Darasa", "Class")}</span>
              <select aria-label="Class" value={classFilter} onChange={e => { setClassFilter(e.target.value); setStreamFilter("all") }} className="min-h-11 w-full rounded-lg border border-input bg-card px-3 text-sm text-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                <option value="all">{t("Madarasa yote", "All classes")}</option>
                {classOptions.map(name => <option key={name} value={name}>{name}</option>)}
              </select>
            </label>
            <label className="space-y-1 text-xs font-medium text-muted-foreground">
              <span>{t("Umbi", "Stream")}</span>
              <select aria-label="Stream" value={streamFilter} onChange={e => setStreamFilter(e.target.value)} disabled={!streamOptions.length} className="min-h-11 w-full rounded-lg border border-input bg-card px-3 text-sm text-foreground disabled:opacity-60 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">
                <option value="all">{streamOptions.length ? t("Umbi wote", "All streams") : t("Hakuna umbi uliorekodiwa", "No streams recorded")}</option>
                {streamOptions.map(name => <option key={name} value={name}>{name}</option>)}
                {streamOptions.length > 0 && classStudents.some(s => !String(s.stream ?? "").trim()) && <option value="__unassigned__">{t("Haijakwepo", "Not recorded")}</option>}
              </select>
            </label>
          </div>
          <p className="pt-2 text-xs text-muted-foreground">{t("Vichujio vinatumia kwenye sajili na “Weka waliofanana kuwa wapo”. Kadi za muhtasari na michoro inashughulikia shule nzima.", "Filters apply to the register and “Mark matching present”. Summary cards and charts cover the whole school.")}</p>
        </CardHeader>
        <CardContent className="p-0">
          {isLoading ? (
            <div className="flex flex-col items-center gap-3 p-16 text-center">
              <Loader2 className="h-6 w-6 animate-spin text-primary" />
              <p className="text-sm text-muted-foreground">{t("Inapakia sajili...", "Loading the register...")}</p>
            </div>
          ) : (
            <div className="divide-y divide-border">
              {filteredStudents.length === 0 && <p className="p-8 text-center text-sm text-muted-foreground">{t("Hakuna wanafunzi wanaolingana na vichujio hivi.", "No students match these filters.")}</p>}
              {filteredStudents.map((student) => (
                <div key={student.id} className="flex flex-col justify-between gap-3 px-4 py-3.5 transition-colors hover:bg-muted/30 sm:flex-row sm:items-center sm:px-5">
                  <div className="flex min-w-0 items-center gap-3">
                    <span
                      className="grid h-10 w-10 shrink-0 place-items-center rounded-full border border-border bg-muted text-sm font-semibold text-foreground"
                      aria-hidden="true"
                    >
                      {student.name.charAt(0)}
                    </span>
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-2">
                        <h3 className="truncate text-sm font-medium text-foreground" title={student.name}>
                          {student.name}
                        </h3>
                        {student.attendanceStatus && (
                          <StatusBadge status={student.attendanceStatus} />
                        )}
                      </div>
                      <div className="mt-0.5 flex flex-wrap items-center gap-x-2 gap-y-0.5 text-xs text-muted-foreground">
                        <span className="font-mono">{student.id}</span>
                        <span>·</span>
                        <span>{student.class || t("Darasa haijakwepo", "Class not recorded")}{student.stream ? ` · ${student.stream}` : ""}</span>
                        <span>·</span>
                        <span className="inline-flex items-center gap-1">
                          <Clock className="h-3 w-3 shrink-0" aria-hidden="true" />
                          {student.lastAttendanceUpdate || t("Hakuna kumbukumbu", "No log")}
                        </span>
                      </div>
                    </div>
                  </div>

                  <div className="grid grid-cols-3 gap-1.5 sm:flex sm:shrink-0 sm:items-center">
                    <Button
                      variant={student.attendanceStatus === "Present" ? "default" : "outline"}
                      size="sm"
                      className={cn(
                        "min-h-11 rounded-lg px-3 text-xs font-medium whitespace-nowrap",
                        student.attendanceStatus === "Present"
                          ? "bg-emerald-700 text-white hover:bg-emerald-800"
                          : "border-border bg-card text-foreground hover:bg-muted"
                      )}
                      onClick={() => handleStatusChange(student.id, "Present")}
                    >
                      {t("Wapo", "Present")}
                    </Button>
                    <Button
                      variant={student.attendanceStatus === "Late" ? "secondary" : "outline"}
                      size="sm"
                      className={cn(
                        "min-h-11 rounded-lg px-3 text-xs font-medium whitespace-nowrap",
                        student.attendanceStatus === "Late"
                          ? "bg-amber-600 text-white hover:bg-amber-700"
                          : "border-border bg-card text-foreground hover:bg-muted"
                      )}
                      onClick={() => handleStatusChange(student.id, "Late")}
                    >
                      {t("Wamechelewa", "Late")}
                    </Button>
                    <Button
                      variant={student.attendanceStatus === "Absent" ? "destructive" : "outline"}
                      size="sm"
                      className={cn(
                        "min-h-11 rounded-lg px-3 text-xs font-medium whitespace-nowrap",
                        student.attendanceStatus === "Absent"
                          ? "bg-destructive text-destructive-foreground hover:bg-destructive/90"
                          : "border-border bg-card text-foreground hover:bg-muted"
                      )}
                      onClick={() => handleStatusChange(student.id, "Absent")}
                    >
                      {t("Hawapo", "Absent")}
                    </Button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </CardContent>
      </Card>

      <div className="grid gap-4 lg:grid-cols-2" data-reveal>
        <ChartPanel title={t("Kuwepo kwa darasa", "Presence by class")} hint={t("Wapo au wamechelewa kati ya wanafunzi wenye hali iliyorekodiwa", "Present or late among students with a recorded status")}>
          <AttendanceByClass students={students ?? []} />
        </ChartPanel>
        <ChartPanel title={t("Muundo wa sajili", "Register composition")} hint={t("Wabweni na wanafunzi wa mchana kwenye rekodi", "Boarding and day scholars on file")}>
          <RegisterSplit students={students ?? []} />
        </ChartPanel>
      </div>

      <div className="flex items-start gap-3 rounded-xl border border-border bg-card p-4">
        <span className="grid h-9 w-9 shrink-0 place-items-center rounded-lg bg-muted text-muted-foreground" aria-hidden="true">
          <CloudOff className="h-4 w-4" />
        </span>
        <div className="min-w-0">
          <p className="text-sm font-semibold text-foreground">{t("Jinsi tahadhari za kutokuwepo zinavyofanya kazi", "How absence alerts work")}</p>
          <p className="mt-1 text-xs leading-relaxed text-muted-foreground">
            {t("Kumweka mwanafunzi kuwa hayupo hurekodiwa mara moja kwenye sajili. Ikiwa webhook ya otomatiki imewashwa kwenye Mipangilio, tukio hutumwa hapo; ikizimwa, hakuna ujumbe unaotumwa. Barua pepe za walezi hutumwa kutoka Mawasiliano.", "Marking a learner absent saves it to the register immediately. If the automation webhook is enabled in Settings, the event is forwarded there; when it is off, no message is sent. Guardian emails are sent from Communications.")}
          </p>
        </div>
      </div>
    </div>
  )
}
