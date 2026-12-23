"use client"

import * as React from "react"
import { useState, useMemo, useEffect } from "react"
import {
  BookOpen,
  BookMarked,
  FileText,
  Upload,
  Search,
  CheckCircle2,
  ExternalLink,
  Loader2,
  Sparkles,
  FileCheck2,
  FolderOpen,
  Library,
  AlertTriangle,
} from "lucide-react"
import {
  collection,
  addDoc,
  query,
  orderBy,
  serverTimestamp,
} from "firebase/firestore"
import { useFirestore, useCollection, useUser, useMemoFirebase } from "@/firebase"
import {
  bookFromDocument,
  loanFromDocument,
  buildShelf,
  filterShelf,
  filterLoans,
  libraryTotals,
  type BookLoanRow,
  type PhysicalBookRow,
} from "@/lib/library/loans"
import { useT } from "@/lib/i18n/locale-context"
import { useSchoolLevel } from "@/lib/academics/use-school-level"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from "@/components/ui/card"
import { Badge } from "@/components/ui/badge"

interface LibraryItemDoc {
  id: string
  title: string
  category: "past_paper" | "marking_scheme" | "notes" | "timetable"
  examLevel: string
  subject: string
  year: number
  fileKey: string
  fileUrl: string
  fileSizeBytes: number
  markingSchemeId: string
  summaryText: string
  uploadedBy: string
  uploadedByUid: string
}

const CATEGORIES = [
  { value: "all", label: "All resources" },
  { value: "past_paper", label: "Past Papers" },
  { value: "marking_scheme", label: "Marking Schemes" },
  { value: "notes", label: "Revision Notes" },
  { value: "timetable", label: "Exam Timetables" },
] as const

const LEVEL_LABEL_SW: Record<string, string> = {
  "Form 1": "Kidato cha 1",
  "Form 2": "Kidato cha 2",
  "Form 3": "Kidato cha 3",
  "Form 4": "Kidato cha 4",
  "Form 5": "Kidato cha 5",
  "Form 6": "Kidato cha 6",
  "Standard 1": "Darasa la 1",
  "Standard 2": "Darasa la 2",
  "Standard 3": "Darasa la 3",
  "Standard 4": "Darasa la 4",
  "Standard 5": "Darasa la 5",
  "Standard 6": "Darasa la 6",
  "Standard 7": "Darasa la 7",
  "Baby Class": "Darasa la Bebi",
  "Middle Class": "Darasa la Kati",
  "Pre-Primary": "Elimu ya Awali",
  General: "Jumla",
};

const CATEGORIES_SW: Record<string, string> = {
  all: "Rasilimali zote",
  past_paper: "Makala za Miaka Ilizopita",
  marking_scheme: "Mifumo ya Kupima",
  notes: "Maelezo ya Kujisomea",
  timetable: "Ratiba za Mitihani",
};

