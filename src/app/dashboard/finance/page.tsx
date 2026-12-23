"use client"

import * as React from "react"
import { useState, useMemo } from "react"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Button } from "@/components/ui/button"
import {
  Search,
  Plus,
  FileSpreadsheet,
  Loader2,
  Activity,
  Zap,
  ShieldCheck,
  History,
  AlertTriangle,
  Scale,
  QrCode,
  Smartphone,
  Info,
  CheckCircle2,
  Copy,
  Receipt
} from "lucide-react"
import { Input } from "@/components/ui/input"
import { Badge } from "@/components/ui/badge"
import { StatusBadge } from "@/components/ui/status-badge"
import { EmptyState } from "@/components/ui/empty-state"
import { useT } from "@/lib/i18n/locale-context"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
  DialogFooter
} from "@/components/ui/dialog"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { useToast } from "@/hooks/use-toast"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { cn } from "@/lib/utils"
import { exportToExcel } from "@/lib/export-utils"
import { processPaymentTransaction, formatTZS, formatTZSCompact } from "@/lib/finance-engine"
import { useInstitutionalReconciliation } from "@/hooks/use-finance"
import { ExpenseRegister } from "@/components/finance/expense-register"
import { SupplierRegister } from "@/components/suppliers/supplier-register"
import { useFirestore, useUser, useCollection, useMemoFirebase } from "@/firebase"
import { collection, query, orderBy, doc, Timestamp } from "firebase/firestore"
import { Progress } from "@/components/ui/progress"
import { AnimatedNumber } from "@/components/ui/animated-number"
import { StatCard } from "@/components/admin/stat-card"
import { FeesByClass, RegisterSplit, ChartPanel } from "@/components/admin/module-charts"
import type { Transaction } from "@/types/finance"
import type { Student } from "@/types/student"
import { useSchoolLevel } from "@/lib/academics/use-school-level"
import { classFee } from "@/lib/demo/seed-data"
import { WaveSection } from '@/components/motion/wave-section';

const BUDGETS = {
  "Science Lab": 500000,
  "Sports": 300000,
  "Admin": 1000000,
  "Maintenance": 400000,
  "Transport": 600000
}

