'use client'
import * as React from 'react'
import { collection, orderBy, query } from 'firebase/firestore'
import { useCollection, useFirestore, useMemoFirebase } from '@/firebase'
import { useAuth } from '@/hooks/use-auth'
import { useToast } from '@/hooks/use-toast'
import { useT } from '@/lib/i18n/locale-context'
import { EXPENSE_CATEGORIES, recordExpense, voidExpense, filterExpenses, expensesCsv, type ExpenseRow } from '@/lib/finance/expenses'
import { formatTZS } from '@/lib/finance-engine'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'

export function ExpenseRegister() {
  const db = useFirestore(), { user, role } = useAuth(), { toast } = useToast()
  const [busy, setBusy] = React.useState(false)
  const t = useT()
  const [from, setFrom] = React.useState(''), [to, setTo] = React.useState(''), [category, setCategory] = React.useState(''), [search, setSearch] = React.useState('')
  const q = useMemoFirebase(() => query(collection(db, 'schools', 'school-001', 'expense_entries'), orderBy('date', 'desc')), [db])
  const { data, isLoading, error } = useCollection<ExpenseRow>(q)
  const voidsQuery = useMemoFirebase(() => query(collection(db, 'schools', 'school-001', 'expense_voids')), [db])
  const { data: voids, isLoading: voidsLoading, error: voidsError } = useCollection<{ id: string; reason: string; actorUid: string }>(voidsQuery)
  const voidMap = React.useMemo(() => new Map((voids ?? []).map(item => [item.id, item])), [voids])
  const loading = isLoading || voidsLoading || (!data && !error) || (!voids && !voidsError)
  const invalidRange = !!from && !!to && from > to
  const filtered = React.useMemo(() => filterExpenses(data ?? [], { from, to, category, search }), [data, from, to, category, search])
  const activeEntries = React.useMemo(() => filtered.filter(item => !voidMap.has(item.id)), [filtered, voidMap])
  function exportCsv() {
    if (loading || error || voidsError || invalidRange || !activeEntries.length) return
    const url = URL.createObjectURL(new Blob([expensesCsv(activeEntries)], { type: 'text/csv;charset=utf-8' }))
    const link = document.createElement('a'); link.href = url; link.download = 'expense-register.csv'; link.click()
    setTimeout(() => URL.revokeObjectURL(url), 1000)
  }
  const allowed = role === 'ADMIN' || role === 'SUPER_ADMIN' || role === 'BURSAR' || role === 'ACCOUNTANT'
  async function voidEntry(item: ExpenseRow) {
    if (!user || (role !== 'ADMIN' && role !== 'SUPER_ADMIN') || busy) return
    const reason = window.prompt(`Why should ${item.description} (${formatTZS(item.amount)}) be voided? The entry remains in history.`)
    if (reason === null) return
    if (reason.trim().length < 5 || reason.trim().length > 500) { toast({ variant: 'destructive', title: 'Reason required', description: 'Enter 5–500 characters.' }); return }
    if (!window.confirm('Void this expense? It will be excluded from totals and CSV exports. This cannot be undone here.')) return
    setBusy(true)
    try { await voidExpense(db, item.id, reason, user.uid); toast({ title: 'Expense voided', description: 'The original entry and reason remain in the register.' }) }
    catch (e) { toast({ variant: 'destructive', title: t('Imeshindwa kufuta matumizi', 'Could not void expense'), description: e instanceof Error ? e.message : t('Angalia muunganisho wako.', 'Check your connection.') }) }
    finally { setBusy(false) }
  }
  async function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const form = event.currentTarget, values = new FormData(form)
    if (!user || !allowed || busy) return
    setBusy(true)
    try {
      await recordExpense(db, { date: String(values.get('date') ?? ''), category: String(values.get('category') ?? ''), description: String(values.get('description') ?? ''), amount: Number(values.get('amount')), payee: String(values.get('payee') ?? ''), reference: String(values.get('reference') ?? ''), actorUid: user.uid, actorEmail: user.email ?? '' })
      form.reset(); toast({ title: t('Matumizi yamerekodiwa', 'Expense recorded'), description: t('Hii inarekodi malipo lililofanywa tayari; haihamishi pesa.', 'This records a payment already made; it does not move money.') })
    } catch (e) { toast({ variant: 'destructive', title: t('Matumizi hayajarekodiwa', 'Expense not recorded'), description: e instanceof Error ? e.message : t('Angalia muunganisho wako na ujaribu tena.', 'Check your connection and try again.') }) }
    finally { setBusy(false) }
  }
  return <div className="space-y-5">
    <div className="rounded-2xl border bg-card p-5 space-y-2"><h2 className="text-lg font-semibold">{t("Matumizi & fedha ndogo", "Spending & petty cash")}</h2><p className="text-sm text-muted-foreground">{t("Rekodi matumizi yaliyolipwa tayari, tofauti na ada za wanafunzi. Maingizo si idhini, salio la fedha, wala uthibitisho wa malipo. Maombi ya zamani ya fedha ndogo na ripoti za matumizi za zamani ni tofauti na hayajumuishwa hapa. Msimamizi anaweza kufuta uingizi usio sahihi kwa sababu; ikihitajika weka mbadala kando. Viambatisho vya risiti havipatikani bado.", "Record expenses already paid, separately from student fees. Entries are not approvals, a cash balance, or proof of payment. Existing petty-cash requests and old expenditure reports are separate and are not included here. An administrator can void an incorrect entry with a reason; enter a replacement separately if needed. Receipt attachments are not available yet.")}</p></div>
    {allowed && <form onSubmit={submit} className="rounded-2xl border bg-card p-5 grid gap-4 sm:grid-cols-2">
      <h3 className="font-semibold sm:col-span-2">{t("Rekodi matumizi yaliyolipwa", "Record a paid expense")}</h3>
      <label className="text-sm space-y-1"><span>{t("Tarehe iliyolipwa", "Date paid")}</span><Input type="date" name="date" required /></label>
      <label className="text-sm space-y-1"><span>{t("Aina", "Category")}</span><select name="category" className="h-10 w-full rounded-md border bg-background px-3" required defaultValue=""><option value="" disabled>{t("Chagua aina", "Choose category")}</option>{EXPENSE_CATEGORIES.map(c => <option key={c}>{c}</option>)}</select></label>
      <label className="text-sm space-y-1"><span>{t("Maelezo", "Description")}</span><Input name="description" minLength={3} maxLength={300} required /></label>
      <label className="text-sm space-y-1"><span>{t("Kiasi (TZS)", "Amount (TZS)")}</span><Input type="number" name="amount" min="1" max="1000000000000" step="1" required /></label>
      <label className="text-sm space-y-1"><span>{t("Imelipwa kwa (hiari)", "Paid to (optional)")}</span><Input name="payee" maxLength={120} /></label>
      <label className="text-sm space-y-1"><span>{t("Risiti au kitambulisho cha malipo (hiari)", "Receipt or payment reference (optional)")}</span><Input name="reference" maxLength={120} /></label>
      <div className="sm:col-span-2"><Button disabled={busy || !!error || !!voidsError || loading}>{busy ? t('Inahifadhi…', 'Saving…') : t('Rekodi matumizi', 'Record expense')}</Button></div>
    </form>}
    <section className="rounded-2xl border bg-card p-5 space-y-4"><h3 className="font-semibold">{t("Sajili ya matumizi", "Expense register")}</h3>
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <label className="text-sm space-y-1"><span>{t("Kutoka", "From")}</span><Input type="date" value={from} onChange={e => setFrom(e.target.value)} /></label>
        <label className="text-sm space-y-1"><span>{t("Hadi", "To")}</span><Input type="date" value={to} onChange={e => setTo(e.target.value)} /></label>
        <label className="text-sm space-y-1"><span>{t("Kichujio cha aina", "Category filter")}</span><select aria-label={t("Kichujio cha aina", "Category filter")} value={category} onChange={e => setCategory(e.target.value)} className="h-10 w-full rounded-md border bg-background px-3"><option value="">{t("Aina zote", "All categories")}</option>{EXPENSE_CATEGORIES.map(c => <option key={c}>{c}</option>)}</select></label>
        <label className="text-sm space-y-1"><span>{t("Tafuta maelezo", "Search details")}</span><Input value={search} onChange={e => setSearch(e.target.value)} placeholder={t("Maelezo, aliyelipwa au kitambulisho", "Description, payee or reference")} /></label>
      </div>
      {invalidRange && <p role="alert" className="text-sm text-destructive">{t("Tarehe ya kuanza isipokuwa baada ya tarehe ya mwisho.", "Start date must not be after end date.")}</p>}
      {loading ? <p className="text-sm">{t("Inapakia matumizi na historia ya kufutwa…", "Loading expenses and void history…")}</p> : error || voidsError ? <p role="alert" className="text-sm text-destructive">{t("Matumizi hayakupakikwa. Angalia ufikiaji na muunganisho wako.", "Expenses could not be loaded. Check your access and connection.")}</p> : invalidRange ? null : !filtered.length ? <p className="text-sm text-muted-foreground">{t("Hakuna matumizi yanayolingana na vichujio hivi.", "No expenses match these filters.")}</p> : <><div className="flex flex-wrap items-center justify-between gap-3"><p className="text-sm text-muted-foreground">{t(`${filtered.length} maingizo yanayolingana`, `${filtered.length} matching entries`)} · {t(`${filtered.length - activeEntries.length} yamefutwa`, `${filtered.length - activeEntries.length} voided`)} · {t("jumla hai:", "active total:")} {formatTZS(activeEntries.reduce((sum, item) => sum + (typeof item.amount === 'number' && Number.isFinite(item.amount) ? item.amount : 0), 0))}. {t("Si salio la fedha.", "Not a cash balance.")}</p><Button type="button" variant="outline" disabled={!activeEntries.length} onClick={exportCsv}>{t("Safirisha CSV za uingizi hai", "Export active entries CSV")}</Button></div><div className="overflow-x-auto"><table className="w-full min-w-[680px] text-sm text-left"><thead><tr className="border-b"><th className="p-2">{t("Tarehe", "Date")}</th><th className="p-2">{t("Maelezo", "Description")}</th><th className="p-2">{t("Aina", "Category")}</th><th className="p-2">{t("Imelipwa kwa / kitambulisho", "Paid to / reference")}</th><th className="p-2 text-right">{t("Kiasi", "Amount")}</th><th className="p-2">{t("Hali", "Status")}</th></tr></thead><tbody>{filtered.map(item => <tr key={item.id} className="border-b"><td className="p-2">{item.date}</td><td className="p-2">{item.description}</td><td className="p-2">{item.category}</td><td className="p-2">{item.payee || '—'}{item.reference ? ` · ${item.reference}` : ''}</td><td className="p-2 text-right">{formatTZS(item.amount)}</td><td className="p-2">{voidMap.has(item.id) ? <span className="text-destructive">{t("Imefutwa", "Voided")} · {voidMap.get(item.id)?.reason} · UID {voidMap.get(item.id)?.actorUid}</span> : (role === 'ADMIN' || role === 'SUPER_ADMIN') ? <Button type="button" variant="outline" size="sm" disabled={busy} onClick={() => void voidEntry(item)}>{t("Futa", "Void")}</Button> : t('Hai', 'Active')}</td></tr>)}</tbody></table></div></>}
    </section>
  </div>
}
