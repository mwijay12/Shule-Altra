"use client"

import * as React from "react"
import { useState, useMemo } from "react"
import {
  Plus,
  Search,
  Download,
  Loader2,
  MoreHorizontal,
  UserCog,
  Power,
  ShieldCheck,
  Briefcase,
  AlertCircle,
  Users,
  ChevronRight,
  GraduationCap,
  UserCheck,
  Building2,
} from "lucide-react"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { AnimatedNumber } from "@/components/ui/animated-number"
import {
  Table,
  TableBody,
  TableCell,
  TableHead,
  TableHeader,
  TableRow,
} from "@/components/ui/table"
import { Badge } from "@/components/ui/badge"
import { Avatar, AvatarFallback } from "@/components/ui/avatar"
import { Card, CardContent, CardHeader, CardTitle, CardDescription } from "@/components/ui/card"
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle, DialogTrigger, DialogFooter } from "@/components/ui/dialog"
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from "@/components/ui/alert-dialog"
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { cn } from "@/lib/utils"
import { useToast } from "@/hooks/use-toast"
import { useFirestore, useCollection, useMemoFirebase } from "@/firebase"
import { collection, doc, query, orderBy, serverTimestamp, runTransaction, updateDoc } from "firebase/firestore"
import { useAuth } from "@/hooks/use-auth"
import { staffSchema, type StaffFormData } from "@/lib/validations/staff"
import { generateStaffNo } from "@/lib/staff-utils"
import { describeInviteProblem } from "@/lib/staff-invites"
import { enrolStaffMember } from "@/lib/staff-enrolment"
import { Staff } from "@/types/staff"
import { TeachingAssignments } from "@/components/staff/teaching-assignments"
import { StaffDuties } from "@/components/staff/staff-duties"
import { StaffAccessEditor } from "@/components/staff/staff-access"
import { StaffRoleHistory } from "@/components/staff/staff-role-history"
import { StatCard } from "@/components/admin/stat-card";
import { ChartPanel, StaffMix, DepartmentLoad } from "@/components/admin/module-charts";
import { useT } from "@/lib/i18n/locale-context"