function formatBytes(bytes: number): string {
  if (!bytes || bytes <= 0) return "PDF"
  if (bytes < 1024 * 1024) return `${Math.max(1, Math.round(bytes / 1024))} KB`
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`
}

export default function LibraryPage() {
  const db = useFirestore()
  const t = useT()
  const { user } = useUser()
  const [search, setSearch] = useState("")
  const [levelFilter, setLevelFilter] = useState<string>("All")
  const [categoryFilter, setCategoryFilter] = useState<string>("all")
  const [examLevel, setExamLevel] = useState("CSEE")

  // Shelf filters follow the school's own level: Standard tiers with PSLE for
  // a primary school, Form tiers with CSEE/FTNA for O-Level, and so on.
  const level = useSchoolLevel()
  const levelOptions = useMemo(() => {
    const exams: string[] = []
    if (level.features.ftnaCheckpoint) exams.push("FTNA")
    if (level.exam !== "NONE") exams.push(level.exam)
    if (level.exam === "CSEE") exams.push("ACSEE") // the O-Level shelf also carries A-Level past papers
    return ["All", ...level.tiers, ...exams, "General"]
  }, [level])
  useEffect(() => {
    if (!levelOptions.includes(levelFilter)) setLevelFilter("All")
    if (level.exam === "NONE") {
      if (examLevel !== "General") setExamLevel("General")
    } else if (!levelOptions.includes(examLevel)) {
      setExamLevel(level.exam)
    }
  }, [levelOptions, levelFilter, level.exam, examLevel])

  // Upload form state
  const [title, setTitle] = useState("")
  const [subject, setSubject] = useState("Physics")
  const [category, setCategory] = useState<LibraryItemDoc["category"]>("past_paper")
  const [year, setYear] = useState(String(new Date().getFullYear()))
  const [fileUrl, setFileUrl] = useState("")
  const [summaryText, setSummaryText] = useState("")
  const [file, setFile] = useState<File | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const [feedback, setFeedback] = useState<string | null>(null)

  const libraryQuery = useMemoFirebase(
    () =>
      query(
        collection(db, "schools", "school-001", "library_items"),
        orderBy("createdAt", "desc")
      ),
    [db]
  )
  const { data: items, isLoading } = useCollection<LibraryItemDoc>(libraryQuery)

  // The physical TIE shelf and the loan register are written by the mobile app.
  // They are read here exactly as mobile stores them, so the head teacher sees
  // the same numbers the library desk prints.
  const [shelfSearch, setShelfSearch] = useState("")
  const [shelfStatus, setShelfStatus] = useState("All")
  const [ledgerSearch, setLedgerSearch] = useState("")
  const [ledgerStatus, setLedgerStatus] = useState("All")

  const booksQuery = useMemoFirebase(
    () => collection(db, "schools", "school-001", "physical_books"),
    [db]
  )
  const { data: bookDocs, isLoading: booksLoading } = useCollection<Record<string, unknown>>(booksQuery)

  const loansQuery = useMemoFirebase(
    () => collection(db, "schools", "school-001", "book_loans"),
    [db]
  )
  const { data: loanDocs, isLoading: loansLoading } = useCollection<Record<string, unknown>>(loansQuery)

  const books = useMemo<PhysicalBookRow[]>(
    () => (bookDocs ?? []).map((row) => bookFromDocument(String((row as { id?: string }).id ?? ""), row)),
    [bookDocs]
  )
  const loans = useMemo<BookLoanRow[]>(
    () => (loanDocs ?? []).map((row) => loanFromDocument(String((row as { id?: string }).id ?? ""), row)),
    [loanDocs]
  )
  const shelf = useMemo(() => buildShelf(books, loans), [books, loans])
  const visibleShelf = useMemo(
    () => filterShelf(shelf, { search: shelfSearch, status: shelfStatus }),
    [shelf, shelfSearch, shelfStatus]
  )
  const visibleLoans = useMemo(
    () => filterLoans(loans, { search: ledgerSearch, status: ledgerStatus }),
    [loans, ledgerSearch, ledgerStatus]
  )
  const totals = useMemo(() => libraryTotals(shelf, loans), [shelf, loans])

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase()
    return (items ?? []).filter((item) => {
      if (levelFilter !== "All" && item.examLevel !== levelFilter) return false
      if (categoryFilter !== "all" && item.category !== categoryFilter) return false
      if (!q) return true
      return (
        item.title.toLowerCase().includes(q) ||
        item.subject.toLowerCase().includes(q) ||
        item.examLevel.toLowerCase().includes(q)
      )
    })
  }, [items, search, levelFilter, categoryFilter])

  const handleUpload = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!title.trim() || !user) return
    setSubmitting(true)
    setFeedback(null)

    try {
      let resolvedKey = ""
      let resolvedUrl = fileUrl.trim()
      let resolvedSize = 0

      if (file) {
        resolvedSize = file.size
        const signRes = await fetch("/api/library/cloudinary-sign", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            sizeBytes: file.size,
            examLevel,
            category,
          }),
        })
        const signJson = await signRes.json()
        if (!signRes.ok || !signJson.uploadUrl) {
          throw new Error(signJson.error || "Could not prepare Cloudinary upload.")
        }

        const formData = new FormData()
        formData.append("file", file)
        formData.append("folder", signJson.folder)
        if (signJson.mode === "signed") {
          formData.append("api_key", signJson.apiKey)
          formData.append("timestamp", String(signJson.timestamp))
          formData.append("signature", signJson.signature)
        } else if (signJson.uploadPreset) {
          formData.append("upload_preset", signJson.uploadPreset)
        }

        const uploadRes = await fetch(signJson.uploadUrl, {
          method: "POST",
          body: formData,
        })
        const uploadJson = await uploadRes.json().catch(() => ({}))
        if (!uploadRes.ok || !uploadJson.secure_url) {
          throw new Error(
            uploadJson?.error?.message || "Cloudinary upload failed. Check preset and API keys."
          )
        }
        resolvedKey = String(uploadJson.public_id || "")
        resolvedUrl = String(uploadJson.secure_url || "")
        if (typeof uploadJson.bytes === "number") {
          resolvedSize = uploadJson.bytes
        }
      }

      await addDoc(collection(db, "schools", "school-001", "library_items"), {
        title: title.trim(),
        category,
        examLevel,
        subject: subject.trim() || "General",
        year: Number(year) || new Date().getFullYear(),
        fileKey: resolvedKey,
        fileUrl: resolvedUrl,
        fileSizeBytes: resolvedSize,
        markingSchemeId: "",
        summaryText: summaryText.trim().slice(0, 2000),
        uploadedBy: user.displayName || user.email || "School Staff",
        uploadedByUid: user.uid,
        createdAt: serverTimestamp(),
      })

      setTitle("")
      setFileUrl("")
      setSummaryText("")
      setFile(null)
      setFeedback(t("Rasilimali imechapishwa kwenye Maktaba ya Shule Altra — inasawazishwa moja kwa moja na simu!", "Resource published to Shule Altra Maktaba — synced live to mobile!"))
    } catch (err: any) {
      setFeedback(err?.message || t("Imeshindwa kuchapisha rasilimali.", "Failed to publish resource."))
    } finally {
      setSubmitting(false)
    }
  }

  const openResource = async (item: LibraryItemDoc) => {
    if (item.fileUrl) {
      window.open(item.fileUrl, "_blank", "noopener,noreferrer")
    }
  }

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-2 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <p className="text-xs font-bold uppercase tracking-[0.16em] text-primary">
            {t("Maktaba ya Shule", "Maktaba ya Shule")} · Cloudinary CDN + Firestore
          </p>
          <h1 className="font-headline text-2xl font-bold tracking-tight sm:text-3xl">
            {t("Makala za Miaka Ilizopita, Mifumo ya Kupima & Maelezo", "Past Papers, Marking Schemes & Notes")}
          </h1>
          <p className="text-sm text-muted-foreground">
            {t("Pakia makala za shule na maelezo ya kujisomea mara moja kwenye Cloudinary bure — wafanyakazi wazisoma nje ya mtandao kwenye programu ya simu na kuuliza Shule Altra AI moja kwa moja kuhusu kila karatasi.", "Upload school past papers and revision notes once on Cloudinary free tier — staff read them offline in the mobile app and query Shule Altra AI directly about each paper.")}
          </p>
        </div>
        <Badge variant="outline" className="w-fit gap-1.5 px-3 py-1">
          <Sparkles className="h-3.5 w-3.5 text-primary" />
          {(items ?? []).length} {t("rasilimali halisi", "live resources")}
        </Badge>
      </div>

      <div className="grid gap-6 lg:grid-cols-3">
        {/* Publish New Resource Form */}
        <Card className="lg:col-span-1">
          <CardHeader>
            <CardTitle className="flex items-center gap-2 text-base">
              <Upload className="h-4 w-4 text-primary" />
              {t("Chapisha kwenye Maktaba", "Publish to Maktaba")}
            </CardTitle>
            <CardDescription>
              {t("Ambatisha PDF (hadi 10 MB kwenye Cloudinary bure milele) au bandika kiungo cha moja kwa moja cha PDF.", "Attach a PDF (up to 10 MB on Cloudinary forever-free CDN) or paste a direct PDF link.")}
            </CardDescription>
          </CardHeader>
          <CardContent>
            <form onSubmit={handleUpload} className="space-y-4">
              <div className="space-y-1.5">
                <Label htmlFor="lib-title">{t("Kichwa", "Title")}</Label>
                <Input
                  id="lib-title"
                  placeholder={t("mf. CSEE 2025: Karatasi ya Fizikia 1", "e.g. CSEE 2025: Physics Paper 1")}
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  required
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1.5">
                  <Label htmlFor="lib-level">{t("Kiwango", "Level")}</Label>
                  <select
                    id="lib-level"
                    value={examLevel}
                    onChange={(e) => setExamLevel(e.target.value)}
                    className="h-10 w-full rounded-md border border-input bg-background px-3 text-sm"
                  >
                    {levelOptions.filter((l) => l !== "All").map((l) => (
                      <option key={l} value={l}>
                        {l}
                      </option>
                    ))}
                  </select>
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="lib-cat">{t("Aina", "Category")}</Label>
                  <select
                    id="lib-cat"
                    value={category}
                    onChange={(e) => setCategory(e.target.value as LibraryItemDoc["category"])}
                    className="h-10 w-full rounded-md border border-input bg-background px-3 text-sm"
                  >
                    <option value="past_paper">{t("Karatasi ya Miaka Ilizopita", "Past Paper")}</option>
                    <option value="marking_scheme">{t("Mfumo wa Kupima", "Marking Scheme")}</option>
                    <option value="notes">{t("Maelezo ya Kujisomea", "Revision Notes")}</option>
                    <option value="timetable">{t("Ratiba ya Mitihani", "Exam Timetable")}</option>
                  </select>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1.5">
                  <Label htmlFor="lib-subject">{t("Somo", "Subject")}</Label>
                  <Input
                    id="lib-subject"
                    value={subject}
                    onChange={(e) => setSubject(e.target.value)}
                    required
                  />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="lib-year">{t("Mwaka", "Year")}</Label>
                  <Input
                    id="lib-year"
                    type="number"
                    min={2000}
                    max={2100}
                    value={year}
                    onChange={(e) => setYear(e.target.value)}
                    required
                  />
                </div>
              </div>

              <div className="space-y-1.5">
                <Label htmlFor="lib-file">{t("Faili la PDF (AWS S3, kiwango cha juu 25 MB)", "PDF File (AWS S3, max 25 MB)")}</Label>
                <Input
                  id="lib-file"
                  type="file"
                  accept="application/pdf"
                  onChange={(e) => setFile(e.target.files?.[0] ?? null)}
                />
              </div>

              <div className="space-y-1.5">
                <Label htmlFor="lib-url">{t("Au Kiungo cha Moja kwa Moja cha PDF (hiari)", "Or Direct PDF URL (optional)")}</Label>
                <Input
                  id="lib-url"
                  type="url"
                  placeholder="https://..."
                  value={fileUrl}
                  onChange={(e) => setFileUrl(e.target.value)}
                />
              </div>

              <div className="space-y-1.5">
                <Label htmlFor="lib-summary">{t("Muktadha wa Karatasi AI / Vihusu (hiari)", "AI Paper Context / Topics (optional)")}</Label>
                <textarea
                  id="lib-summary"
                  rows={3}
                  placeholder={t("Vihusu vikuu vilivyofunikwa ili Shule Altra AI iweze kujibu kwa usahihi kuhusu karatasi hii...", "Key topics covered so Shule Altra AI answers accurately about this paper...")}
                  value={summaryText}
                  onChange={(e) => setSummaryText(e.target.value)}
                  className="w-full rounded-md border border-input bg-background px-3 py-2 text-sm"
                />
              </div>

              {feedback && (
                <p className="rounded-lg bg-primary/10 px-3 py-2 text-xs font-medium text-primary">
                  {feedback}
                </p>
              )}

              <Button type="submit" disabled={submitting} className="w-full">
                {submitting ? (
                  <Loader2 className="mr-2 h-4 w-4 animate-spin" />
                ) : (
                  <CheckCircle2 className="mr-2 h-4 w-4" />
                )}
                {t("Chapisha Rasilimali", "Publish Resource")}
              </Button>
            </form>
          </CardContent>
        </Card>

        {/* Catalog List */}
        <Card className="lg:col-span-2">
          <CardHeader className="space-y-3">
            <div className="relative">
              <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" />
              <Input
                placeholder={t("Tafuta makala, masomo, au viwango vya mitihani...", "Search past papers, subjects, or exam levels...")}
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                className="pl-9"
              />
            </div>
            <div className="flex flex-wrap gap-1.5">
              {levelOptions.map((lvl) => (
                <button
                  key={lvl}
                  type="button"
                  onClick={() => setLevelFilter(lvl)}
                  className={`rounded-full border px-3 py-1 text-xs font-semibold transition ${
                    levelFilter === lvl
                      ? "border-primary bg-primary text-primary-foreground"
                      : "border-border bg-card text-muted-foreground hover:text-foreground"
                  }`}
                >
                  {LEVEL_LABEL_SW[lvl] ?? lvl}
                </button>
              ))}
            </div>
            <div className="flex flex-wrap gap-1.5">
              {CATEGORIES.map((c) => (
                <button
                  key={c.value}
                  type="button"
                  onClick={() => setCategoryFilter(c.value)}
                  className={`rounded-md border px-2.5 py-1 text-xs font-medium transition ${
                    categoryFilter === c.value
                      ? "border-primary/40 bg-primary/10 text-primary"
                      : "border-border text-muted-foreground"
                  }`}
                >
                  {t(CATEGORIES_SW[c.value] ?? c.label, c.label)}
                </button>
              ))}
            </div>
          </CardHeader>
          <CardContent>
            {isLoading ? (
              <div className="flex items-center justify-center py-12 text-sm text-muted-foreground">
                <Loader2 className="mr-2 h-4 w-4 animate-spin" /> {t("Inapakia Maktaba ya shule...", "Loading school Maktaba...")}
              </div>
            ) : filtered.length === 0 ? (
              <div className="flex flex-col items-center justify-center py-12 text-center">
                <FolderOpen className="mb-2 h-8 w-8 text-muted-foreground/60" />
                <p className="text-sm font-semibold">{t("Bado hakuna vipengee vya Maktaba vinavyolingana", "No matching Maktaba items yet")}</p>
                <p className="text-xs text-muted-foreground">
                  {t("Chapisha karatasi yako ya kwanza ya NECTA, mfumo wa kupima, au maelezo ya kujisomea upande wa kushoto.", "Publish your first NECTA past paper, marking scheme, or revision note on the left.")}
                </p>
              </div>
            ) : (
              <div className="divide-y divide-border">
                {filtered.map((item) => (
                  <div
                    key={item.id}
                    className="flex flex-col gap-3 py-3.5 sm:flex-row sm:items-center sm:justify-between"
                  >
                    <div className="flex items-start gap-3">
                      <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-lg border bg-primary/5 text-primary">
                        {item.category === "marking_scheme" ? (
                          <FileCheck2 className="h-5 w-5" />
                        ) : item.category === "notes" ? (
                          <BookOpen className="h-5 w-5" />
                        ) : (
                          <FileText className="h-5 w-5" />
                        )}
                      </div>
                      <div>
                        <p className="text-sm font-semibold">{item.title}</p>
                        <p className="text-xs text-muted-foreground">
                          {item.examLevel} · {item.subject} · {item.year} ·{" "}
                          {formatBytes(item.fileSizeBytes)}
                        </p>
                        {item.summaryText && (
                          <p className="mt-1 line-clamp-1 text-xs text-muted-foreground/80">
                            {item.summaryText}
                          </p>
                        )}
                      </div>
                    </div>
                    <Button
                      variant="outline"
                      size="sm"
                      onClick={() => openResource(item)}
                      disabled={!item.fileKey && !item.fileUrl}
                    >
                      {t("Fungua PDF", "Open PDF")} <ExternalLink className="ml-1.5 h-3.5 w-3.5" />
                    </Button>
                  </div>
                ))}
              </div>
            )}
          </CardContent>
        </Card>
      </div>

      {/* ── Physical TIE books ─────────────────────────────────────────────
          The register is shared: a copy issued on a phone shows up here as out,
          and a copy returned on a phone comes back to this shelf count. The
          numbers below are derived from the loans, never stored beside them. */}
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-5">
        {[
          { label: t("Vichwa kwenye sajili", "Titles on the register"), value: String(totals.titles), note: t(`${totals.copies} ninao milikiwa`, `${totals.copies} copies owned`) },
          { label: t("Kwenye rafu", "On the shelf"), value: String(totals.available), note: t("tayari kutoa", "ready to issue") },
          { label: t("Poa wanafunzi", "With learners"), value: String(totals.borrowed), note: t("bado haijarejeshwa", "not yet returned") },
          { label: t("Zimeondolewa", "Written off"), value: String(totals.lost), note: t("hazirudi tena", "never coming back") },
          {
            label: t("Faini za vitabu zisizolipwa", "Unpaid book fines"),
            value: `TZS ${totals.finesOutstanding.toLocaleString("en-US")}`,
            note: t("zinashikiliwa wakati wa ufuatiliaji", "held at clearance"),
          },
        ].map((stat) => (
          <Card key={stat.label}>
            <CardContent className="p-4">
              <p className="text-[11px] font-bold uppercase tracking-[0.12em] text-muted-foreground">
                {stat.label}
              </p>
              <p className="mt-1 font-headline text-2xl font-bold tabular-nums">{stat.value}</p>
              <p className="text-xs text-muted-foreground">{stat.note}</p>
            </CardContent>
          </Card>
        ))}
      </div>

      <div className="grid gap-6 lg:grid-cols-2">
        <Card>
          <CardHeader>
            <CardTitle className="flex items-center gap-2 text-base">
              <Library className="h-4 w-4 text-primary" />
              {t("Rafu halisi za TIE", "Physical TIE shelves")}
            </CardTitle>
            <CardDescription>
              {t("Mali iliyosajiliwa kutoka simu. Msimbo na rafu ni za shule; nakala hesabiwa inapatikana tu mwanafunzi yuko nayo na haijaondolewa.", "Stock registered from the phone. Codes and shelves are the school&apos;s own; a copy is only counted as available when no learner is holding it and it was not written off.")}
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-4">
            <div className="flex flex-col gap-2 sm:flex-row">
              <div className="relative flex-1">
                <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" />
                <Input
                  className="pl-9"
                  placeholder={t("Tafuta kichwa, somo, msimbo au rafu", "Search title, subject, code or shelf")}
                  value={shelfSearch}
                  onChange={(e) => setShelfSearch(e.target.value)}
                />
              </div>
              <select
                aria-label="Filter the shelf"
                value={shelfStatus}
                onChange={(e) => setShelfStatus(e.target.value)}
                className="h-10 rounded-md border border-input bg-background px-3 text-sm"
              >
                <option value="All">{t("Vichwa vyote", "All titles")}</option>
                <option value="On shelf">{t("Kwenye rafu", "On the shelf")}</option>
                <option value="All out">{t("Nakala zote zimetoka", "All copies out")}</option>
              </select>
            </div>

            {booksLoading ? (
              <div className="flex items-center justify-center py-10 text-sm text-muted-foreground">
                <Loader2 className="mr-2 h-4 w-4 animate-spin" /> {t("Inapakia sajili...", "Loading the register...")}
              </div>
            ) : visibleShelf.length === 0 ? (
              <div className="flex flex-col items-center justify-center py-10 text-center">
                <BookMarked className="mb-2 h-8 w-8 text-muted-foreground/60" />
                <p className="text-sm font-semibold">
                  {shelf.length === 0 ? t("Hakuna vitabu vilivyosajiliwa bado", "No physical books registered yet") : t("Hakuna vichwa vinavyolingana na kichujio hicho", "No titles match that filter")}
                </p>
                <p className="text-xs text-muted-foreground">
                  {shelf.length === 0
                    ? t("Sajili mali ya TIE kwenye programu ya simu; itaonekana hapa kwenye picha inayofuata.", "Register TIE stock on the mobile app; it appears here on the next snapshot.")
                    : t("Safisha utafutaji au badilisha kichujio kurudi kwenye vichwa vyote.", "Clear the search or switch the filter back to all titles.")}
                </p>
              </div>
            ) : (
              <div className="divide-y divide-border">
                {visibleShelf.map((book) => (
                  <div key={book.id} className="flex items-start justify-between gap-3 py-3">
                    <div className="min-w-0">
                      <p className="truncate text-sm font-semibold">{book.title}</p>
                      <p className="text-xs text-muted-foreground">
                        {book.subject} · {book.formLevel} · {book.code} · {t("Rafu", "Shelf")} {book.shelf}
                      </p>
                      {book.lostCopies > 0 && (
                        <p className="mt-1 flex items-center gap-1 text-xs text-destructive">
                          <AlertTriangle className="h-3 w-3" />
                          {t(`${book.lostCopies} zimeondolewa`, `${book.lostCopies} written off`)} · TZS{" "}
                          {(book.lostCopies * book.replacementCostTzs).toLocaleString("en-US")} {t("zinatolipwa", "chargeable")}
                        </p>
                      )}
                    </div>
                    <div className="shrink-0 text-right">
                      <Badge variant={book.availableCopies > 0 ? "outline" : "destructive"}>
                        {book.availableCopies}/{book.totalCopies} {t("kwenye rafu", "on shelf")}
                      </Badge>
                      <p className="mt-1 text-[11px] text-muted-foreground">
                        {t(`${book.borrowedCopies} zimetoka`, `${book.borrowedCopies} out`)} · TZS {book.replacementCostTzs.toLocaleString("en-US")} {t("kubadilisha", "to replace")}
                      </p>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </CardContent>
        </Card>

        <Card>
          <CardHeader>
            <CardTitle className="flex items-center gap-2 text-base">
              <BookOpen className="h-4 w-4 text-primary" />
              {t("Daftari la Mikopo", "Loan ledger")}
            </CardTitle>
            <CardDescription>
              {t("Mstari kwa kila nakala, mpya kwanza. Nakaliyotea inabaki na faini yake hadi mlezi alilipu wakati wa ufuatiliaji.", "One line per copy, newest first. A lost copy keeps its fine until the guardian settles it at clearance.")}
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-4">
            <div className="flex flex-col gap-2 sm:flex-row">
              <div className="relative flex-1">
                <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-muted-foreground" />
                <Input
                  className="pl-9"
                  placeholder={t("Tafuta mwanafunzi, darasa au msimbo wa nakala", "Search learner, class or copy code")}
                  value={ledgerSearch}
                  onChange={(e) => setLedgerSearch(e.target.value)}
                />
              </div>
              <select
                aria-label="Filter the ledger"
                value={ledgerStatus}
                onChange={(e) => setLedgerStatus(e.target.value)}
                className="h-10 rounded-md border border-input bg-background px-3 text-sm"
              >
                <option value="All">{t("Mikopo yote", "All loans")}</option>
                <option value="Borrowed">{t("Bado nje", "Still out")}</option>
                <option value="Returned">{t("Imerudishwa", "Returned")}</option>
                <option value="Lost">{t("Imepotea", "Lost")}</option>
              </select>
            </div>

            {loansLoading ? (
              <div className="flex items-center justify-center py-10 text-sm text-muted-foreground">
                <Loader2 className="mr-2 h-4 w-4 animate-spin" /> {t("Inapakia daftari...", "Loading the ledger...")}
              </div>
            ) : visibleLoans.length === 0 ? (
              <div className="flex flex-col items-center justify-center py-10 text-center">
                <CheckCircle2 className="mb-2 h-8 w-8 text-muted-foreground/60" />
                <p className="text-sm font-semibold">
                  {loans.length === 0 ? t("Hakuna kilichotolewa bado", "Nothing issued yet") : t("Hakuna mikopo inayolingana na kichujio hicho", "No loans match that filter")}
                </p>
                <p className="text-xs text-muted-foreground">
                  {loans.length === 0
                    ? t("Toa kitabu cha TIE kutoka maktaba ya simu na mkopo utaonekana hapa.", "Issue a TIE book from the mobile library and the loan appears here.")
                    : t("Safisha utafutaji au rudi kwenye mikopo yote.", "Clear the search or switch back to all loans.")}
                </p>
              </div>
            ) : (
              <div className="divide-y divide-border">
                {visibleLoans.slice(0, 40).map((loan) => (
                  <div key={loan.id} className="flex items-start justify-between gap-3 py-3">
                    <div className="min-w-0">
                      <p className="truncate text-sm font-semibold">{loan.learnerName}</p>
                      <p className="text-xs text-muted-foreground">
                        {loan.className || t("Darasa halijawekwa", "Class not set")} · {loan.bookTitle} · {loan.copyCode}
                      </p>
                      <p className="text-[11px] text-muted-foreground">
                        {t("Imetolewa na", "Issued by")} {loan.issuedBy || t("haijulikani", "unknown")}
                        {loan.dueDateLabel ? t(` · inatarajiwa ${loan.dueDateLabel}`, ` · due ${loan.dueDateLabel}`) : ""}
                      </p>
                    </div>
                    <div className="shrink-0 text-right">
                      <Badge
                        variant={
                          loan.status === "Lost"
                            ? "destructive"
                            : loan.status === "Returned"
                              ? "secondary"
                              : "outline"
                        }
                      >
                        {loan.status === "Borrowed" ? t("Iko nje", "Borrowed") : loan.status === "Returned" ? t("Imerudishwa", "Returned") : loan.status === "Lost" ? t("Imepotea", "Lost") : loan.status}
                      </Badge>
                      {loan.fineTzs > 0 && (
                        <p className="mt-1 text-[11px] font-semibold tabular-nums">
                          TZS {loan.fineTzs.toLocaleString("en-US")}
                        </p>
                      )}
                    </div>
                  </div>
                ))}
                {visibleLoans.length > 40 && (
                  <p className="py-3 text-xs text-muted-foreground">
                    {t(`Inaonyesha 40 za karibuni kati ya ${visibleLoans.length} mikopo — punguza utafutaji kuona iliyobaki.`, `Showing the 40 most recent of ${visibleLoans.length} loans — narrow the search to see the rest.`)}
                  </p>
                )}
              </div>
            )}
          </CardContent>
        </Card>
      </div>
    </div>
  )
}
