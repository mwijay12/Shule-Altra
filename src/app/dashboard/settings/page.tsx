"use client"

import * as React from "react"
import { useState, useEffect, useMemo } from "react"
import {
  Building2,
  Save,
  Upload,
  ShieldCheck,
  Loader2,
  Zap,
  Network,
  Database,
  Trash2,
  RefreshCw,
  AlertTriangle,
  FlaskConical
} from "lucide-react"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { Badge } from "@/components/ui/badge"
import { Checkbox } from "@/components/ui/checkbox"
import { Switch } from "@/components/ui/switch"
import { useToast } from "@/hooks/use-toast"
import { useFirestore, useDoc, useMemoFirebase } from "@/firebase"
import { doc, setDoc } from "firebase/firestore"
import { setDocumentNonBlocking } from "@/firebase/non-blocking-updates"
import { PaymentChannelsEditor } from "@/components/settings/payment-channels"
import { normalisePaymentChannels, type PaymentChannel } from "@/lib/payments/channels"
import { useIntegrations } from "@/hooks/use-integrations"
import { useAuth } from "@/hooks/use-auth"
import { cn } from "@/lib/utils"
import { seedDemoData } from "@/lib/seed/write-demo-data"
import { clearDemoData } from "@/lib/seed/clear-demo-data"
import { Progress } from "@/components/ui/progress"
import { AnimatedNumber } from "@/components/ui/animated-number"
import { LEVELS, LEVEL_OPTIONS, academicLevelLabel, classOptions, resolveLevel, type SchoolLevel } from "@/lib/academics/config"
import { gradingLabelFor } from "@/lib/academics/level"
import { LEVEL_DEMO, buildDemoDataset } from "@/lib/demo/seed-data"
import { DEMO_MODE } from "@/lib/demo/config"
import { setDemoSchoolLevel } from "@/lib/demo/store"
import { SidebarPreferencesEditor } from "@/components/admin/sidebar-preferences"
import { LandingEditor } from "@/components/admin/landing-editor"
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
  AlertDialogTrigger,
} from "@/components/ui/alert-dialog"
import { useT } from "@/lib/i18n/locale-context"