export default function StaffPage() {
  const { toast } = useToast()
  const t = useT()
  const db = useFirestore()
  const { user, schoolId, role: currentUserRole, loading: authLoading } = useAuth()

  const [searchTerm, setSearchTerm] = useState("")
  const [isAddingStaff, setIsAddingStaff] = useState(false)
  const [isSaving, setIsSaving] = useState(false)
  const [errors, setErrors] = useState<Record<string, string>>({})
  const [statusTarget, setStatusTarget] = useState<Staff | null>(null)
  const [assignmentTarget, setAssignmentTarget] = useState<Staff | null>(null)
  const [dutyTarget, setDutyTarget] = useState<Staff | null>(null)
  const [accessTarget, setAccessTarget] = useState<Staff | null>(null)

  const staffQuery = useMemoFirebase(() => {
    if (!schoolId) return null;
    return query(collection(db, "schools", schoolId, "staff"), orderBy("fullName", "asc"))
  }, [db, schoolId])

  const { data: staff, isLoading: staffLoading } = useCollection<Staff>(staffQuery)

  const filteredStaff = useMemo(() => {
    if (!staff) return []
    return staff.filter(s =>
      s.fullName?.toLowerCase().includes(searchTerm.toLowerCase()) ||
      s.staffNo?.toLowerCase().includes(searchTerm.toLowerCase())
    )
  }, [searchTerm, staff])

  const handleEnrollStaff = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault()
    if (!schoolId) return

    const formData = new FormData(e.currentTarget)
    const rawData = {
      fullName: formData.get("fullName") as string,
      email: formData.get("email") as string,
      phone: formData.get("phone") as string,
      role: formData.get("role") as any,
      department: formData.get("department") as string,
      title: formData.get("title") as string,
      joinedDate: formData.get("joinedDate") as string,
    }

    const validation = staffSchema.safeParse(rawData)
    if (!validation.success) {
      const fieldErrors: Record<string, string> = {}
      validation.error.errors.forEach(err => {
        if (err.path[0]) fieldErrors[err.path[0].toString()] = err.message
      })
      setErrors(fieldErrors)
      return
    }

    setIsSaving(true)
    setErrors({})

    try {
      const staffNo = await generateStaffNo(db, schoolId)
      // The invite has to carry the same address the user will sign in with,
      // and the rules only accept a lowercase document id.
      const inviteProblem = describeInviteProblem({
        email: validation.data.email,
        fullName: validation.data.fullName,
        role: validation.data.role as any,
        department: validation.data.department,
        title: rawData.title,
        phone: validation.data.phone,
      })
      if (inviteProblem) throw new Error(inviteProblem)

      const result = await enrolStaffMember(
        db,
        schoolId,
        {
          fullName: validation.data.fullName,
          email: validation.data.email,
          phone: validation.data.phone,
          role: validation.data.role,
          department: validation.data.department,
          title: rawData.title,
          joinedDate: validation.data.joinedDate,
          authUid: String(formData.get("authUid") || "").trim(),
          staffNo,
        },
        user?.uid ?? ""
      )

      setIsAddingStaff(false)
      setErrors({})
      toast({
        title: t("Mtumishi amesajiliwa", "Personnel Enrolled"),
        description: result.linkedToUid
          ? t(`${validation.data.fullName} ameongezwa kama ${staffNo} na sasa anaweza kuingia.`, `${validation.data.fullName} was added as ${staffNo} and can sign in now.`)
          : t(`${validation.data.fullName} ameongezwa kama ${staffNo}. Anaingia kwa Google kwa kutumia ${result.inviteEmail} na wadhifa wake hupewa kiotomatiki.`, `${validation.data.fullName} was added as ${staffNo}. They sign in with Google using ${result.inviteEmail} and are given their role automatically.`),
      })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Usajili umeshindikana", "Enrollment Failed"), description: err.message })
    } finally {
      setIsSaving(false)
    }
  }

  const toggleStaffStatus = async () => {
    if (!schoolId || !statusTarget) return
    try {
      const newStatus = !statusTarget.active
      await updateDoc(doc(db, "schools", schoolId, "staff", statusTarget.id), {
        active: newStatus
      })
      toast({
        title: newStatus ? t("Mtumishi amerudishwa", "Staff Reactivated") : t("Mtumishi amesitishwa", "Staff Deactivated"),
        description: t(`Hali ya ${statusTarget.fullName} imesasishwa kwenye daftari.`, `${statusTarget.fullName} status updated in registry.`)
      })
    } catch (err: any) {
      toast({ variant: "destructive", title: t("Usasishaji umeshindikana", "Update Failed"), description: err.message })
    } finally {
      setStatusTarget(null)
    }
  }

  if (authLoading) return <div className="p-20 text-center"><Loader2 className="animate-spin h-10 w-10 mx-auto text-primary" /></div>

  const isAdmin = currentUserRole === 'ADMIN' || currentUserRole === 'SUPER_ADMIN'

  const roster = (staff ?? []) as Staff[];

  return (
    <div className="space-y-6 pb-24 px-1 font-body">
      <div className="flex flex-col sm:flex-row justify-between items-start sm:items-center gap-4">
        <div className="space-y-1">
          <Badge variant="outline" className="border-primary/20 bg-primary/5 text-primary px-3 py-0.5 text-[11px] font-semibold rounded-full">
            {t("Sajili ya wafanyakazi · 2026", "Staff register · 2026")}
          </Badge>
          <h1 className="text-xl sm:text-2xl font-headline font-semibold text-primary tracking-tight">{t("Wafanyakazi", "Staff")}</h1>
          <p className="text-muted-foreground text-[13px] font-bold leading-none"><AnimatedNumber value={staff?.length || 0} /> {t("wafanyakazi kwenye orodha ya taasisi.", "staff members on the establishment.")}</p>
        </div>
        <div className="flex flex-wrap gap-2 w-full sm:w-auto">
          {isAdmin && (
            <Dialog open={isAddingStaff} onOpenChange={(open) => { setIsAddingStaff(open); if(!open) setErrors({}); }}>
              <DialogTrigger asChild>
                <Button className="flex-1 sm:flex-none rounded-full colorful-gradient h-11 shadow-xl font-semibold text-[12px] px-8 group">
                  <Plus className="mr-2 h-4 w-4 group-hover:scale-110 transition-transform" /> {t("Sajili Mtumishi", "Enroll Staff")}
                </Button>
              </DialogTrigger>
              <DialogContent className="rounded-[2.5rem] p-0 overflow-hidden border-none shadow-2xl max-w-lg">
                <DialogHeader className="bg-primary/5 p-8 border-b">
                  <DialogTitle className="text-xl font-headline font-semibold text-primary">{t("Usajili wa Wafanyakazi", "Faculty Enrollment")}</DialogTitle>
                  <DialogDescription className="text-[13px] font-bold">{t("Ongeza mwanachama mpya kwenye daftari la wafanyakazi la 2026", "Add new member to the 2026 personnel registry")}</DialogDescription>
                </DialogHeader>
                <form onSubmit={handleEnrollStaff} className="p-8 space-y-5 max-h-[70vh] overflow-y-auto">
                  <div className="space-y-1">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Jina Rasmi Kamili", "Full Legal Name")}</Label>
                    <Input name="fullName" placeholder={t("mf. NEEMA PAUL", "e.g. NEEMA PAUL")} className={cn("h-12 rounded-xl bg-muted/20 border-none font-bold uppercase px-5 shadow-inner", errors.fullName && "ring-1 ring-destructive")} />
                    {errors.fullName && <p className="text-[11px] text-destructive font-semibold mt-1 ml-1">{errors.fullName}</p>}
                  </div>
                  <div className="grid grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Anwani ya Barua Pepe", "Email Address")}</Label>
                      <Input name="email" type="email" placeholder="staff@shule.pro" className={cn("h-12 rounded-xl bg-muted/20 border-none font-bold px-5 shadow-inner", errors.email && "ring-1 ring-destructive")} />
                      {errors.email && <p className="text-[11px] text-destructive font-semibold mt-1 ml-1">{errors.email}</p>}
                    </div>
                    <div className="space-y-1">
                      <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Namba ya Simu", "Phone Number")}</Label>
                      <Input name="phone" placeholder="07XXXXXXXX" className={cn("h-12 rounded-xl bg-muted/20 border-none font-bold px-5 shadow-inner", errors.phone && "ring-1 ring-destructive")} />
                      {errors.phone && <p className="text-[11px] text-destructive font-semibold mt-1 ml-1">{errors.phone}</p>}
                    </div>
                  </div>
                  <div className="grid grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Wadhifa wa Taasisi", "Institutional Role")}</Label>
                      <Select name="role" defaultValue="TEACHER">
                        <SelectTrigger className="h-12 rounded-xl bg-muted/20 border-none font-semibold text-xs px-5 shadow-inner">
                          <SelectValue />
                        </SelectTrigger>
                        <SelectContent className="rounded-xl">
                          <SelectItem value="ADMIN">{t("Msimamizi", "Administrator")}</SelectItem>
                          <SelectItem value="TEACHER">{t("Wafanyakazi wa Kufundisha", "Teaching Staff")}</SelectItem>
                          <SelectItem value="ACCOUNTANT">{t("Mhasibu", "Accountant")}</SelectItem>
                          <SelectItem value="BURSAR">{t("Mkusanyaji Ada", "Bursar")}</SelectItem>
                          <SelectItem value="VIEWER">{t("Mtazamaji (mdogo)", "Viewer (limited)")}</SelectItem>
                        </SelectContent>
                      </Select>
                    </div>
                    <div className="space-y-1">
                      <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Idara", "Department")}</Label>
                      <Input name="department" placeholder={t("mf. Sayansi", "e.g. Science")} className="h-12 rounded-xl bg-muted/20 border-none font-bold px-5 shadow-inner" />
                    </div>
                  </div>
                  <div className="space-y-1">
                    <Label htmlFor="title" className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Wadhifa wa Kazi", "Job Title")}</Label>
                    <Input id="title" name="title" placeholder={t("mf. Mwalimu Mkuu", "e.g. Senior Teacher")} className="h-12 rounded-xl bg-muted/20 border-none font-bold px-5 shadow-inner" />
                    <p className="text-xs text-muted-foreground">{t("Inaonyeshwa chini ya jina kwenye kituo cha simu. Ikiachwa tupu hutumia jina la wadhifa.", "Shown under the name in the mobile hub. Leave blank to use the role&apos;s name.")}</p>
                  </div>
                  <div className="space-y-1">
                    <Label htmlFor="authUid" className="text-[12px] font-semibold text-muted-foreground ml-1">{t("UID ya Uthibitisho wa Firebase (hiari)", "Firebase Authentication UID (optional)")}</Label>
                    <Input id="authUid" name="authUid" placeholder={t("UID ya akaunti iliyopo", "Existing account UID")} autoComplete="off" />
                    <p className="text-xs text-muted-foreground">{t("Hiari. Kwa unajua UID ya uthibitisho wa Firebase ya mtu huyo, anaweza kuingia mara moja; ukiacha tupu bado anaweza — usajili huandika mwaliko wa kazi kwa barua pepe yake, hivyo kuingia kwake kwa kwanza kwa Google kunachukua akaunti na kupewa wadhifa huu kiotomatiki, kwenye mtandaoni na simu. Fomu hii hutengeneza wala kuthibitisha akaunti ya Firebase; rekodi zilizo hapo hazibadilishwi.", "Optional. If you know the person&apos;s Firebase Authentication UID they can sign in immediately; leave it blank and they still can — the enrolment writes a staff invite for their email, so their first verified Google sign-in claims the account and receives this role automatically, on web and on mobile. This form does not create or verify a Firebase account; existing records are not migrated.")}</p>
                  </div>
                  <div className="space-y-1">
                    <Label className="text-[12px] font-semibold text-muted-foreground ml-1">{t("Tarehe ya Kujiunga", "Join Date")}</Label>
                    <Input name="joinedDate" type="date" className="h-12 rounded-xl bg-muted/20 border-none font-bold px-5 shadow-inner" />
                  </div>
                  <Button type="submit" disabled={isSaving} className="w-full h-14 rounded-2xl colorful-gradient font-semibold text-xs shadow-xl mt-2">
                    {isSaving ? <Loader2 className="animate-spin h-5 w-5" /> : t("Hifadhi mtumishi", "Save staff member")}
                  </Button>
                </form>
              </DialogContent>
            </Dialog>
          )}
        </div>
      </div>

      <div className="grid gap-4 grid-cols-1 sm:grid-cols-2 lg:grid-cols-4">
        <StatCard index={0} label={t("Kwenye orodha", "On the establishment")} value={roster.length} icon={Users} tone="primary" sub={t("Kila mtumishi aliyosajiliwa", "Every enrolled staff member")} />
        <StatCard index={1} label={t("Kufundisha", "Teaching")} value={roster.filter((p) => p.role === 'TEACHER').length} icon={GraduationCap} tone="accent"
          progress={roster.length ? (roster.filter((p) => p.role === 'TEACHER').length / roster.length) * 100 : 0}
          sub={t("Sehemu ya orodha", "Share of the establishment")} />
        <StatCard index={2} label={t("Hai", "Active")} value={roster.filter((p) => p.active).length} icon={UserCheck} tone="emerald"
          progress={roster.length ? (roster.filter((p) => p.active).length / roster.length) * 100 : 0}
          sub={t(`${roster.filter((p) => !p.active).length} wamewekwa kuwa hawafanyi kazi`, `${roster.filter((p) => !p.active).length} marked inactive`)} />
        <StatCard index={3} label={t("Idara", "Departments")} value={new Set(roster.map((p) => p.department).filter(Boolean)).size} icon={Building2} tone="slate" sub={t("Idara tofauti zilizorekodiwa", "Distinct departments recorded")} />
      </div>

      <div className="grid gap-4 lg:grid-cols-3">
        <ChartPanel title={t("Orodha kwa wadhifa", "Establishment by role")} hint={t("Nani ana kiwango gani cha ruhusa.", "Who holds which band of access.")} className="lg:col-span-1" data-reveal>
          <StaffMix staff={roster} />
        </ChartPanel>
        <ChartPanel title={t("Ufunikaji wa kufundisha", "Teaching coverage")} hint={t("Wafanyakazi waliorekodiwa kwa kila idara.", "Staff recorded against each department.")} className="lg:col-span-2" data-reveal>
          <DepartmentLoad staff={roster} />
        </ChartPanel>
      </div>

      <Card className="border-none shadow-2xl overflow-hidden bg-card rounded-[2.5rem]">
        <CardHeader className="bg-muted/20 border-b p-6 sm:p-8 flex flex-col sm:flex-row justify-between gap-4">
          <div className="relative flex-1 max-w-sm group">
            <Search className="absolute left-4 top-1/2 -translate-y-1/2 h-4 w-4 text-muted-foreground group-focus-within:text-primary transition-colors z-10" />
            <Input
              placeholder={t("Tafuta mtumishi kwa jina au ID...", "Find personnel by name or ID...")}
              className="pl-12 bg-white border-none rounded-full h-12 shadow-inner font-bold text-xs"
              value={searchTerm}
              onChange={(e) => setSearchTerm(e.target.value)}
            />
          </div>
        </CardHeader>
        <CardContent className="p-0 overflow-x-auto">
          {staffLoading ? (
            <div className="p-20 text-center"><Loader2 className="animate-spin h-10 w-10 mx-auto text-primary" /></div>
          ) : filteredStaff.length === 0 ? (
            <div className="p-20 text-center opacity-30 flex flex-col items-center gap-4">
              <Users className="h-12 w-12" />
              <p className="text-[13px] font-semibold">{t("Hakuna Mtumishi Aliyepatikana", "No Personnel Identified")}</p>
            </div>
          ) : (
            <Table className="min-w-[900px]">
              <TableHeader className="bg-muted/30">
                <TableRow className="border-none h-14">
                  <TableHead className="pl-8 text-[12px] font-semibold">{t("Mtumishi", "Staff member")}</TableHead>
                  <TableHead className="text-[12px] font-semibold">{t("Wadhifa", "Role")}</TableHead>
                  <TableHead className="text-[12px] font-semibold">{t("Idara", "Department")}</TableHead>
                  <TableHead className="text-[12px] font-semibold">{t("Simu", "Phone")}</TableHead>
                  <TableHead className="text-[12px] font-semibold text-center">{t("Hali", "Status")}</TableHead>
                  <TableHead className="text-right pr-8 text-[12px] font-semibold">{t("Kudhibiti", "Control")}</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody className="sd-stagger-rows">
                {filteredStaff.map((person) => (
                  <TableRow key={person.id} className={cn("group hover:bg-primary/[0.02] border-b last:border-none transition-colors", !person.active && "opacity-60")}>
                    <TableCell className="pl-8 py-5">
                      <div className="flex items-center gap-4">
                        <Avatar className="h-12 w-12 rounded-2xl shadow-lg shrink-0 border-2 border-white transition-transform group-hover:scale-110 overflow-hidden bg-primary/5">
                          <AvatarFallback className="font-semibold text-primary">{person.fullName?.charAt(0)}</AvatarFallback>
                        </Avatar>
                        <div className="flex flex-col">
                          <span className="font-semibold text-sm text-foreground/80 group-hover:text-primary transition-colors truncate max-w-[200px]">{person.fullName}</span>
                          <span className="text-[12px] text-muted-foreground font-mono font-semibold">{person.staffNo}</span>
                        </div>
                      </div>
                    </TableCell>
                    <TableCell>
                      <Badge className={cn(
                        "text-[11px] font-black uppercase tracking-widest px-3 py-0.5 rounded-full border-none shadow-sm",
                        person.role === 'ADMIN' ? "bg-primary/10 text-primary" :
                        person.role === 'TEACHER' ? "bg-blue-100 text-blue-700" : "bg-green-100 text-green-700"
                      )}>
                        {person.role === 'ADMIN' ? t("MSIMAMIZI", "ADMIN") : person.role === 'TEACHER' ? t("MWALIMU", "TEACHER") : person.role === 'ACCOUNTANT' ? t("MHASIBU", "ACCOUNTANT") : person.role === 'BURSAR' ? t("MKUSANYAJI ADA", "BURSAR") : t("MTAZAMAJI", "VIEWER")}
                      </Badge>
                    </TableCell>
                    <TableCell className="text-[13px] font-bold text-foreground/70">
                      {person.department || t("Jumla", "General")}
                      {!!person.duties?.length && <p className="mt-1 text-xs font-normal text-muted-foreground">{person.duties.join(' · ')}{person.classTeacherClasses?.length ? ` (${person.classTeacherClasses.join(', ')})` : ''}</p>}
                    </TableCell>
                    <TableCell className="text-[13px] font-bold text-foreground/70">
                      {person.phone}
                    </TableCell>
                    <TableCell className="text-center">
                      <Badge className={cn(
                        "text-[11px] font-black uppercase tracking-widest px-4 py-1 rounded-full border-none shadow-sm",
                        person.active ? "bg-green-500 text-white" : "bg-muted-foreground/30 text-muted-foreground"
                      )}>
                        {person.active ? t("Hai", "Active") : t("Haihatimani", "Inactive")}
                      </Badge>
                    </TableCell>
                    <TableCell className="text-right pr-8">
                      {isAdmin && (
                        <DropdownMenu>
                          <DropdownMenuTrigger asChild>
                            <Button variant="ghost" className="h-8 w-8 p-0 rounded-full hover:bg-primary/5">
                              <MoreHorizontal className="h-4 w-4" />
                            </Button>
                          </DropdownMenuTrigger>
                          <DropdownMenuContent align="end" className="rounded-2xl w-48 font-body">
                            <DropdownMenuLabel className="text-[12px] font-semibold text-muted-foreground px-4">{t("Simamia", "Manage")}</DropdownMenuLabel>
                            <DropdownMenuItem className="px-4 py-3 cursor-pointer" onClick={() => setAccessTarget(person)}>{t("Badilisha wadhifa wa ruhusa", "Change access role")}</DropdownMenuItem>
                            <DropdownMenuItem className="px-4 py-3 cursor-pointer" onClick={() => setDutyTarget(person)}>{t("Simamia majukumu ya wafanyakazi", "Manage staff duties")}</DropdownMenuItem>
                            {person.role === 'TEACHER' && <DropdownMenuItem className="px-4 py-3 cursor-pointer" onClick={() => setAssignmentTarget(person)}>{t("Panga masomo ya kufundisha", "Assign teaching subjects")}</DropdownMenuItem>}
                            <DropdownMenuItem className="px-4 py-3 cursor-pointer group" onClick={() => setStatusTarget(person)}>
                              <Power className={cn("mr-3 h-4 w-4 group-hover:scale-110 transition-transform", person.active ? "text-destructive" : "text-green-600")} />
                              <span className="font-bold text-xs">{person.active ? t("Simamisha", "Deactivate") : t("Rudisha", "Reactivate")}</span>
                            </DropdownMenuItem>
                          </DropdownMenuContent>
                        </DropdownMenu>
                      )}
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          )}
        </CardContent>
      </Card>

      {isAdmin && schoolId && <StaffRoleHistory schoolId={schoolId} staff={roster} />}

      <Dialog open={!!assignmentTarget} onOpenChange={open => { if (!open) setAssignmentTarget(null) }}>
        <DialogContent className="max-h-[85vh] overflow-y-auto"><DialogHeader><DialogTitle>{t("Majukumu ya kufundisha", "Teaching assignments")}</DialogTitle><DialogDescription>{assignmentTarget?.fullName}</DialogDescription></DialogHeader>{assignmentTarget && <TeachingAssignments key={assignmentTarget.id} person={assignmentTarget} />}</DialogContent>
      </Dialog>

      <Dialog open={!!accessTarget} onOpenChange={open => { if (!open) setAccessTarget(null) }}>
        <DialogContent className="max-h-[85vh] overflow-y-auto"><DialogHeader><DialogTitle>{t("Wadhifa wa ruhusa wa mtumishi", "Staff access role")}</DialogTitle><DialogDescription>{accessTarget?.fullName}</DialogDescription></DialogHeader>{accessTarget && schoolId && <StaffAccessEditor key={accessTarget.id} person={accessTarget} schoolId={schoolId} onSaved={() => { setAccessTarget(null); toast({ title: t('Wadhifa wa ruhusa umehifadhiwa', 'Access role saved'), description: t('Akaunti ya Uthibitisho wa Firebase haikubadilishwa.', 'The Firebase Authentication account was not changed.') }) }} />}</DialogContent>
      </Dialog>

      <Dialog open={!!dutyTarget} onOpenChange={open => { if (!open) setDutyTarget(null) }}>
        <DialogContent className="max-h-[85vh] overflow-y-auto"><DialogHeader><DialogTitle>{t("Majukumu ya mtumishi", "Staff duties")}</DialogTitle><DialogDescription>{dutyTarget?.fullName}</DialogDescription></DialogHeader>{dutyTarget && schoolId && <StaffDuties key={dutyTarget.id} person={dutyTarget} schoolId={schoolId} onSaved={() => { setDutyTarget(null); toast({ title: t('Majukumu yamehifadhiwa', 'Duties saved'), description: t('Ruhusa za kufikia hazijabadilishwa.', 'Access permissions were not changed.') }) }} />}</DialogContent>
      </Dialog>

      <AlertDialog open={!!statusTarget} onOpenChange={(open) => !open && setStatusTarget(null)}>
        <AlertDialogContent className="rounded-[2.5rem] p-8 border-none shadow-2xl">
          <AlertDialogHeader className="space-y-4">
            <div className={cn("h-16 w-16 rounded-3xl flex items-center justify-center mx-auto shadow-inner", statusTarget?.active ? "bg-destructive/10 text-destructive" : "bg-green-50 text-green-600")}>
              {statusTarget?.active ? <AlertCircle className="h-8 w-8" /> : <ShieldCheck className="h-8 w-8" />}
            </div>
            <AlertDialogTitle className="text-xl font-headline font-semibold text-center">
              {statusTarget?.active ? t("Simamisha mtumishi huyu?", "Deactivate this staff member?") : t("Rudisha mtumishi huyu?", "Reactivate this staff member?")}
            </AlertDialogTitle>
            <AlertDialogDescription className="text-center text-xs font-medium text-muted-foreground leading-relaxed">
              {statusTarget?.active
                ? t(`Kumweka ${statusTarget.fullName} kuwa hafanyi kazi. Hii inazuia alama mpya za mwalimu chini ya kanuni zilizosasishwa, lakini haizimii kuingia kwake wala kuondoa ruhusa nyingine. Zima akaunti yake ya Uthibitisho wa Firebase kando kama inahitajika.`, `Marking ${statusTarget.fullName} inactive. This blocks new teacher marks under the updated rules, but does not disable their login or revoke other access. Disable their Firebase Authentication account separately if needed.`)
                : t(`Kumweka ${statusTarget?.fullName} kuwa hai. Hii hutengeneza wala kuwasha akaunti ya Uthibitisho wa Firebase.`, `Marking ${statusTarget?.fullName} active. This does not create or enable a Firebase Authentication account.`)}
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter className="gap-2 mt-6">
            <AlertDialogCancel className="rounded-full h-12 font-semibold text-[13px] border-muted/50">{t("Ghairi", "Cancel")}</AlertDialogCancel>
            <AlertDialogAction onClick={toggleStaffStatus} className={cn("rounded-full h-12 font-black uppercase text-[13px] tracking-widest px-8 shadow-xl border-none", statusTarget?.active ? "bg-destructive text-white hover:bg-destructive/90" : "colorful-gradient")}>
              {t("Thibitisha Mabadiliko", "Confirm Change")}
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </div>
  )
}
