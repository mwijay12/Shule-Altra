"use client";

/**
 * @fileOverview Communications, the school's outbound mail room.
 *
 * The page never holds an address list. It asks the server what this role may
 * send and to how many people, previews the exact email that would go out, and
 * lets a human press send. Everything else (recipients, HTML, policy) is
 * resolved in /api/notifications/email.
 */

import * as React from "react";
import {
  AlertTriangle,
  CheckCircle2,
  Eye,
  Loader2,
  MailCheck,
  Send,
  Users,
  ShieldCheck,
  X,
} from "lucide-react";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";
import { AnimatedNumber } from "@/components/ui/animated-number";
import { StatCard } from "@/components/admin/stat-card";
import { ChartPanel, DeliveryRuns } from "@/components/admin/module-charts";
import { useToast } from "@/hooks/use-toast";
import { GuardianEmail } from "@/components/students/guardian-email";
import { SchoolAnnouncementsBoard } from "@/components/communications/school-announcements";
import { SmsRoom } from "@/components/communications/sms-room";
import { useT } from "@/lib/i18n/locale-context";

type Template = {
  id: string;
  title: string;
  audience: string;
  audienceSize: number;
  /** how many would really go today, once the mailbox ceiling applies */
  sendable: number;
  sample: string | null;
  allowed: boolean;
  reason: string;
  roles: string[];
};

type Capabilities = {
  provider: "smtp" | "resend" | "dry-run";
  from: string;
  host: string | null;
  note: string;
  limits: { maxPerSend: number; dailyLimit?: number; dailyRemaining?: number };
  copyTo: string | null;
  replyTo: string | null;
  testMode: { enabled: boolean; recipients: string[] };
  mailbox: { ok: boolean; message: string } | null;
  role: string | null;
  roleLabel: string | null;
  school: string;
  templates: Template[];
};

type Preview = {
  title: string;
  subject: string;
  to: string;
  recipients: number;
  html: string;
  text: string;
};

type Sent = {
  title: string;
  audience: string;
  attempted: number;
  audienceSize?: number;
  delivered: number;
  failed: number;
  provider: string;
  auditId: string;
  subject?: string;
  copyTo?: string | null;
  testMode?: string[] | null;
  sentTo?: string[];
  error?: string;
};

const AUDIENCE_LABEL: Record<string, string> = {
  "fee-defaulters": "Guardians with an open balance",
  "absent-today": "Guardians of learners absent today",
  "term-results": "Guardians of learners with results",
  "all-teachers": "Every teacher on the establishment",
  "all-staff": "Every member of staff",
};

const AUDIENCE_LABEL_SW: Record<string, string> = {
  "fee-defaulters": "Walezi wenye salio la kulipwa",
  "absent-today": "Walezi wa wanafunzi wasiohudhuria leo",
  "term-results": "Walezi wa wanafunzi wenye matokeo",
  "all-teachers": "Kila mwalimu kwenye orodha",
  "all-staff": "Kila mwanachama wa wafanyakazi",
};

