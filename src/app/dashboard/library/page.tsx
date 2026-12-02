"use client"

import * as React from "react"
import { useState, useMemo } from "react"
import {
  BookOpen,
  FileText,
  Upload,
  Search,
  CheckCircle2,
  ExternalLink,
  Loader2,
  Sparkles,
  FileCheck2,
  FolderOpen,
} from "lucide-react"
import {
  collection,
  addDoc,
  query,
  orderBy,
  serverTimestamp,
} from "firebase/firestore"
import { useFirestore, useCollection, useUser, useMemoFirebase } from "@/firebase"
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

const LEVELS = ["All", "Form 1", "Form 2", "Form 3", "Form 4", "FTNA", "CSEE", "ACSEE", "General"] as const
const CATEGORIES = [
  { value: "all", label: "All resources" },
  { value: "past_paper", label: "Past Papers" },
  { value: "marking_scheme", label: "Marking Schemes" },
  { value: "notes", label: "Revision Notes" },
  { value: "timetable", label: "Exam Timetables" },
] as const

function formatBytes(bytes: number): string {
  if (!bytes || bytes <= 0) return "PDF"
  if (bytes < 1024 * 1024) return `${Math.max(1, Math.round(bytes / 1024))} KB`
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`
}

export default function LibraryPage() {
  const db = useFirestore()
  const { user } = useUser()
  const [search, setSearch] = useState("")
  const [levelFilter, setLevelFilter] = useState<string>("All")
  const [categoryFilter, setCategoryFilter] = useState<string>("all")

  // Upload form state
  const [title, setTitle] = useState("")
  const [subject, setSubject] = useState("Physics")
  const [examLevel, setExamLevel] = useState("CSEE")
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
      setFeedback("Resource published to Shule Altra Maktaba — synced live to mobile!")
    } catch (err: any) {
      setFeedback(err?.message || "Failed to publish resource.")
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
            Maktaba ya Shule · Cloudinary CDN + Firestore
          </p>
          <h1 className="font-headline text-2xl font-bold tracking-tight sm:text-3xl">
            Past Papers, Marking Schemes & Notes
          </h1>
          <p className="text-sm text-muted-foreground">
            Upload school past papers and revision notes once on Cloudinary free tier — staff read them offline in the mobile app and query Shule Altra AI directly about each paper.
          </p>
        </div>
        <Badge variant="outline" className="w-fit gap-1.5 px-3 py-1">
          <Sparkles className="h-3.5 w-3.5 text-primary" />
          {(items ?? []).length} live resources
        </Badge>
      </div>

      <div className="grid gap-6 lg:grid-cols-3">
        {/* Publish New Resource Form */}
        <Card className="lg:col-span-1">
          <CardHeader>
            <CardTitle className="flex items-center gap-2 text-base">
              <Upload className="h-4 w-4 text-primary" />
              Publish to Maktaba
            </CardTitle>
            <CardDescription>
              Attach a PDF (up to 10 MB on Cloudinary forever-free CDN) or paste a direct PDF link.
            </CardDescription>
          </CardHeader>
          <CardContent>
            <form onSubmit={handleUpload} className="space-y-4">
              <div className="space-y-1.5">
                <Label htmlFor="lib-title">Title</Label>
                <Input
                  id="lib-title"
                  placeholder="e.g. CSEE 2025: Physics Paper 1"
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  required
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1.5">
                  <Label htmlFor="lib-level">Level</Label>
                  <select
                    id="lib-level"
                    value={examLevel}
                    onChange={(e) => setExamLevel(e.target.value)}
                    className="h-10 w-full rounded-md border border-input bg-background px-3 text-sm"
                  >
                    {LEVELS.filter((l) => l !== "All").map((l) => (
                      <option key={l} value={l}>
                        {l}
                      </option>
                    ))}
                  </select>
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="lib-cat">Category</Label>
                  <select
                    id="lib-cat"
                    value={category}
                    onChange={(e) => setCategory(e.target.value as LibraryItemDoc["category"])}
                    className="h-10 w-full rounded-md border border-input bg-background px-3 text-sm"
                  >
                    <option value="past_paper">Past Paper</option>
                    <option value="marking_scheme">Marking Scheme</option>
                    <option value="notes">Revision Notes</option>
                    <option value="timetable">Exam Timetable</option>
                  </select>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1.5">
                  <Label htmlFor="lib-subject">Subject</Label>
                  <Input
                    id="lib-subject"
                    value={subject}
                    onChange={(e) => setSubject(e.target.value)}
                    required
                  />
                </div>
                <div className="space-y-1.5">
                  <Label htmlFor="lib-year">Year</Label>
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
                <Label htmlFor="lib-file">PDF File (AWS S3, max 25 MB)</Label>
                <Input
                  id="lib-file"
                  type="file"
                  accept="application/pdf"
                  onChange={(e) => setFile(e.target.files?.[0] ?? null)}
                />
              </div>

              <div className="space-y-1.5">
                <Label htmlFor="lib-url">Or Direct PDF URL (optional)</Label>
                <Input
                  id="lib-url"
                  type="url"
                  placeholder="https://..."
                  value={fileUrl}
                  onChange={(e) => setFileUrl(e.target.value)}
                />
              </div>

              <div className="space-y-1.5">
                <Label htmlFor="lib-summary">AI Paper Context / Topics (optional)</Label>
                <textarea
                  id="lib-summary"
                  rows={3}
                  placeholder="Key topics covered so Shule Altra AI answers accurately about this paper..."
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
                Publish Resource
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
                placeholder="Search past papers, subjects, or exam levels..."
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                className="pl-9"
              />
            </div>
            <div className="flex flex-wrap gap-1.5">
              {LEVELS.map((lvl) => (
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
                  {lvl}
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
                  {c.label}
                </button>
              ))}
            </div>
          </CardHeader>
          <CardContent>
            {isLoading ? (
              <div className="flex items-center justify-center py-12 text-sm text-muted-foreground">
                <Loader2 className="mr-2 h-4 w-4 animate-spin" /> Loading school Maktaba...
              </div>
            ) : filtered.length === 0 ? (
              <div className="flex flex-col items-center justify-center py-12 text-center">
                <FolderOpen className="mb-2 h-8 w-8 text-muted-foreground/60" />
                <p className="text-sm font-semibold">No matching Maktaba items yet</p>
                <p className="text-xs text-muted-foreground">
                  Publish your first NECTA past paper, marking scheme, or revision note on the left.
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
                      Open PDF <ExternalLink className="ml-1.5 h-3.5 w-3.5" />
                    </Button>
                  </div>
                ))}
              </div>
            )}
          </CardContent>
        </Card>
      </div>
    </div>
  )
}
