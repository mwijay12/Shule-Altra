'use client'

import * as React from 'react'
import { collection, orderBy, query } from 'firebase/firestore'
import { useCollection, useFirestore, useMemoFirebase } from '@/firebase'
import { useToast } from '@/hooks/use-toast'
import { Button } from '@/components/ui/button'
import { changeStudentStatus, studentStatus, type StudentStatus } from '@/lib/student-status'
import type { Student } from '@/types/student'
import { useT } from '@/lib/i18n/locale-context'

const STATUS_SW: Record<string, string> = { Active: 'Hai', Suspended: 'Imesimamishwa', Archived: 'Imehifadhiwa', Inactive: 'Haihatimani' };

export function StatusManagement({ student, actor, onSaved }: { student: Student; actor: { uid: string; email: string }; onSaved: (status: StudentStatus) => void }) {
  const db = useFirestore(); const { toast } = useToast()
  const t = useT()
  const current = studentStatus(student.status)
  const [next, setNext] = React.useState<StudentStatus>(current)
  const [reason, setReason] = React.useState('')
  const [busy, setBusy] = React.useState(false)
  const [error, setError] = React.useState('')
  const historyQuery = useMemoFirebase(() => query(collection(db, 'schools', 'school-001', 'students', student.id, 'statusHistory'), orderBy('createdAt', 'desc')), [db, student.id])
  const { data: history, isLoading, error: historyError } = useCollection<any>(historyQuery)
  React.useEffect(() => { setNext(current); setReason(''); setError('') }, [student.id, current])
  async function submit(event: React.FormEvent) {
    event.preventDefault(); if (busy) return
    if (reason.trim().length < 5) { setError(t('Weka sababu ya herufi angalau 5.', 'Enter a reason of at least 5 characters.')); return }
    if (next === current) { setError(t('Chagua hali tofauti.', 'Choose a different status.')); return }
    if (!window.confirm(t(`Badilisha ${student.name} kutoka ${current} kwenda ${next}? Sababu itahifadhiwa kwenye historia ya hali.`, `Change ${student.name} from ${current} to ${next}? The reason will be saved in the status history.`))) return
    setBusy(true); setError('')
    try {
      await changeStudentStatus(db, student.id, next, reason, actor)
      onSaved(next); setReason('')
      toast({ title: t('Hali imesasishwa', 'Status updated'), description: t('Rekodi nyingine za mwanafunzi hazikufutwa.', 'The learner’s other records were not deleted.') })
    } catch (err) { setError(err instanceof Error ? err.message : t('Imeshindwa kuhifadhi. Angalia muunganisho na ruhusa zako.', 'Could not save. Check your connection and permissions.')) }
    finally { setBusy(false) }
  }
  return <section className="space-y-4 border-t border-border pt-6" aria-label={t("Usimamizi wa hali ya mwanafunzi", "Student status management")}>
    <div><h3 className="text-lg font-semibold">{t("Hali ya mwanafunzi", "Student status")}</h3><p className="mt-1 text-sm text-muted-foreground">{t("Hali ya sasa:", "Current status:")} <strong className="text-foreground">{current}</strong>. {t("Wanafunzi waliohifadhiwa hufichwa kwenye sajili msingi, si kufutwa. Moduli nyingine bazo zinaweza kuwaonyesha.", "Archived students are hidden from the default student register, not deleted. Other modules may still show them.")}</p></div>
    <form onSubmit={submit} className="space-y-3">
      <label htmlFor="student-status" className="block text-sm font-medium">{t("Badilisha hali", "Change status")}</label>
      <select id="student-status" value={next} onChange={event => setNext(event.target.value as StudentStatus)} className="flex h-10 w-full rounded-md border border-input bg-background px-3 text-sm"><option value="Active">{t("Hai", "Active")}</option><option value="Suspended">{t("Imesimamishwa", "Suspended")}</option><option value="Archived">{t("Imehifadhiwa (mf. nakala au makosa)", "Archived (e.g. duplicate or mistake)")}</option></select>
      <label htmlFor="status-reason" className="block text-sm font-medium">{t("Sababu ya mabadiliko", "Reason for change")}</label>
      <textarea id="status-reason" value={reason} maxLength={500} onChange={event => setReason(event.target.value)} rows={3} className="w-full rounded-md border border-input bg-background p-3 text-sm" placeholder={t("Eleza kwa ufupi mabadiliko", "Briefly explain the change")} aria-describedby="status-reason-note" />
      <p id="status-reason-note" className="text-xs text-muted-foreground">{t("Lazima. Weka sababu kwa ufupi na epuka maelezo nyeti isiyohitajika. Wasimamizi pekee wanaona historia.", "Required. Keep the reason brief and avoid unnecessary sensitive details. Only administrators can view the history.")}</p>
      {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
      <Button type="submit" variant="outline" disabled={busy || next === current}>{busy ? t('Inahifadhi…', 'Saving…') : t('Hifadhi hali', 'Save status')}</Button>
    </form>
    <div><h4 className="text-sm font-semibold">{t("Historia ya hali", "Status history")}</h4>
      {isLoading ? <p className="mt-2 text-sm text-muted-foreground">{t("Inapakia historia…", "Loading history…")}</p> : historyError ? <p className="mt-2 text-sm text-destructive">{t("Imeshindwa kupakia historia. Angalia muunganisho na ruhusa zako.", "Could not load history. Check your connection and permissions.")}</p> : !history?.length ? <p className="mt-2 text-sm text-muted-foreground">{t("Hakuna mabadiliko ya hali yaliyorekodiwa bado.", "No status changes recorded yet.")}</p> : <ul className="mt-2 divide-y divide-border">{history.map((item: any) => <li key={item.id} className="space-y-1 py-3 text-sm"><p className="font-medium">{item.from} → {item.to}</p><p className="break-words text-muted-foreground">{item.reason}</p><p className="text-xs text-muted-foreground">{item.actorEmail || t('Msimamizi', 'Administrator')} · {item.createdAt?.toDate ? item.createdAt.toDate().toLocaleString() : t('Tarehe inasubiri', 'Date pending')}</p></li>)}</ul>}
    </div>
  </section>
}