export default function CommunicationsPage() {
  const { toast } = useToast();
  const t = useT();
  const [caps, setCaps] = React.useState<Capabilities | null>(null);
  const [loading, setLoading] = React.useState(true);
  const [busy, setBusy] = React.useState<string | null>(null);
  const [preview, setPreview] = React.useState<Preview | null>(null);
  const [sent, setSent] = React.useState<Sent[]>([]);
  const [probing, setProbing] = React.useState(false);

  const load = React.useCallback(async () => {
    try {
      const response = await fetch("/api/notifications/email", { cache: "no-store" });
      const body = (await response.json()) as Capabilities;
      setCaps(body);
    } catch {
      toast({ variant: "destructive", title: t("Haiwezekani kusoma chumba cha barua", "Could not read the mail room") });
    } finally {
      setLoading(false);
    }
  }, [toast]);

  React.useEffect(() => {
    void load();
  }, [load]);

  // "Does the mailbox actually work?", logs in, sends nothing.
  const probe = React.useCallback(async () => {
    setProbing(true);
    try {
      const response = await fetch("/api/notifications/email?probe=1", { cache: "no-store" });
      const body = (await response.json()) as Capabilities;
      setCaps(body);
      const mailbox = body.mailbox;
      toast({
        variant: mailbox?.ok ? "default" : "destructive",
        title: mailbox?.ok ? t("Sanduku la barua limejibu", "Mailbox answered") : t("Sanduku limekataa kuingia", "Mailbox refused the login"),
        description: mailbox?.message ?? t("Mtoaji hauwezi kupimwa bila vitambulisho vya SMTP.", "The provider cannot be probed without SMTP credentials."),
      });
    } catch {
      toast({ variant: "destructive", title: "Haiwezekani kufikia seva ya barua" });
    } finally {
      setProbing(false);
    }
  }, [toast]);

  const run = async (template: Template, mode: "preview" | "send") => {
    setBusy(`${template.id}:${mode}`);
    try {
      const response = await fetch("/api/notifications/email", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ template: template.id, mode }),
      });
      const body = await response.json();

      if (!response.ok) {
        toast({
          variant: "destructive",
          title: t("Imekataliwa", "Refused"),
          description: body?.error ?? t("Chumba cha barua kimekataa.", "The mail room said no."),
        });
        return;
      }

      if (mode === "preview") {
        setPreview(body as Preview);
        return;
      }

      const record = body as Sent;
      setSent((previous) => [record, ...previous].slice(0, 6));
      const where = record.provider === "smtp" ? "SMTP" : record.provider === "resend" ? "Resend" : "dry run";
      toast({
        variant: record.failed > 0 || record.error ? "destructive" : "default",
        title:
          record.provider === "dry-run"
            ? t(`Barua ${record.attempted} zimehaririwa (majaribio)`, `Rendered ${record.attempted} emails (dry run)`)
            : record.failed > 0
              ? t(`Zilitumwa ${record.delivered} kati ya ${record.attempted} · ${record.failed} zimeshindwa`, `Sent ${record.delivered} of ${record.attempted} · ${record.failed} failed`)
              : t(`Zilitumwa ${record.delivered} kati ya ${record.attempted}`, `Sent ${record.delivered} of ${record.attempted}`),
        description:
          record.provider === "dry-run"
            ? t("Ongeza SMTP_HOST/SMTP_USER/SMTP_PASS (au RESEND_API_KEY) ili kuzisambaza halisi.", "Add SMTP_HOST/SMTP_USER/SMTP_PASS (or RESEND_API_KEY) to deliver them for real.")
            : record.error ??
              t(`${where}${record.testMode ? " · masanduku ya majaribio tu" : ""} · ukaguzi ${record.auditId.slice(0, 8)}${
                record.copyTo ? ` · nakala ya ofisini kwa ${record.copyTo}` : ""
              }`, `${where}${record.testMode ? " · test inboxes only" : ""} · audit ${record.auditId.slice(0, 8)}${
                record.copyTo ? ` · office copy to ${record.copyTo}` : ""
              }`),
      });
    } catch {
      toast({ variant: "destructive", title: t("Hitilafu ya mtandao", "Network error"), description: t("Hakuna kitu kilichotumwa.", "Nothing was sent.") });
    } finally {
      setBusy(null);
    }
  };

  const totalDelivered = sent.reduce((sum, run) => sum + Number(run.delivered || 0), 0);
  const totalFailed = sent.reduce((sum, run) => sum + Number(run.failed || 0), 0);
  const permitted = (caps?.templates ?? []).filter((t) => t.allowed);
  // Guardians reachable today: the largest permitted audience, not a sum , 
  // the same guardian appears on several templates and would be counted twice.
  const reachable = permitted.reduce((max, t) => Math.max(max, Number(t.audienceSize || 0)), 0);

  return (
    <div className="space-y-8 pb-16 font-body">
      <header className="flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
        <div className="space-y-2">
          <div className="flex items-center gap-2 text-[12px] font-semibold text-muted-foreground">
            <MailCheck className="h-3.5 w-3.5 text-primary" />
            {t("Mawasiliano ya taasisi", "Institutional communications")} · {caps?.school ?? t("sajili ya shule", "school register")}
          </div>
          <h1 className="font-headline text-3xl font-semibold tracking-tight text-foreground sm:text-4xl">
            {t("Chumba cha barua", "Mail room")}
          </h1>
          <p className="max-w-2xl text-[14px] font-medium leading-relaxed text-muted-foreground">
            {t("Tuma ujumbe binafsi wa fedha kutoka maelezo yaliyorekodiwa ya wanafunzi. Violezo vya zamani vilivyo chini ni majaribio tu na haviwezi kutumwa, na chumba cha SMS kiko chini ya ukurasa huu.", "Send individual finance messages from recorded learner details. The older bulk templates below are sample previews only and cannot be sent, and the SMS room sits further down this page.")}
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
        {caps?.testMode?.enabled ? (
          <Badge
            variant="outline"
            className="h-7 rounded-full border-sky-500/30 bg-sky-500/10 px-3 text-[11px] font-semibold text-sky-700"
            title={caps.testMode.recipients.join(", ")}
          >
            {t("Hali ya majaribio", "Test mode")} · {caps.testMode.recipients.length} {t("sanduku", "inbox")}{caps.testMode.recipients.length === 1 ? "" : ""}
          </Badge>
        ) : null}
        <Badge
          variant="outline"
          className={
            caps && caps.provider !== "dry-run"
              ? "h-7 rounded-full border-emerald-500/30 bg-emerald-500/10 px-3 text-[11px] font-black uppercase tracking-widest text-emerald-600"
              : "h-7 rounded-full border-amber-500/30 bg-amber-500/10 px-3 text-[11px] font-black uppercase tracking-widest text-amber-600"
          }
        >
          {caps?.provider === "smtp"
            ? `SMTP live${caps.host ? ` · ${caps.host}` : ""}`
            : caps?.provider === "resend"
              ? t("Resend imeunganishwa", "Resend connected")
              : t("Majaribio", "Dry run")}
        </Badge>
        </div>
      </header>

      <SchoolAnnouncementsBoard />
      <GuardianEmail />
      <p className="text-sm text-muted-foreground">{t("Majibu chini hutumia data za mfano, si sajili halisi. Kutuma kwa wingi bado kumezimwa.", "Sample bulk previews below use example data, not the live register. Bulk sending remains disabled.")}</p>
      <div className="grid gap-4 grid-cols-2 lg:grid-cols-4">
        <StatCard index={0} label={t("Zilizofika katika kipindi hiki", "Delivered this session")} value={totalDelivered} icon={MailCheck} tone="emerald" sub={t("Majaribio ya kutuma katika kipindi hiki", "Sample bulk sends this session")} />
        <StatCard index={1} label={t("Zimeshindwa", "Failed")} value={totalFailed} icon={AlertTriangle} tone={totalFailed > 0 ? 'rose' : 'slate'} sub={totalFailed > 0 ? t('Angalia anwani kwenye sajili', 'Check the addresses on the register') : t('Hakuna zilizorudishwa', 'Nothing bounced')} />
        <StatCard index={2} label={t("Hadhi ya mfano", "Sample audience")} value={reachable} icon={Users} tone="primary" sub={t(`${permitted.length} kati ya ${caps?.templates?.length ?? 0} violezo vinatumika kwa wadhifa wako`, `${permitted.length} of ${caps?.templates?.length ?? 0} templates permitted for your role`)} />
        <StatCard index={3} label={t("Kwa kila bofya", "Per click")} value={caps?.limits?.maxPerSend ?? 0} icon={Send} tone="accent" sub={caps?.limits?.dailyRemaining !== undefined ? t(`${caps.limits.dailyRemaining} zimebaki leo`, `${caps.limits.dailyRemaining} left today`) : t('Kikomo cha kutuma', 'Provider send limit')} />
      </div>

      {sent.length > 0 ? (
        <ChartPanel title={t("Kila tume iliwasili wapi", "What each send reached")} hint={t("Zilizofika dhidi ya zilizojaribiwa, mpya kwanza.", "Delivered against attempted, most recent first.")} data-reveal>
          <DeliveryRuns runs={sent} />
        </ChartPanel>
      ) : null}

      <Card className="glass-panel border-border/60">
        <CardContent className="flex flex-col gap-3 p-5 sm:flex-row sm:items-center sm:justify-between">
          <div className="flex items-start gap-3">
            <span className="grid h-9 w-9 shrink-0 place-items-center rounded-xl bg-primary/10 text-primary">
              {caps && caps.provider !== "dry-run" ? (
                <CheckCircle2 className="h-4 w-4" />
              ) : (
                <AlertTriangle className="h-4 w-4" />
              )}
            </span>
            <div>
              <p className="text-[12px] font-semibold text-foreground">
                {t("Kutuma kama", "Sending as")} {caps?.from ?? "—"}
              </p>
              <p className="mt-1 max-w-xl text-[13px] font-medium leading-relaxed text-muted-foreground">
                {caps?.note ?? t("Inakagua mtoaji…", "Checking the provider…")}
              </p>
              {caps ? (
                <p className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-[11px] font-semibold text-muted-foreground">
                  <span>{t("Kikomo", "Max")} {caps.limits.maxPerSend} {t("kwa bofya", "per click")}</span>
                  {caps.limits.dailyRemaining !== undefined ? (
                    <span>
                      {caps.limits.dailyRemaining} {t("kati ya", "of")} {caps.limits.dailyLimit} {t("zimebaki leo", "left today")}
                    </span>
                  ) : null}
                  {caps.copyTo ? <span>{t("Nakala ya ofisini", "Office copy")} · {caps.copyTo}</span> : null}
                  {caps.replyTo ? <span>{t("Jibu kwa", "Reply-to")} · {caps.replyTo}</span> : null}
                </p>
              ) : null}
            </div>
          </div>
          <div className="flex flex-col items-start gap-2 sm:items-end">
            {caps?.provider === "smtp" ? (
              <Button
                variant="outline"
                size="sm"
                className="h-8 rounded-full px-3 text-[11px] font-semibold"
                onClick={() => void probe()}
                disabled={probing}
              >
                {probing ? <Loader2 className="mr-1.5 h-3 w-3 animate-spin" /> : <ShieldCheck className="mr-1.5 h-3 w-3" />}
                {t("Jaribu sanduku", "Test mailbox")}
              </Button>
            ) : null}
            <p className="text-[11px] font-semibold text-muted-foreground">
              {t("Umeingia kama", "Signed in as")} {caps?.roleLabel ?? t("mgeni", "guest")}
            </p>
          </div>
        </CardContent>
      </Card>

      {loading ? (
        <div className="flex items-center gap-2 text-[13px] font-semibold text-muted-foreground">
          <Loader2 className="h-3.5 w-3.5 animate-spin" /> {t("Inasoma sajili…", "Reading the register…")}
        </div>
      ) : (
        <div className="grid gap-4 lg:grid-cols-2">
          {(caps?.templates ?? []).map((template) => (
            <Card
              key={template.id}
              className={`glass-panel border-border/60 ${template.allowed ? "" : "opacity-70"}`}
            >
              <CardContent className="space-y-4 p-5">
                <div className="flex items-start justify-between gap-3">
                  <div>
                    <h2 className="text-[15px] font-semibold text-foreground">
                      {template.title}
                    </h2>
                    <p className="mt-1 text-[13px] font-medium leading-relaxed text-muted-foreground">
                      {t(AUDIENCE_LABEL_SW[template.audience] ?? template.audience, AUDIENCE_LABEL[template.audience] ?? template.audience)} ·{" "}
                      <AnimatedNumber value={template.audienceSize} className="text-foreground" /> {t("wapokeaji", "recipients")}
                      {template.sendable < template.audienceSize ? (
                        <span className="text-amber-600"> · <AnimatedNumber value={template.sendable} /> {t("kwa bofya", "per click")}</span>
                      ) : null}
                    </p>
                    <p className="mt-1 font-mono text-[12px] text-muted-foreground/80">
                      {template.sample ?? t("hakuna anwani zilizohifadhiwa", "no addresses on file")}
                    </p>
                  </div>
                  <Badge
                    variant="outline"
                    className="shrink-0 rounded-full border-border/70 text-[10px] font-semibold"
                  >
                    {template.allowed ? t("Ruhusiwa", "Permitted") : t("Imezuiwa", "Restricted")}
                  </Badge>
                </div>

                {!template.allowed && (
                  <p className="flex items-start gap-2 rounded-xl border border-border/60 bg-muted/30 px-3 py-2 text-[12px] font-medium leading-relaxed text-muted-foreground">
                    <ShieldCheck className="mt-0.5 h-3 w-3 shrink-0 text-primary" />
                    {template.reason} — {t("", "")}{template.roles.join(", ")}.
                  </p>
                )}

                <div className="flex flex-wrap gap-2">
                  <Button
                    size="sm"
                    variant="outline"
                    disabled={!template.allowed || busy !== null}
                    onClick={() => run(template, "preview")}
                    className="h-8 rounded-full text-[11px] font-semibold"
                  >
                    {busy === `${template.id}:preview` ? (
                      <Loader2 className="mr-1.5 h-3 w-3 animate-spin" />
                    ) : (
                      <Eye className="mr-1.5 h-3 w-3" />
                    )}
                    {t("Hakiki", "Preview")}
                  </Button>
                  <Button
                    size="sm"
                    disabled
                    onClick={() => run(template, "send")}
                    className="h-8 rounded-full colorful-gradient text-[11px] font-semibold text-white"
                  >
                    {busy === `${template.id}:send` ? (
                      <Loader2 className="mr-1.5 h-3 w-3 animate-spin" />
                    ) : (
                      <Send className="mr-1.5 h-3 w-3" />
                    )}
                    {t("Kutuma hakupatikani", "Sending unavailable")}
                  </Button>
                </div>
              </CardContent>
            </Card>
          ))}
        </div>
      )}

      {sent.length > 0 && (
        <section className="space-y-3">
          <h2 className="text-[12px] font-semibold text-muted-foreground">
            {t("Kipindi hiki", "This session")}
          </h2>
          <div className="space-y-2">
            {sent.map((record) => (
              <div
                key={record.auditId}
                className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-border/60 bg-card px-4 py-3"
              >
                <div>
                  <p className="text-[13px] font-semibold text-foreground">
                    {record.title}
                  </p>
                  <p className="mt-0.5 text-[12px] font-medium text-muted-foreground">
                    {t(AUDIENCE_LABEL_SW[record.audience] ?? record.audience, AUDIENCE_LABEL[record.audience] ?? record.audience)} · {record.attempted} {t("wapokeaji", "recipients")}
                    {record.failed > 0 ? t(` · ${record.failed} zimeshindwa`, ` · ${record.failed} failed`) : ""}
                  </p>
                </div>
                <div className="flex items-center gap-3">
                  <span className="font-mono text-[12px] text-muted-foreground">
                    {record.provider} · {record.auditId.slice(0, 8)}
                  </span>
                  <Badge
                    variant="outline"
                    className={
                      record.provider === "dry-run"
                        ? "rounded-full border-amber-500/30 bg-amber-500/10 text-[10px] font-black uppercase tracking-widest text-amber-600"
                        : "rounded-full border-emerald-500/30 bg-emerald-500/10 text-[10px] font-black uppercase tracking-widest text-emerald-600"
                    }
                  >
                    {record.provider === "dry-run" ? t("Imehaririwa", "Rendered") : t(`${record.delivered} zimetumwa`, `${record.delivered} sent`)}
                  </Badge>
                </div>
              </div>
            ))}
          </div>
        </section>
      )}

      <SmsRoom />

      {preview && (
        <div
          className="fixed inset-0 z-[120] flex items-center justify-center bg-foreground/50 p-4 backdrop-blur-sm"
          role="dialog"
          aria-modal="true"
          onClick={() => setPreview(null)}
        >
          <div
            className="flex max-h-[90vh] w-full max-w-3xl flex-col overflow-hidden rounded-3xl border border-border/60 bg-background shadow-2xl"
            onClick={(event) => event.stopPropagation()}
          >
            <div className="flex items-start justify-between gap-4 border-b border-border/60 px-5 py-4">
              <div>
                <p className="text-[12px] font-semibold text-muted-foreground">
                  {t("Hakiki", "Preview")} · {preview.recipients} {t("wapokeaji", "recipients")} · {t("kwa", "to")} {preview.to}
                </p>
                <p className="mt-1 text-[14px] font-semibold text-foreground">
                  {preview.subject}
                </p>
              </div>
              <button
                onClick={() => setPreview(null)}
                className="roundedfull grid h-8 w-8 place-items-center rounded-full border border-border/60 text-muted-foreground transition-colors hover:text-foreground"
                aria-label={t("Funga hakiki", "Close preview")}
              >
                <X className="h-4 w-4" />
              </button>
            </div>
            <iframe
              title={t("Hakiki ya barua pepe", "Email preview")}
              srcDoc={preview.html}
              className="h-[60vh] w-full bg-white"
              sandbox=""
            />
          </div>
        </div>
      )}
    </div>
  );
}
