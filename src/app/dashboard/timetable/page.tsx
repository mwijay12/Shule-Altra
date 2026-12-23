"use client"

import * as React from 'react'
import { doc } from 'firebase/firestore'
import { BookOpen, CalendarDays, Clock, Download, Loader2, Pencil, User } from 'lucide-react'
import { useDoc, useFirestore, useMemoFirebase } from '@/firebase'
import { useAuth } from '@/hooks/use-auth'
import { useToast } from '@/hooks/use-toast'
import { DEMO_MODE } from '@/lib/demo/config'
import { TIMETABLE_STREAMS, summarizeTimetable, type Slot } from '@/lib/timetable'
import { useSchoolLevel } from '@/lib/academics/use-school-level'
import { scheduleId, scheduleTimetable, readSchedule, saveTimetableSlot } from '@/lib/timetable-store'
import { ChartPanel, WeekUtilisation } from '@/components/admin/module-charts'
import { StatCard } from '@/components/admin/stat-card'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'
import { useT } from '@/lib/i18n/locale-context'

type Editing = { day: string; periodId: string; periodLabel: string; expected: Slot | null }
export default function TimetablePage() {
  const db = useFirestore(); const { role } = useAuth(); const { toast } = useToast(); const t = useT()
  const level = useSchoolLevel()
  const [className, setClassName] = React.useState('Form 2'); const [stream, setStream] = React.useState('A')
  // Keep the picked class inside the school's own tiers (a switched demo or
  // a Primary school starts on its first class, never a stale Form).
  React.useEffect(() => {
    if (!level.tiers.includes(className)) setClassName(level.tiers[0])
  }, [level, className])
  const [editing, setEditing] = React.useState<Editing | null>(null)
  const [subject, setSubject] = React.useState(''); const [teacher, setTeacher] = React.useState(''); const [room, setRoom] = React.useState('')
  const [busy, setBusy] = React.useState(false); const [error, setError] = React.useState(''); const [exporting, setExporting] = React.useState(false)
  const [masterBusy, setMasterBusy] = React.useState(false)
  const id = scheduleId(className, stream)
  const ref = useMemoFirebase(() => doc(db, 'schools', 'school-001', 'timetable', id), [db, id])
  const { data, isLoading, error: loadError } = useDoc(ref)
  const currentData = data?.id === id ? data : null
  const parsed = React.useMemo(() => { try { return { schedule: readSchedule(currentData), error: '' } } catch (err) { return { schedule: null, error: err instanceof Error ? err.message : t('Imeshindikana kusoma ratiba.', 'Unable to read timetable.') } } }, [currentData])
  const timetable = React.useMemo(() => scheduleTimetable(className, stream, parsed.schedule), [className, stream, parsed.schedule])
  const summary = summarizeTimetable(timetable)
  const canEdit = role === 'ADMIN' || role === 'SUPER_ADMIN' || role === 'TEACHER'
  function openCell(day: string, periodId: string, periodLabel: string, slot: Slot | null) {
    setEditing({ day, periodId, periodLabel, expected: slot ? { ...slot } : null })
    setSubject(slot?.subject ?? ''); setTeacher(slot?.teacher ?? ''); setRoom(slot?.room ?? ''); setError('')
  }
  async function save(slot: Slot | null) {
    if (!editing || busy) return
    setBusy(true); setError('')
    try {
      await saveTimetableSlot(db, { className, stream, day: editing.day, periodId: editing.periodId, slot, expected: editing.expected })
      setEditing(null)
      toast({ title: slot ? t('Kipindi kimehifadhiwa', 'Period saved') : t('Kipindi kimeondolewa', 'Period cleared'), description: DEMO_MODE ? t('Kimewekwa kwenye kivinjari hiki pekee.', 'Stored in this browser only.') : t('Kimehifadhiwa kwenye ratiba ya shule.', 'Saved to the school timetable.') })
    } catch (err) { setError(err instanceof Error ? err.message : t('Imeshindikana kuhifadhi. Angalia muunganisho wako kisha jaribu tena.', 'Could not save. Check your connection and try again.')) }
    finally { setBusy(false) }
  }
  /**
   * The whole-school booklet: every class and stream, read fresh from Firestore
   * rather than from the one schedule this page is showing. A grid printed from
   * stale data would contradict the timetables it is supposed to govern.
   */
  async function exportMaster() {
    if (masterBusy) return
    setMasterBusy(true)
    try {
      const { getDoc } = await import('firebase/firestore')
      const { downloadWholeSchoolTimetablePdf } = await import('@/lib/pdf/timetable')
      const schedules = await Promise.all(
        level.tiers.flatMap((form) =>
          TIMETABLE_STREAMS.map(async (streamName) => {
            const snapshot = await getDoc(doc(db, 'schools', 'school-001', 'timetable', scheduleId(form, streamName)))
            const schedule = snapshot.exists() ? readSchedule(snapshot.data()) : null
            return { className: form, stream: streamName, slots: schedule?.slots ?? {} }
          })
        )
      )
      await downloadWholeSchoolTimetablePdf({ schedules, term: 'Current schedule' }, { saved: true })
    } catch (err) {
      toast({ variant: 'destructive', title: t('Imeshindikana kutengeneza kitabu kikuu', 'Could not create the master booklet'), description: err instanceof Error ? err.message : t('Jaribu tena.', 'Try again.') })
    } finally {
      setMasterBusy(false)
    }
  }

  async function exportPdf() {
    setExporting(true)
    try { const { downloadTimetablePdf } = await import('@/lib/pdf/timetable'); await downloadTimetablePdf(timetable, { saved: true }) }
    catch (err) { toast({ variant: 'destructive', title: t('Imeshindikana kutengeneza PDF', 'Could not create PDF'), description: err instanceof Error ? err.message : t('Jaribu tena.', 'Try again.') }) }
    finally { setExporting(false) }
  }
  return <div className="mx-auto max-w-full space-y-6 px-1 pb-24">
    <header className="flex flex-wrap items-start justify-between gap-4">
      <div className="space-y-2"><h1 className="font-headline text-2xl font-semibold">{t("Ratiba ya Shule", "School timetable")}</h1><p className="max-w-2xl text-sm leading-relaxed text-muted-foreground">{t("Chagua darasa na umbi, kisha chagua kipindi cha kufundisha kuongeza au kuhariri somo.", "Select a class and stream, then choose a teaching period to add or edit a lesson.")}</p></div>
      <div className="flex flex-wrap gap-2">
        <Button variant="outline" onClick={exportPdf} disabled={exporting || isLoading || !!loadError || !!parsed.error || !currentData}><Download className="mr-2 h-4 w-4" />{exporting ? t('Inatengeneza PDF…', 'Building PDF…') : t('Umbi huu', 'This stream')}</Button>
        <Button variant="outline" onClick={exportMaster} disabled={masterBusy || isLoading || !!loadError}><BookOpen className="mr-2 h-4 w-4" />{masterBusy ? t('Inatengeneza kitabu…', 'Building booklet…') : t('Kitabu kikuu cha shule nzima', 'Whole-school master')}</Button>
      </div>
    </header>
    <div className="rounded-xl bg-muted/40 p-4 text-sm leading-relaxed text-muted-foreground">
      {DEMO_MODE ? t('Ratiba za majaribio huhifadhiwa kwenye kivinjari hiki pekee na hazisambazi kwenye vifaa vingine.', 'Demo schedules are saved only in this browser and do not sync to other devices.') : t('Ratiba huhifadhiwa Firebase. Kuhifadhi kunaohitaji muunganisho; kufuata nje ya mtandao hakupatikani kwenye ukaguzi huu wa mgongano.', 'Schedules are saved in Firebase. Saving needs a connection; offline queuing is not available for this clash check.')} {t('Siku ya shule iliyopangwa inahusu Kidato cha 1–4, umbi A na B. Mgongano wa walimu na vyumba hukaguliwa kwa jina kamili katika kipindi kile katika ratiba hizi pekee; tofauti za tahajia na ratiba nyingine zinahitaji ukaguzi wa mkono.', 'The fixed school day covers Form 1–4, streams A and B. Teacher and room clashes are checked by exact name at the same period across these schedules only; spelling variations and other timetables need manual review.')}
    </div>
    <div className="flex flex-wrap gap-4">
      <label className="space-y-1 text-sm font-medium"><span className="block">{t("Darasa", "Class")}</span><select aria-label="Class" value={className} onChange={e => { setClassName(e.target.value); setEditing(null) }} className="h-11 min-w-40 rounded-md border border-input bg-background px-3">{level.tiers.map(c => <option key={c}>{c}</option>)}</select></label>
      <label className="space-y-1 text-sm font-medium"><span className="block">{t("Umbi", "Stream")}</span><select aria-label="Stream" value={stream} onChange={e => { setStream(e.target.value); setEditing(null) }} className="h-11 min-w-32 rounded-md border border-input bg-background px-3">{TIMETABLE_STREAMS.map(s => <option key={s}>{s}</option>)}</select></label>
    </div>
    {isLoading ? <p role="status" className="py-8 text-sm text-muted-foreground">{t('Inapakia ratiba…', 'Loading timetable…')}</p> : loadError || parsed.error ? <p role="alert" className="py-8 text-sm text-destructive">{parsed.error || t('Imeshindikana kupakia ratiba. Angalia muunganisho au ruhusa zako.', 'Could not load timetable. Check your connection or permissions.')}</p> : <>
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <StatCard index={0} label={t("Vipindi vya kufundisha", "Teaching periods")} value={summary.teaching} icon={Clock} tone="primary" sub={`${className} · ${stream}`} />
        <StatCard index={1} label={t("Masomo", "Subjects")} value={new Set(timetable.subjectLoad.map(s => s.subject.toLowerCase())).size} icon={CalendarDays} tone="accent" sub={t("Kwenye ratiba hii", "On this timetable")} />
        <StatCard index={2} label={t("Walimu", "Teachers")} value={new Set(timetable.subjectLoad.map(s => s.teacher.toLowerCase())).size} icon={User} tone="emerald" sub={t("Majina kwenye ratiba hii", "Names on this timetable")} />
        <StatCard index={3} label={t("Vipindi huru", "Free periods")} value={summary.free} icon={CalendarDays} tone="slate" sub={t(`${summary.breaks} vya mapumziko vimeondolewa`, `${summary.breaks} break slots excluded`)} />
      </div>
      <ChartPanel title={t("Wiki kwa mtazamo", "Week at a glance")} hint={`${className} · ${t("Umbi", "Stream")} ${stream}`}><WeekUtilisation timetable={timetable} /></ChartPanel>
      <section className="overflow-hidden rounded-2xl bg-card">
        <div className="space-y-1 p-5"><h2 className="text-lg font-semibold">{className} · {t("Umbi", "Stream")} {stream}</h2><p className="text-sm text-muted-foreground">{currentData ? t('Ratiba iliyohifadhiwa', 'Saved timetable') : t('Bado hakuna vipindi vilivyohifadhiwa. Chagua kipindi huru kuanza.', 'No saved lessons yet. Select a free period to begin.')}{!canEdit ? t(' Una ruhusa ya kusoma pekee.', ' You have read-only access.') : ''}</p></div>
        <div className="overflow-x-auto"><Table className="min-w-[850px]"><TableHeader><TableRow><TableHead>{t("Muda", "Time")}</TableHead>{timetable.days.map(day => <TableHead key={day} className="text-center">{day}</TableHead>)}</TableRow></TableHeader><TableBody>
          {timetable.periods.map((period, pi) => <TableRow key={period.id}><TableCell className="min-w-32"><span className="block text-sm font-semibold">{period.label}</span><span className="text-xs tabular-nums text-muted-foreground">{period.time}</span></TableCell>{timetable.days.map((day, di) => {
            const slot = timetable.grid[pi][di]
            return <TableCell key={day} className="p-2 text-center">{period.isBreak ? <span className="text-xs text-muted-foreground">{period.label}</span> : canEdit ? <button type="button" onClick={() => openCell(day, period.id, period.label, slot)} aria-label={`${slot ? t('Hariri', 'Edit') : t('Ongeza', 'Add')} ${day} ${period.label}`} className="min-h-16 w-full rounded-lg p-2 text-sm transition-colors hover:bg-muted focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring">{slot ? <><span className="block font-semibold">{slot.subject}</span><span className="block text-xs text-muted-foreground">{slot.teacher}{slot.room ? ` · ${slot.room}` : ''}</span></> : <span className="text-xs text-muted-foreground">t('+ Ongeza somo', '+ Add lesson')</span>}</button> : slot ? <span className="text-sm">{slot.subject}<span className="block text-xs text-muted-foreground">{slot.teacher} · {slot.room}</span></span> : <span className="text-xs text-muted-foreground">{t('Huru', 'Free')}</span>}</TableCell>
          })}</TableRow>)}
        </TableBody></Table></div>
      </section>
    </>}
    <Dialog open={!!editing} onOpenChange={open => { if (!open && !busy) setEditing(null) }}><DialogContent className="max-w-md"><DialogHeader><DialogTitle className="flex items-center gap-2"><Pencil className="h-4 w-4" />{editing?.day} · {editing?.periodLabel}</DialogTitle><DialogDescription>{className} · Stream {stream}. {t("Weka jina linaloendana la mwalimu na chumba ili mgongano upimwe.", "Enter a consistent teacher and room name so clashes can be checked.")}</DialogDescription></DialogHeader>
      <form className="space-y-4" onSubmit={e => { e.preventDefault(); void save({ subject, teacher, room }) }}>
        <label htmlFor="tt-subject" className="block space-y-1 text-sm font-medium"><span>{t("Somo", "Subject")}</span><Input id="tt-subject" value={subject} onChange={e => setSubject(e.target.value)} maxLength={80} required /></label>
        <label htmlFor="tt-teacher" className="block space-y-1 text-sm font-medium"><span>{t("Mwalimu", "Teacher")}</span><Input id="tt-teacher" value={teacher} onChange={e => setTeacher(e.target.value)} maxLength={80} required /></label>
        <label htmlFor="tt-room" className="block space-y-1 text-sm font-medium"><span>{t("Chumba (hiari)", "Room (optional)")}</span><Input id="tt-room" value={room} onChange={e => setRoom(e.target.value)} maxLength={80} /></label>
        {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
        <div className="flex flex-wrap gap-2"><Button type="submit" disabled={busy}>{busy && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}{busy ? t('Inahifadhi…', 'Saving…') : t('Hifadhi somo', 'Save lesson')}</Button>{editing?.expected && <Button type="button" variant="outline" disabled={busy} onClick={() => { if (window.confirm(t('Ondoa somo hili?', 'Clear this lesson?'))) void save(null) }}>{t("Ondoa somo", "Clear lesson")}</Button>}<Button type="button" variant="ghost" disabled={busy} onClick={() => setEditing(null)}>{t("Ghairi", "Cancel")}</Button></div>
      </form>
    </DialogContent></Dialog>
  </div>
}