export default function FinancePage() {
  const { toast } = useToast()
  const t = useT()
  const db = useFirestore()
  const { user } = useUser()
  const { collected, outstanding, target, collectionRate, isLoading, transactions, pending, disputed, weeklyTotal } = useInstitutionalReconciliation()

  const [isProcessing, setIsProcessing] = useState(false)
  const [activeTab, setActiveTab] = useState("forensic-ledger")
  React.useEffect(() => {
    const syncTab = () => { if (window.location.hash === "#record-payment") setActiveTab("record-payment") }
    syncTab()
    window.addEventListener("hashchange", syncTab)
    return () => window.removeEventListener("hashchange", syncTab)
  }, [])
  const [ledgerSearch, setLedgerSearch] = useState("")

  const studentsQuery = useMemoFirebase(() => query(collection(db, "schools", "school-001", "students"), orderBy("name", "asc")), [db])
  const { data: students } = useCollection<Student>(studentsQuery)

  const filteredTransactions = useMemo(() => {
    return (transactions as unknown as Transaction[]).filter(t =>
      t.controlNumber?.toLowerCase().includes(ledgerSearch.toLowerCase()) ||
      t.studentName?.toLowerCase().includes(ledgerSearch.toLowerCase()) ||
      t.transactionReference?.toLowerCase().includes(ledgerSearch.toLowerCase())
    )
  }, [ledgerSearch, transactions])

  const handleProcessManualPayment = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    setIsProcessing(true)
    const form = e.currentTarget
    const formData = new FormData(form)

    try {
      await processPaymentTransaction(db, {
        studentId: formData.get("studentId") as string,
        amount: parseFloat(formData.get("amount") as string),
        controlNumber: (formData.get("controlNumber") as string || "").trim(),
        feeType: formData.get("feeType") as any,
        paymentMethod: formData.get("method") as any,
        recordedBy: user?.email || "Finance Officer",
        academicYear: new Date().getFullYear(),
        deviceInfo: navigator.userAgent,
        notes: formData.get("notes") as string
      })

      form.reset()
      setActiveTab("forensic-ledger")
      toast({ title: t("Malipo yamerekodiwa", "Payment recorded"), description: t("Daftari na salio la mwanafunzi vimesasishwa. Kipengele hiki umethibitisha wewe, si mtoa huduma wa malipo.", "The ledger and student balance have been updated. This entry was confirmed by you, not by a payment provider.") })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Malipo hayajarekodiwa", "Payment not recorded"), description: err?.issues?.[0]?.message || err.message || t("Angalia maelezo kisha jaribu tena.", "Check the details and try again.") })
    } finally {
      setIsProcessing(false)
    }
  }

  const copyToClipboard = async (text: string) => {
    try {
      await navigator.clipboard.writeText(text)
      toast({ title: t("Kumbukumbu imekotolewa", "Reference copied"), description: t("Kumbukumbu za ndani za rekodi haziwezi kutumika kulipa.", "Internal record references cannot be used to make a payment.") })
    } catch {
      toast({ variant: "destructive", title: t("Imeshindikana kunakili kumbukumbu", "Could not copy reference"), description: t("Chagua maandishi ya kumbukumbu kisha kunakili mkono.", "Select the reference text and copy it manually.") })
    }
  }

  return (
    <div className="mx-auto max-w-full space-y-5 pb-16">
      <WaveSection as="div" className="flex flex-col items-start justify-between gap-4 border-b border-border pb-4 sm:flex-row sm:items-end">
        <div className="min-w-0">
          <h1 data-wave="heading" className="font-headline text-xl font-semibold tracking-tight text-foreground sm:text-2xl">
            {t("Fedha za Shule", "School finance")}
          </h1>
          <p data-wave="subcopy" className="mt-1 text-sm text-muted-foreground">
            {t("Rekodi malipo yaliyothibitisha, angalia salio la wanafunzi, fuatilia matumizi.", "Record confirmed payments, review student balances, and track expenses.")}
            {' '}
            <span className="font-medium tabular-nums text-foreground">
              <AnimatedNumber value={collectionRate} format={(n) => n.toFixed(1)} suffix="%" /> {t("imekusanywa", "collected")}
            </span>
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <Button
            type="button"
            onClick={() => {
              setActiveTab("record-payment")
              document.getElementById("finance-tabs")?.scrollIntoView({
                behavior: window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth",
                block: "start",
              })
            }}
            className="min-h-11 rounded-lg bg-primary px-4 text-sm font-medium text-primary-foreground hover:bg-primary/90"
          >
            <Plus className="mr-1.5 h-4 w-4" />
            {t("Rekodi malipo", "Record payment")}
          </Button>
          <Button
            type="button"
            variant="outline"
            onClick={() => exportToExcel(students || [], "Financial_Audit_Ledger")}
            className="min-h-11 rounded-lg px-3.5 text-sm font-medium"
          >
            <FileSpreadsheet className="mr-1.5 h-4 w-4" />
            {t("Safirisha daftari", "Export ledger")}
          </Button>
        </div>
      </WaveSection>

      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        {[
          {
            label: "Revenue (7D)",
            value: weeklyTotal,
            format: formatTZS,
            icon: Zap,
            tone: "emerald" as const,
            sub: "Verified in last 7 days",
          },
          {
            label: "Outstanding Fees",
            value: outstanding,
            format: formatTZS,
            icon: Scale,
            tone: "amber" as const,
            progress: collectionRate,
            ratioLabel: "Collection rate",
          },
          {
            label: "Awaiting confirmation",
            value: pending,
            icon: History,
            tone: "primary" as const,
            sub: "Pending payment receipts",
          },
          {
            label: "Audit Disputes",
            value: disputed,
            icon: AlertTriangle,
            tone: "rose" as const,
            sub: "Flagged for review",
          },
        ].map((stat, i) => (
          <StatCard key={stat.label} index={i} {...stat} />
        ))}
      </div>

      <div className="grid gap-4 lg:grid-cols-2" data-reveal>
        <ChartPanel title={t("Inadaiwa kwa darasa", "Outstanding by class")} hint={t("Salio liko wapi, makubwa kwanza", "Where the balance sits, largest first")}>
          <FeesByClass students={students ?? []} />
        </ChartPanel>
        <ChartPanel title={t("Muundo wa sajili", "Register composition")} hint={t("Wabweni na wanafunzi wa mchana nyuma ya namba hizi", "Boarding and day scholars behind these figures")}>
          <RegisterSplit students={students ?? []} />
        </ChartPanel>
      </div>

      <Tabs id="finance-tabs" value={activeTab} onValueChange={setActiveTab} className="space-y-5">
        <TabsList className="flex h-auto w-full flex-wrap justify-start gap-1 rounded-xl border border-border bg-muted/40 p-1 sm:w-fit">
          <TabsTrigger value="reconciliation" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Madeni Kuu", "Global Balances")}</TabsTrigger>
          <TabsTrigger value="forensic-ledger" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Daftari la Malipo", "Payment Ledger")}</TabsTrigger>
          <TabsTrigger value="control-number" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Kumbukumbu za Malipo", "Payment references")}</TabsTrigger>
          <TabsTrigger value="suppliers" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Wasambazaji", "Suppliers")}</TabsTrigger>
          <TabsTrigger value="expenses" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Matumizi", "Expenses")}</TabsTrigger>
          <TabsTrigger value="record-payment" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Rekodi Malipo", "Record Payment")}</TabsTrigger>
          <TabsTrigger value="fee-structure" className="min-h-9 rounded-lg px-3.5 text-xs font-medium">{t("Mwundo wa Ada", "Fee structure")}</TabsTrigger>
        </TabsList>

        <TabsContent value="suppliers"><SupplierRegister /></TabsContent>
        <TabsContent value="expenses"><ExpenseRegister /></TabsContent>
        <TabsContent value="reconciliation" className="space-y-4">
          <Card className="overflow-hidden rounded-xl border border-border bg-card">
            <CardHeader className="flex flex-col items-start justify-between gap-3 border-b border-border bg-muted/20 p-4 sm:flex-row sm:items-center sm:p-5">
              <div>
                <CardTitle className="text-base font-semibold text-foreground">{t("Madeni ya ada ya wanafunzi", "Student fee balances")}</CardTitle>
                <CardDescription className="text-xs text-muted-foreground">Expected, collected, and remaining balances per learner</CardDescription>
              </div>
              <Button
                variant="outline"
                size="sm"
                onClick={() => exportToExcel(students || [], "Financial_Audit_Ledger")}
                className="min-h-10 rounded-lg px-3.5 text-xs font-medium"
              >
                <FileSpreadsheet className="mr-1.5 h-3.5 w-3.5" /> Export Excel
              </Button>
            </CardHeader>
            <CardContent className="overflow-x-auto p-0">
              <Table className="min-w-[720px]">
                <TableHeader className="bg-muted/20">
                  <TableRow className="h-11 border-b border-border">
                    <TableHead className="pl-5 text-xs font-semibold">{t("Mwanafunzi", "Student")}</TableHead>
                    <TableHead className="text-right text-xs font-semibold">{t("Inatarajiwa", "Expected")}</TableHead>
                    <TableHead className="text-right text-xs font-semibold">{t("Imekusanywa", "Collected")}</TableHead>
                    <TableHead className="text-right text-xs font-semibold">{t("Salio", "Balance")}</TableHead>
                    <TableHead className="pr-5 text-right text-xs font-semibold">{t("Hali", "Status")}</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody className="sd-stagger-rows">
                  {isLoading ? (
                    <TableRow><TableCell colSpan={5} className="h-32 text-center text-sm text-muted-foreground"><Loader2 className="mr-2 inline h-4 w-4 animate-spin" /> Loading balances...</TableCell></TableRow>
                  ) : students?.map((s) => (
                    <TableRow key={s.id} className="border-b border-border last:border-none hover:bg-muted/30">
                      <TableCell className="py-3.5 pl-5">
                        <p className="truncate text-sm font-medium text-foreground" title={s.name}>{s.name}</p>
                        <p className="font-mono text-xs text-muted-foreground">{s.id} · {s.class}</p>
                      </TableCell>
                      <TableCell className="text-right text-sm tabular-nums text-foreground">{formatTZS((s.totalFeesExpected || 0) + (s.arrears || 0))}</TableCell>
                      <TableCell className="text-right text-sm tabular-nums text-foreground">{formatTZS(s.totalPaid || 0)}</TableCell>
                      <TableCell className="text-right text-sm font-semibold tabular-nums text-foreground">
                        {formatTZS(s.balance || 0)}
                      </TableCell>
                      <TableCell className="pr-5 text-right">
                        <StatusBadge status={(s.balance || 0) <= 0 ? 'Cleared' : 'Outstanding'} />
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="fee-structure" className="space-y-4">
          <FeeStructurePanel students={students ?? []} />
        </TabsContent>

        <TabsContent value="control-number">
          <section className="max-w-2xl space-y-4 rounded-xl border border-border bg-card p-5 sm:p-6">
            <h2 className="text-lg font-semibold text-foreground">{t("Kuhusu kumbukumbu za malipo", "About payment references")}</h2>
            <p className="text-sm leading-relaxed text-muted-foreground">{t("Namba halisi ya kudhibiti lazima itoke kwenye benki yako au mtoa huduma wa malipo. Mfumo huu kwa sasa hutengeneza namba ya kudhibiti inayolipika wala hutumia maelekezo ya malipo.", "A real control number must come from your bank or payment provider. This system does not currently create a payable control number or send payment instructions.")}</p>
            <p className="text-sm leading-relaxed text-muted-foreground">{t("Kwa malipo yaliyothibitishwa tayari nje ya mfumo, yarekodi mkono na weka kumbukumbu ya mtoa huduma ukiwa nayo. Ikiachwa tupu, kumbukumbu ya ndani ya rekodi hutengenezwa; haiwezi kulipia.", "For a payment already confirmed outside the system, record it manually and enter the provider reference if you have one. If left blank, an internal record reference is created; it cannot be used to pay.")}</p>
            <Button type="button" onClick={() => setActiveTab("record-payment")}>{t("Rekodi malipo yaliyothibitishwa", "Record a confirmed payment")}</Button>
          </section>
        </TabsContent>

        <TabsContent value="record-payment" className="space-y-4">
          <div className="mx-auto max-w-2xl">
            <Card className="rounded-xl border border-border bg-card p-5 sm:p-6">
              <CardHeader className="mb-6 p-0">
                <CardTitle className="text-lg font-semibold text-foreground">{t("Rekodi Malipo ya Taasisi", "Record Institutional Payment")}</CardTitle>
                <CardDescription className="mt-1 text-xs leading-relaxed text-muted-foreground">Only record payments you have independently confirmed. This does not charge a parent or verify a payment with a provider.</CardDescription>
              </CardHeader>
              <form onSubmit={handleProcessManualPayment} className="space-y-5">
                <div className="space-y-4">
                  <div className="space-y-1.5">
                    <Label className="text-xs font-medium text-foreground">{t("Mwanafunzi", "Student")}</Label>
                    <Select name="studentId" required>
                      <SelectTrigger className="min-h-11 rounded-lg border border-input bg-card px-3 text-sm"><SelectValue placeholder={t("Chagua mwanafunzi...", "Select student...")} /></SelectTrigger>
                      <SelectContent className="rounded-lg">
                        {students?.map(s => <SelectItem key={s.id} value={s.id}>{s.name} ({s.id})</SelectItem>)}
                      </SelectContent>
                    </Select>
                  </div>

                  <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                    <div className="space-y-1.5">
                      <Label className="text-xs font-medium text-foreground">Fee Type</Label>
                      <Select name="feeType" defaultValue="Tuition">
                        <SelectTrigger className="min-h-11 rounded-lg border border-input bg-card px-3 text-sm"><SelectValue /></SelectTrigger>
                        <SelectContent className="rounded-lg">
                          <SelectItem value="Tuition">{t("Ada ya masomo", "Tuition Fee")}</SelectItem>
                          <SelectItem value="Transport">{t("Usafiri", "Transport")}</SelectItem>
                          <SelectItem value="Meals">{t("Chakula", "Meals")}</SelectItem>
                          <SelectItem value="Uniform">{t("Ya kuivaa", "Uniform")}</SelectItem>
                          <SelectItem value="Exam Fee">{t("Upimaji", "Assessment")}</SelectItem>
                          <SelectItem value="Other">{t("Nyingine", "Other")}</SelectItem>
                        </SelectContent>
                      </Select>
                    </div>
                    <div className="space-y-1.5">
                      <Label className="text-xs font-medium text-foreground">Amount (TZS)</Label>
                      <Input name="amount" type="number" min="1" step="1" placeholder="50000" required className="min-h-11 rounded-lg tabular-nums" />
                    </div>
                  </div>

                  <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                    <div className="space-y-1.5">
                      <Label className="text-xs font-medium text-foreground">{t("Njia", "Method")}</Label>
                      <Select name="method" defaultValue="Cash">
                        <SelectTrigger className="min-h-11 rounded-lg border border-input bg-card px-3 text-sm"><SelectValue /></SelectTrigger>
                        <SelectContent className="rounded-lg">
                          <SelectItem value="M-Pesa">M-Pesa</SelectItem>
                          <SelectItem value="Tigo Pesa">Tigo Pesa</SelectItem>
                          <SelectItem value="Airtel Money">Airtel Money</SelectItem>
                          <SelectItem value="Bank Transfer">{t("Hamisho la benki", "Bank Transfer")}</SelectItem>
                          <SelectItem value="Cash">{t("Amana ya taslimu", "Cash Deposit")}</SelectItem>
                        </SelectContent>
                      </Select>
                    </div>
                    <div className="space-y-1.5">
                      <Label className="text-xs font-medium text-foreground">{t("Kumbukumbu ya mtoa huduma (hiari)", "Provider reference (optional)")}</Label>
                      <Input name="controlNumber" placeholder={t("Risiti au kumbukumbu ya benki", "Receipt or bank reference")} className="min-h-11 rounded-lg font-mono" />
                    </div>
                  </div>

                  <div className="space-y-1.5">
                    <Label className="text-xs font-medium text-foreground">{t("Maelezo ya ukaguzi", "Audit Notes")}</Label>
                    <Input name="notes" placeholder={t("Maelezo ya muamala (hiari)...", "Optional transaction details...")} className="min-h-11 rounded-lg" />
                  </div>
                </div>

                <Button type="submit" disabled={isProcessing} className="min-h-11 w-full rounded-lg bg-primary text-sm font-medium text-primary-foreground hover:bg-primary/90">
                  {isProcessing ? <Loader2 className="mr-2 h-4 w-4 animate-spin" /> : <ShieldCheck className="mr-2 h-4 w-4" />}
                  {t("Hifadhi malipo yaliyothibitishwa", "Save confirmed payment")}
                </Button>
              </form>
            </Card>
          </div>
        </TabsContent>

        <TabsContent value="forensic-ledger" className="space-y-4">
          <Card className="overflow-hidden rounded-xl border border-border bg-card">
            <CardHeader className="border-b border-border bg-muted/20 p-4 sm:p-5">
              <div className="flex flex-col justify-between gap-3 lg:flex-row lg:items-center">
                <div>
                  <CardTitle className="text-base font-semibold text-foreground">{t("Daftari la Taasisi", "Institutional Ledger")}</CardTitle>
                  <CardDescription className="text-xs text-muted-foreground">{t("Risiti za malipo zilizorekodiwa na hali za uthibitisho", "Recorded payment receipts and verification statuses")}</CardDescription>
                </div>
                <div className="relative w-full lg:w-80">
                  <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" />
                  <Input
                    placeholder={t("Tafuta kumbukumbu au mwanafunzi...", "Find reference or student...")}
                    className="min-h-11 rounded-lg bg-card pl-9 text-sm"
                    value={ledgerSearch}
                    onChange={(e) => setLedgerSearch(e.target.value)}
                  />
                </div>
              </div>
            </CardHeader>
            <CardContent className="overflow-x-auto p-0">
              <Table className="min-w-[820px]">
                <TableHeader className="bg-muted/20">
                  <TableRow className="h-11 border-b border-border">
                    <TableHead className="pl-5 text-xs font-semibold">{t("Kumbukumbu", "Reference")}</TableHead>
                    <TableHead className="text-xs font-semibold">{t("Mwanafunzi", "Student")}</TableHead>
                    <TableHead className="text-right text-xs font-semibold">{t("Kiasi", "Amount")}</TableHead>
                    <TableHead className="text-xs font-semibold">{t("Aina", "Category")}</TableHead>
                    <TableHead className="text-xs font-semibold">{t("Hali", "Status")}</TableHead>
                    <TableHead className="pr-5 text-right text-xs font-semibold">{t("Ukaguzi", "Audit")}</TableHead>
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {isLoading ? (
                    <TableRow><TableCell colSpan={6} className="h-40 text-center text-sm text-muted-foreground"><Loader2 className="mr-2 inline h-4 w-4 animate-spin" /> Loading transactions...</TableCell></TableRow>
                  ) : filteredTransactions.length === 0 ? (
                    <TableRow>
                      <TableCell colSpan={6} className="p-0">
                        <EmptyState
                          title={t("Hakuna malipo yanayolingana", "No matching transactions")}
                          description={t("Badilisha kichujio cha utafutaji au rekodi malipo yaliyothibitishwa.", "Adjust your search filter or record a confirmed payment.")}
                        />
                      </TableCell>
                    </TableRow>
                  ) : filteredTransactions.map((tx) => (
                    <TableRow key={tx.id} className="border-b border-border last:border-none hover:bg-muted/30">
                      <TableCell className="py-3.5 pl-5">
                        <div className="flex flex-col items-start gap-0.5">
                          <button
                            type="button"
                            onClick={() => copyToClipboard(tx.controlNumber)}
                            className="inline-flex items-center gap-1.5 rounded text-left font-mono text-xs font-medium text-primary hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
                            aria-label={`Copy reference ${tx.controlNumber}`}
                          >
                            <code>{tx.controlNumber}</code>
                            <Copy className="h-3 w-3" aria-hidden="true" />
                          </button>
                          <span className="text-[11px] text-muted-foreground">
                            {tx.referenceType === 'internal' ? 'Internal record reference' : tx.referenceType === 'provider' ? 'Provided reference' : 'Existing reference'}
                          </span>
                        </div>
                      </TableCell>
                      <TableCell>
                        <div className="flex flex-col">
                          <span className="truncate text-sm font-medium text-foreground" title={tx.studentName}>{tx.studentName}</span>
                          <span className="text-xs text-muted-foreground">{tx.class} · {tx.paymentMethod}</span>
                        </div>
                      </TableCell>
                      <TableCell className="text-right text-sm font-semibold tabular-nums text-foreground">{formatTZS(tx.amount)}</TableCell>
                      <TableCell>
                        <span className="rounded-md border border-border bg-muted/40 px-2 py-0.5 text-xs font-medium text-foreground">{tx.feeType}</span>
                      </TableCell>
                      <TableCell>
                        <StatusBadge
                          status={tx.status === 'Verified' && tx.referenceType ? 'Recorded manually' : tx.status}
                          tone={tx.status === 'Verified' ? 'success' : tx.status === 'Pending' ? 'warning' : tx.status === 'Disputed' ? 'danger' : 'neutral'}
                        />
                      </TableCell>
                      <TableCell className="pr-5 text-right">
                        <div className="flex items-center justify-end gap-2">
                          <div className="hidden text-right sm:block">
                            <p className="text-xs font-medium text-foreground">{tx.recordedBy?.split('@')[0]}</p>
                            <p className="text-[11px] tabular-nums text-muted-foreground">
                              {tx.createdAt instanceof Timestamp ? tx.createdAt.toDate().toLocaleDateString('en-TZ') : 'No date'}
                            </p>
                          </div>
                          <Dialog>
                            <DialogTrigger asChild>
                              <Button variant="ghost" size="icon" aria-label={t("Angalia risiti ya malipo", "View payment receipt")} className="h-10 w-10 rounded-lg text-foreground hover:bg-muted">
                                <Receipt className="h-4 w-4" />
                              </Button>
                            </DialogTrigger>
                            <DialogContent className="max-w-md rounded-xl border border-border p-6 shadow-lg">
                              <div className="space-y-5">
                                <div className="flex items-center gap-3">
                                  <span className="grid h-10 w-10 shrink-0 place-items-center rounded-lg bg-primary/10 text-primary">
                                    <ShieldCheck className="h-5 w-5" />
                                  </span>
                                  <div>
                                    <DialogTitle className="text-base font-semibold">{t("Risiti ya Malipo", "Payment Receipt")}</DialogTitle>
                                    <DialogDescription className="text-xs text-muted-foreground">{t("Nakala ya daftari la taasisi", "Institutional ledger copy")}</DialogDescription>
                                  </div>
                                </div>
                                <div className="divide-y divide-border rounded-lg border border-border bg-muted/20 px-4">
                                  <div className="flex items-center justify-between py-2.5 text-xs">
                                    <span className="text-muted-foreground">{t("Kumbukumbu", "Reference")}</span>
                                    <code className="font-mono font-medium text-foreground">{tx.controlNumber}</code>
                                  </div>
                                  <div className="flex items-center justify-between py-2.5 text-xs">
                                    <span className="text-muted-foreground">{t("Mlipaji", "Payer")}</span>
                                    <span className="font-medium text-foreground">{tx.studentName}</span>
                                  </div>
                                  <div className="flex items-center justify-between py-2.5 text-xs">
                                    <span className="text-muted-foreground">{t("Aina", "Category")}</span>
                                    <span className="font-medium text-foreground">{tx.feeType}</span>
                                  </div>
                                  <div className="flex items-center justify-between py-3 text-sm font-semibold">
                                    <span className="text-muted-foreground">{t("Jumla", "Total")}</span>
                                    <span className="tabular-nums text-foreground">{formatTZS(tx.amount)}</span>
                                  </div>
                                </div>
                                <Button className="min-h-11 w-full rounded-lg bg-primary text-sm font-medium text-primary-foreground hover:bg-primary/90">
                                  {t("Chapisha Nakala Rasmi", "Print Official Copy")}
                                </Button>
                              </div>
                            </DialogContent>
                          </Dialog>
                        </div>
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </CardContent>
          </Card>
        </TabsContent>
      </Tabs>
    </div>
  )
}

/** Per-class annual fees for the active school level — the multi-tier fee structure. */
function FeeStructurePanel({ students }: { students: Student[] }) {
  const t = useT()
  const level = useSchoolLevel()
  const rows = level.tiers.map((cls) => {
    const inClass = students.filter((s) => s.class === cls)
    return {
      cls,
      learners: inClass.length,
      fee: classFee(level.id, cls),
      outstanding: inClass.reduce((sum, s) => sum + (Number(s.balance) || 0), 0),
    }
  })
  return (
    <Card className="overflow-hidden rounded-xl border border-border bg-card">
      <CardHeader className="border-b border-border bg-muted/20 p-4 sm:p-5">
        <CardTitle className="text-base font-semibold text-foreground">{t("Mwundo wa ada kwa darasa", "Fee structure by class")}</CardTitle>
        <CardDescription className="text-xs text-muted-foreground">
          {`${level.label} · ${level.sublabel}`} — {t("ada ya kila darasa kwa mwaka", "annual fee per class")}
        </CardDescription>
      </CardHeader>
      <Table>
        <TableHeader>
          <TableRow>
            <TableHead className="pl-5 text-xs font-semibold">{t("Darasa", "Class")}</TableHead>
            <TableHead className="text-xs font-semibold">{t("Wanafunzi", "Learners")}</TableHead>
            <TableHead className="text-right text-xs font-semibold">{t("Ada kwa mwaka", "Annual fee")}</TableHead>
            <TableHead className="pr-5 text-right text-xs font-semibold">{t("Inayodaiwa", "Outstanding")}</TableHead>
          </TableRow>
        </TableHeader>
        <TableBody>
          {rows.map((row) => (
            <TableRow key={row.cls}>
              <TableCell className="pl-5 text-sm font-medium">{row.cls}</TableCell>
              <TableCell className="text-sm tabular-nums">{row.learners}</TableCell>
              <TableCell className="text-right text-sm tabular-nums">{formatTZS(row.fee)}</TableCell>
              <TableCell className="pr-5 text-right text-sm tabular-nums">{formatTZS(row.outstanding)}</TableCell>
            </TableRow>
          ))}
        </TableBody>
      </Table>
    </Card>
  )
}