export default function SettingsPage() {
  const { toast } = useToast()
  const t = useT()
  const db = useFirestore()
  const { schoolId } = useAuth()
  const { config, updateConfig, loading: integrationsLoading } = useIntegrations()

  const identityRef = useMemoFirebase(() => doc(db, "schools", schoolId || "school-001", "config", "identity"), [db, schoolId])
  const { data: identity, isLoading } = useDoc(identityRef)
  // The school's own level drives the labels; an unread identity falls back
  // to the demo's O-Level default, so first paint matches the seeded school.
  const schoolLevel = resolveLevel(identity)
  const levelLabel = academicLevelLabel(schoolLevel.id)
  // Level-aware demo-seed copy: O-Level keeps the original wording byte for
  // byte ("O-level (Kidato 1–4)", NECTA grades, 2,932 assessments); other
  // levels name their own tiers, sublabels and grade policies.
  const seedStudents = LEVEL_DEMO[schoolLevel.id].counts.reduce((sum, n) => sum + n, 0)
  const seedLabel = schoolLevel.id === "o_level" ? "O-level" : schoolLevel.label
  const seedSublabelSw = schoolLevel.id === "o_level" ? "Kidato 1–4" : schoolLevel.sublabel
  const seedSublabelEn = schoolLevel.id === "o_level" ? "Form 1–4" : schoolLevel.sublabel
  const seedGradesSw = schoolLevel.id === "pre_primary" ? "alama za shuleni" : "alama zinazolingana na NECTA"
  const seedGradesEn = schoolLevel.id === "pre_primary" ? "school-based grades" : "NECTA-aligned grades"
  const seedExamSw = schoolLevel.id === "pre_primary" ? "za shuleni" : "za NECTA"
  const seedExamEn = schoolLevel.id === "pre_primary" ? "school-based" : "NECTA"
  const seedAssessments = useMemo(
    () => Object.keys(buildDemoDataset(schoolLevel.id)).filter((key) => key.includes("/grades/")).length,
    [schoolLevel.id],
  )
  // Tier choices always come from the active level — a Primary school never
  // offers Form 1–4, an A-Level school never offers Standard 1–7.
  const availableTiers: readonly string[] = schoolLevel.tiers
  const handleLevelSwitch = async (next: SchoolLevel) => {
    if (next === schoolLevel.id) return
    if (DEMO_MODE) {
      setDemoSchoolLevel(next)
      toast({
        title: t("Kiwango kimebadilishwa", "School level switched"),
        description: t(`Demo imepangiwa upya kwa ${LEVELS[next].label} — madarasa, masomo, alama na ripoti vyote vinafuatilia.`, `The demo reseeded for ${LEVELS[next].label} — classes, subjects, marks and reports all follow.`),
      })
      return
    }
    try {
      const profile = LEVELS[next]
      await setDoc(identityRef, { level: profile.id, academicLevel: profile.label, type: profile.type, tiers: [...profile.tiers] }, { merge: true })
      await setDoc(doc(db, "schools", schoolId || "school-001"), { level: profile.id, academicLevel: profile.label, type: profile.type }, { merge: true })
      toast({
        title: t("Kiwango kimebadilishwa", "School level switched"),
        description: t(`${profile.label} sasa inatumika — madarasa, usajili na ripoti vinafuatilia.`, `${profile.label} now applies — classes, enrollment and reports follow.`),
      })
    } catch {
      toast({ variant: "destructive", title: t("Imeshindwa kubadilisha kiwango", "Could not switch level"), description: t("Angalia muunganisho na ruhusa zako.", "Check your connection and permissions.") })
    }
  }
  const [booted, setBooted] = useState(false)
  const [savingIdentity, setSavingIdentity] = useState(false)
  useEffect(() => setBooted(true), [])

  const [isSeeding, setIsSeeding] = useState(false)
  const [seedProgress, setSeedProgress] = useState(0)
  const [seedStep, setSeedStep] = useState("")

  const [formState, setFormState] = useState({
    name: "",
    systemName: "Shule Altra",
    centerId: "",
    region: "Dar es Salaam",
    district: "Kinondoni",
    address: "",
    contactPhone: "",
    contactEmail: "",
    tiers: [...resolveLevel(undefined).tiers] as string[],
    logo: "",
    demoMode: false,
    // Collection accounts, printed on the fee statement for both surfaces.
    paymentChannels: [] as PaymentChannel[],
  })

  const [n8nUrl, setN8nUrl] = useState("")
  const [n8nEnabled, setN8nEnabled] = useState(false)

  useEffect(() => {
    if (identity) {
      setFormState({
        name: identity.name || "",
        systemName: identity.systemName || "Shule Altra",
        centerId: identity.centerId || "",
        region: identity.region || "Dar es Salaam",
        district: identity.district || "Kinondoni",
        address: identity.address || "",
        contactPhone: identity.contactPhone || "",
        contactEmail: identity.contactEmail || "",
        tiers: [...classOptions(identity.tiers)],
        logo: identity.logo || "",
        demoMode: identity.demoMode || false,
        // Rows without a holder are dropped by the normaliser, so the editor
        // opens with only what a fee statement would actually print.
        paymentChannels: normalisePaymentChannels(identity.paymentChannels),
      })
    }
  }, [identity])

  useEffect(() => {
    if (config) {
      setN8nUrl(config.n8nWebhookUrl)
      setN8nEnabled(config.n8nEnabled)
    }
  }, [config])

  const handleSaveIdentity = async () => {
    // useDoc starts with isLoading=false before its effect runs, so the form can
    // render once with empty state. Refuse to write until the snapshot has had a
    // chance to arrive, or we would merge blanks over the school's real details.
    if (!booted || isLoading) {
      toast({ title: t("Bado inapakia", "Still loading"), description: t("Toa maelezo ya sasa muda kidogo kupakia, kisha hifadhi.", "Give the current details a moment to load, then save.") })
      return
    }
    setSavingIdentity(true)
    try {
      // Awaited: the previous fire-and-forget call reported success even when
      // the write was rejected by the security rules.
      await setDoc(identityRef, formState, { merge: true })
      toast({ title: t("Utambulisho wa shule umehifadhiwa", "School identity saved"), description: t("Maelezo haya yanaonekana kwenye ripoti na karatasi za barua.", "These details appear on reports and letterheads.") })
    } catch (e) {
      toast({
        variant: "destructive",
        title: t("Imeshindwa kuhifadhi utambulisho", "Could not save identity"),
        description: e instanceof Error ? e.message : t("Angalia ruhusa zako na ujaribu tena.", "Check your permissions and try again."),
      })
    } finally {
      setSavingIdentity(false)
    }
  }

  const handleSaveIntegrations = async () => {
    try {
      await updateConfig({ n8nWebhookUrl: n8nUrl, n8nEnabled: n8nEnabled });
      toast({ title: t("Otomatiki imehifadhiwa", "Automation saved"), description: t("Mipangilio ya webhook imesasishwa.", "Webhook settings updated.") })
    } catch (e: any) {
      toast({ variant: "destructive", title: t("Hitilafu ya Hazina", "Vault Error"), description: e.message })
    }
  }

  const handleRunSeed = async () => {
    setIsSeeding(true)
    try {
      const result = await seedDemoData((step, percent) => {
        setSeedStep(step)
        setSeedProgress(percent)
      })
      toast({ title: t("Kupanda kwa data ya majaribio kumefanikiwa", "Demo Seed Success"), description: result.summary })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Kupanda kumekatishwa", "Seed Aborted"), description: err.message })
    } finally {
      setIsSeeding(false)
      setSeedProgress(0)
      setSeedStep("")
    }
  }

  const handleClearSeed = async () => {
    try {
      await clearDemoData()
      toast({ title: t("Data ya majaribio imeondolewa", "Demo Data Purged"), description: t("Rekodi za uendeshaji chini ya school-001 zimefutwa.", "Operational records under school-001 have been cleared.") })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Usafishaji umeshindikana", "Purge Failed"), description: err.message })
    }
  }

  if (!booted || isLoading || integrationsLoading) {
    return (
      <div className="p-20 text-center flex flex-col items-center gap-4">
        <Loader2 className="animate-spin h-10 w-10 text-primary" />
        <p className="text-[13px] font-semibold">{t("Inapakia mipangilio…", "Loading settings…")}</p>
      </div>
    )
  }

  return (
    <div className="space-y-6 max-w-6xl mx-auto pb-24 px-1 font-body">
      <div className="flex flex-col sm:flex-row justify-between items-start sm:items-center gap-4">
        <div className="space-y-1">
          <Badge variant="outline" className="border-primary/20 bg-primary/5 text-primary px-3 py-0.5 text-[11px] font-semibold rounded-full">
            <Zap className="h-2.5 w-2.5 mr-1.5" /> {t("Mipangilio ya shule · 2026", "School settings · 2026")}
          </Badge>
          <h1 className="text-xl sm:text-2xl font-semibold text-primary tracking-tight">{t("Mipangilio", "Settings")}</h1>
          <p className="text-muted-foreground font-semibold text-[12px]">{t("Utambulisho wa shule, viwango vya taaluma, otomatiki na ukurasa wa umma.", "School identity, academic tiers, automation and the public landing page.")}</p>
          <Badge variant="secondary" className="rounded-full px-3 py-1 text-[12px] font-semibold">{DEMO_MODE ? t(`${levelLabel} shule ya sekondari`, `${levelLabel} secondary school`) : t("Viwango vya taaluma vilivyopangwa", "Configured academic tiers")}</Badge>
        </div>
      </div>

      <Tabs defaultValue="identity" className="space-y-6" data-reveal>
        <TabsList className="bg-muted/40 p-1 rounded-2xl w-full flex h-auto gap-1 border border-muted/50 px-1 overflow-x-auto shadow-inner">
          <TabsTrigger value="identity" className="rounded-xl font-semibold text-[12px] flex-1 py-3">{t("Utambulisho wa shule", "School identity")}</TabsTrigger>
          <TabsTrigger value="academic" className="rounded-xl font-semibold text-[12px] flex-1 py-3">{t("Usanidi wa Viwango", "Tier Config")}</TabsTrigger>
          <TabsTrigger value="automation" className="rounded-xl font-semibold text-[12px] flex-1 py-3">{t("Otomatiki", "Automation")}</TabsTrigger>
          <TabsTrigger value="landing" className="rounded-xl font-semibold text-[12px] flex-1 py-3">{t("Ukurasa wa Mwanzo", "Landing Page")}</TabsTrigger>
          <TabsTrigger value="sidebar" className="rounded-xl font-semibold text-[12px] flex-1 py-3">{t("Upau wa Pembeni", "Sidebar")}</TabsTrigger>
          <TabsTrigger value="dev" className="rounded-xl font-semibold text-[12px] flex-1 py-3 border border-orange-200/50 text-orange-600 bg-orange-50/50">{t("Msanidi", "Developer")}</TabsTrigger>
        </TabsList>

        <TabsContent value="sidebar"><SidebarPreferencesEditor /></TabsContent>
        <TabsContent value="identity" className="space-y-6 animate-in fade-in slide-in-from-bottom-2">
          <Card className="border-none shadow-2xl rounded-[2.5rem] bg-card">
            <CardHeader className="bg-primary/5 border-b p-8">
              <div className="flex justify-between items-center">
                <div>
                  <CardTitle className="text-base font-semibold">{t("Wasifu wa Kisheria", "Legal Profile")}</CardTitle>
                  <CardDescription className="text-[13px] font-bold">{t("Data za taasisi za tathmini za kitaifa", "Institutional metadata for national assessments")}</CardDescription>
                </div>
                <Button onClick={handleSaveIdentity} disabled={savingIdentity} className="rounded-full colorful-gradient h-10 px-6 text-[12px] font-semibold shadow-lg">{savingIdentity ? t("Inahifadhi…", "Saving…") : t("Hifadhi utambulisho", "Save identity")}</Button>
              </div>
            </CardHeader>
            <CardContent className="p-8 space-y-8">
              <div className="grid gap-6 md:grid-cols-2">
                <div className="space-y-2">
                  <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Jina Rasmi la Taasisi", "Official Institution Name")}</Label>
                  <Input value={formState.name} onChange={(e) => setFormState({...formState, name: e.target.value.toUpperCase()})} className="rounded-xl h-12 bg-muted/20 border-none font-semibold shadow-inner px-5" />
                </div>
                <div className="space-y-2">
                  <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Namba ya Kituo cha NECTA", "NECTA Center Number")}</Label>
                  <Input value={formState.centerId} onChange={(e) => setFormState({...formState, centerId: e.target.value.toUpperCase()})} className="rounded-xl h-12 bg-muted/20 border-none font-mono font-semibold text-primary shadow-inner px-5" />
                </div>
              </div>

              <div className="space-y-3 border-t pt-8">
                <div>
                  <h3 className="text-sm font-semibold">{t("Akaunti za kukusanya", "Collection accounts")}</h3>
                  <p className="text-[13px] font-bold text-muted-foreground">
                    {t("Ambapo wazazi halisi hutuma pesa. Huchapishwa kwenye taarifa ya ada mtandaoni na kusomwa na programu ya simu kutoka hati hiyo hiyo.", "Where parents actually send money. Printed on the fee statement on web and read by the mobile app from the same document.")}
                  </p>
                </div>
                <PaymentChannelsEditor
                  value={formState.paymentChannels}
                  onChange={(paymentChannels) => setFormState((current) => ({ ...current, paymentChannels }))}
                />
              </div>
            </CardContent>
          </Card>

          <Card className="border-none shadow-xl rounded-[2.5rem] bg-card/60">
            <CardHeader className="bg-primary/5 border-b p-8">
              <CardTitle className="text-base font-semibold">{t("Kiwango cha Shule", "School level")}</CardTitle>
              <CardDescription className="text-[13px] font-bold">
                {t("Chekechea, Msingi, O-Level au Advance. Kubadilisha kunapanga upya madarasa, masomo, vipimo na ripoti.", "Pre-Primary, Primary, O-Level or Advance. Switching re-derives classes, subjects, grading and reports.")}
              </CardDescription>
            </CardHeader>
            <CardContent className="p-8">
              <div className="grid grid-cols-2 gap-4">
                {LEVEL_OPTIONS.map((option) => {
                  const active = schoolLevel.id === option.value
                  const profile = LEVELS[option.value]
                  return (
                    <button
                      key={option.value}
                      type="button"
                      aria-pressed={active}
                      onClick={() => void handleLevelSwitch(option.value)}
                      className={`rounded-2xl border p-4 text-left transition ${active ? "border-primary bg-primary/5 shadow-sm" : "border-border/60 bg-muted/20 hover:border-primary/40"}`}
                    >
                      <span className="block text-sm font-semibold">{profile.label}</span>
                      <span className="mt-1 block text-[11px] font-semibold text-muted-foreground">{gradingLabelFor(option.value)} · {profile.tiers.length} {t("madarasa", "classes")}</span>
                    </button>
                  )
                })}
              </div>
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="academic" className="space-y-6 animate-in fade-in slide-in-from-bottom-2">
          <Card className="border-none shadow-xl rounded-[2.5rem] bg-card/60">
            <CardHeader className="bg-primary/5 border-b p-8">
              <CardTitle className="text-base font-semibold">{DEMO_MODE ? t(`Viwango vya taaluma vya ${schoolLevel.label}`, `${schoolLevel.label} academic tiers`) : t("Viwango vya taaluma", "Academic tiers")}</CardTitle>
              <CardDescription className="text-[13px] font-bold leading-relaxed">
                {DEMO_MODE ? t(`Shule hii ya majaribio inatumia ${schoolLevel.sublabel} pekee. Usajili, wasifu wa wanafunzi, tathmini na ratiba vinatumia madarasa haya ya ${schoolLevel.label}.`, `This demo school uses ${schoolLevel.sublabel} only. Enrollment, student profiles, assessments and the timetable share these ${schoolLevel.label} classes.`) : t("Chagua viwango vinavyotolewa na shule hii. Weka angalau kimoja kimewashwa.", "Choose the tiers offered by this school. Keep at least one enabled.")}
              </CardDescription>
            </CardHeader>
            <CardContent className="p-8 space-y-6">
              <div className="grid grid-cols-2 gap-4 sm:grid-cols-4">
                {availableTiers.map((tier) => (
                  <label key={tier} className="flex items-center gap-3 rounded-2xl border border-border/60 bg-muted/20 p-4">
                    <Checkbox
                      checked={formState.tiers.includes(tier)}
                      onCheckedChange={(checked) => setFormState((current) => ({
                        ...current,
                        tiers: checked === true
                          ? availableTiers.filter((value) => value === tier || current.tiers.includes(value))
                          : current.tiers.filter((value) => value !== tier),
                      }))}
                    />
                    <span className="text-xs font-semibold">{tier}</span>
                  </label>
                ))}
              </div>
              <div className="flex flex-wrap items-center justify-between gap-4">
                <p className="text-[13px] text-muted-foreground">{DEMO_MODE ? t(`Weka angalau kimoja kimewashwa. Pekee madarasa ya ${schoolLevel.label} yanatolewa na shule hii ya majaribio.`, `Keep at least one tier enabled. Only ${schoolLevel.label} classes are offered by this demo school.`) : t("Weka angalau kimoja kimewashwa.", "Keep at least one tier enabled.")}</p>
                <Button
                  onClick={() => {
                    if (formState.tiers.length === 0) {
                      toast({ variant: "destructive", title: t("Weka kimoja cha taaluma", "Keep one academic tier"), description: DEMO_MODE ? t("Chagua angalau Kidato kimoja kabla ya kuhifadhi.", "Select at least one Form before saving.") : t("Chagua angalau kimoja kabla ya kuhifadhi.", "Select at least one tier before saving.") })
                      return
                    }
                    handleSaveIdentity()
                  }}
                  className="rounded-full colorful-gradient h-10 px-6 text-[12px] font-semibold text-white"
                >
                  <Save className="mr-2 h-3.5 w-3.5" /> {t("Hifadhi viwango vya taaluma", "Save academic tiers")}
                </Button>
              </div>
            </CardContent>
          </Card>
        </TabsContent>

        <TabsContent value="landing">
          <LandingEditor />
        </TabsContent>

        <TabsContent value="dev" className="space-y-6 animate-in fade-in slide-in-from-bottom-2">
           <Card className="border-none shadow-2xl rounded-[2.5rem] bg-card border border-orange-100">
             <CardHeader className="bg-orange-50/50 border-b p-8">
                <div className="flex items-center gap-4">
                  <div className="h-12 w-12 rounded-2xl bg-white shadow-xl flex items-center justify-center text-orange-600">
                    <FlaskConical className="h-6 w-6" />
                  </div>
                  <div>
                    <CardTitle className="text-base font-semibold">{t("Usimamizi wa Data ya Majaribio", "Demo Data Management")}</CardTitle>
                    <CardDescription className="text-[13px] font-bold text-orange-600/60">{t("Zana za Msanidi • Kupanda kwa Data ya Taasisi", "Developer Tools • Institutional Data Seeding")}</CardDescription>
                  </div>
                </div>
             </CardHeader>
             <CardContent className="p-8 space-y-8">
               <div className="p-6 rounded-[2rem] bg-orange-100/30 border border-orange-200/50 space-y-4">
                 <div className="flex items-center gap-3">
                   <AlertTriangle className="h-5 w-5 text-orange-600" />
                   <p className="text-xs font-bold text-orange-800 tracking-tight">{t("Taarifa ya Mazingira ya Sandbox", "Sandbox Environment Notice")}</p>
                 </div>
                 <p className="text-[13px] leading-relaxed text-orange-700 font-medium tracking-tighter">
                   {t("Zana hii kujaza ", "These tools populate ")}<b>school-001</b>{t(` wanafunzi ${seedStudents} wa ${seedLabel} (${seedSublabelSw}), ${seedGradesSw}, daftari kamili la ada, rekodi za bweni na usafiri. Tumia kwa majukwaa ya wadau au majaribio ya kiunganisho ya ndani.`, ` with ${seedStudents} ${seedLabel} learners (${seedSublabelEn}), ${seedGradesEn}, a full fee ledger, boarding and fleet records. Use for stakeholder presentations or local integration testing.`)}
                 </p>
               </div>

               {isSeeding && (
                 <div className="space-y-3 animate-in fade-in duration-500">
                    <div className="flex justify-between items-center text-[12px] font-semibold text-orange-600 px-1">
                      <span className="flex items-center gap-2"><RefreshCw className="h-3 w-3 animate-spin" /> {seedStep}</span>
                      <span><AnimatedNumber value={seedProgress} suffix="%" duration={0.35} /></span>
                    </div>
                    <Progress value={seedProgress} className="h-2 bg-orange-100 rounded-full" />
                 </div>
               )}

               <div className="flex flex-col sm:flex-row gap-4">
                 <AlertDialog>
                   <AlertDialogTrigger asChild>
                     <Button disabled={isSeeding} className="flex-1 rounded-2xl h-14 bg-orange-600 hover:bg-orange-700 text-white font-semibold text-xs shadow-xl">
                       {isSeeding ? <Loader2 className="animate-spin mr-2 h-4 w-4" /> : <Database className="mr-2 h-4 w-4" />}
                       {t("Kupanda kwa Sajili ya Majaribio", "Seed Demo Registry")}
                     </Button>
                   </AlertDialogTrigger>
                   <AlertDialogContent className="rounded-[2.5rem] border-none shadow-2xl p-8">
                     <AlertDialogHeader>
                       <AlertDialogTitle className="text-xl font-semibold tracking-tight">{t("Kupanda kwa data ya majaribio?", "Seed demo data?")}</AlertDialogTitle>
                       <AlertDialogDescription className="text-xs font-medium tracking-tighter leading-relaxed">
                         {t(`Hii itaingiza wanafunzi ${seedStudents} wa ${seedLabel} (${seedSublabelSw}), walimu 16, rekodi ${seedAssessments.toLocaleString("en-GB")} za tathmini ${seedExamSw} na daftari kamili la fedha ndani ya `, `This will inject ${seedStudents} ${seedLabel} learners (${seedSublabelEn}), 16 faculty members, ${seedAssessments.toLocaleString("en-GB")} ${seedExamEn} assessment records and the full financial ledger into `)}<b>school-001</b>.
                       </AlertDialogDescription>
                     </AlertDialogHeader>
                     <AlertDialogFooter className="gap-2 mt-4">
                       <AlertDialogCancel className="rounded-full h-11 font-semibold text-[13px]">{t("Ghairi", "Cancel")}</AlertDialogCancel>
                       <AlertDialogAction onClick={handleRunSeed} className="rounded-full h-11 colorful-gradient border-none font-semibold text-[13px] px-8 shadow-xl">{t("Thibitisha Kuingiza", "Confirm Injection")}</AlertDialogAction>
                     </AlertDialogFooter>
                   </AlertDialogContent>
                 </AlertDialog>

                 <AlertDialog>
                   <AlertDialogTrigger asChild>
                     <Button disabled={isSeeding} variant="outline" className="flex-1 rounded-2xl h-14 border-orange-200 text-orange-600 hover:bg-orange-50 font-semibold text-xs">
                       <Trash2 className="mr-2 h-4 w-4" /> {t("Safisha Data ya Majaribio", "Purge Demo Data")}
                     </Button>
                   </AlertDialogTrigger>
                   <AlertDialogContent className="rounded-[2.5rem] border-none shadow-2xl p-8">
                     <AlertDialogHeader>
                       <AlertDialogTitle className="text-xl font-semibold tracking-tight text-destructive">{t("Futa Data ya Sandbox?", "Wipe Sandbox Data?")}</AlertDialogTitle>
                       <AlertDialogDescription className="text-xs font-medium tracking-tighter leading-relaxed">
                         {t("Kufuta milele kwa rekodi zote za uendeshaji wa shule ya majaribio, ikiwemo picha za wanafunzi zilizopakiwa na rekodi zao za idhini. Mipangilio ya utambulisho na kiunganisho huhifadhiwa. Hatua hii haiwezi kurudishwa.", "Permanent deletion of all operational records for the demo school, including uploaded learner photographs and their consent records. Identity and integration settings are kept. This action cannot be reversed.")}
                       </AlertDialogDescription>
                     </AlertDialogHeader>
                     <AlertDialogFooter className="gap-2 mt-4">
                       <AlertDialogCancel className="rounded-full h-11 font-semibold text-[13px]">{t("Simamisha", "Abort")}</AlertDialogCancel>
                       <AlertDialogAction onClick={handleClearSeed} className="rounded-full h-11 bg-destructive hover:bg-destructive/90 text-white border-none font-semibold text-[13px] px-8 shadow-xl">{t("Safisha Hifadhi ya Hati", "Purge Document Store")}</AlertDialogAction>
                     </AlertDialogFooter>
                   </AlertDialogContent>
                 </AlertDialog>
               </div>
             </CardContent>
           </Card>
        </TabsContent>
      </Tabs>
    </div>
  )
}
