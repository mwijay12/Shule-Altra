"use client";

/**
 * @fileOverview The SMS room — the mail room's sibling channel.
 *
 * Same discipline as the mail room above it: the page never holds a list of
 * numbers. It asks the server what this role may send and to how many
 * guardians, previews the exact text that would leave the phone, and only
 * then lets a human confirm. Recipients, quotas and policy are resolved in
 * /api/notifications/sms.
 *
 * The status card always shows what the channel will actually do — a dry
 * run says so in plain words at the moment of confirmation, because a
 * school that believes messages went out when they did not is worse than a
 * school with no channel at all.
 */

import * as React from "react";
import {
  AlertTriangle,
  CheckCircle2,
  Eye,
  Loader2,
  MessageSquare,
  Send,
  ShieldCheck,
  Smartphone,
  X,
} from "lucide-react";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";
import { AnimatedNumber } from "@/components/ui/animated-number";
import { StatCard } from "@/components/admin/stat-card";
import { useToast } from "@/hooks/use-toast";
import { useT } from "@/lib/i18n/locale-context";

type SmsTemplate = {
  id: string;
  title: string;
  audience: string;
  audienceSize: number;
  /** how many would really go today, once the day's budget applies */
  sendable: number;
  sample: string | null;
  allowed: boolean;
  reason: string;
  roles: string[];
};

type SmsCapabilities = {
  provider: "dry-run" | "android-gateway" | "beem";
  endpoint: string | null;
  note: string;
  limits: { maxPerSend: number; dailyLimit: number; dailyRemaining: number };
  testMode: { enabled: boolean; recipients: string[] };
  role: string | null;
  roleLabel: string | null;
  templates: SmsTemplate[];
};

type SmsPreview = {
  template: string;
  title: string;
  recipients: number;
  sendable: number;
  text: string;
  segments: number;
  to: string;
  provider: string;
  note: string;
};

type SmsSent = {
  auditId: string;
  title: string;
  audience: string;
  attempted: number;
  accepted: number;
  failed: number;
  provider: string;
  note: string;
  error?: string;
  testMode?: string[] | null;
};

const AUDIENCE_LABEL: Record<string, string> = {
  "fee-defaulters": "Guardians with an open balance",
  "absent-today": "Guardians of learners absent today",
  "term-results": "Guardians of learners with results",
};

const AUDIENCE_LABEL_SW: Record<string, string> = {
  "fee-defaulters": "Walezi wenye salio la kulipwa",
  "absent-today": "Walezi wa wanafunzi wasiohudhuria leo",
  "term-results": "Walezi wa wanafunzi wenye matokeo",
};

export function SmsRoom() {
  const { toast } = useToast();
  const t = useT();
  const [caps, setCaps] = React.useState<SmsCapabilities | null>(null);
  const [loading, setLoading] = React.useState(true);
  const [busy, setBusy] = React.useState<string | null>(null);
  const [preview, setPreview] = React.useState<(SmsPreview & { confirm: boolean }) | null>(null);
  const [sent, setSent] = React.useState<SmsSent[]>([]);

  const load = React.useCallback(async () => {
    try {
      const response = await fetch("/api/notifications/sms", { cache: "no-store" });
      const body = (await response.json()) as SmsCapabilities;
      setCaps(body);
    } catch {
      toast({ variant: "destructive", title: t("Haiwezekani kusoma chumba cha SMS", "Could not read the SMS room") });
    } finally {
      setLoading(false);
    }
  }, [toast, t]);

  React.useEffect(() => {
    void load();
  }, [load]);

  const open = async (template: SmsTemplate, confirm: boolean) => {
    setBusy(`${template.id}:preview`);
    try {
      const response = await fetch("/api/notifications/sms", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ template: template.id, mode: "preview" }),
      });
      const body = await response.json();
      if (!response.ok) {
        toast({
          variant: "destructive",
          title: t("Imekataliwa", "Refused"),
          description: body?.error ?? t("Chumba cha SMS kimekataa.", "The SMS room said no."),
        });
        return;
      }
      setPreview({ ...(body as SmsPreview), confirm });
    } catch {
      toast({ variant: "destructive", title: t("Hitilafu ya mtandao", "Network error"), description: t("Hakuna kilichohakikiwa.", "Nothing was previewed.") });
    } finally {
      setBusy(null);
    }
  };

  const confirmSend = async () => {
    if (!preview) return;
    setBusy(`${preview.template}:send`);
    try {
      const response = await fetch("/api/notifications/sms", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ template: preview.template, mode: "send" }),
      });
      const body = await response.json();
      if (!response.ok) {
        toast({
          variant: "destructive",
          title: t("Imekataliwa", "Refused"),
          description: body?.error ?? t("Chumba cha SMS kimekataa.", "The SMS room said no."),
        });
        return;
      }
      const record = body as SmsSent;
      setSent((previous) => [record, ...previous].slice(0, 6));
      setPreview(null);
      void load();
      const where =
        record.provider === "android-gateway"
          ? t("gateway ya simu", "phone gateway")
          : record.provider === "beem"
            ? "Beem"
            : t("majaribio", "dry run");
      toast({
        variant: record.failed > 0 || record.error ? "destructive" : "default",
        title:
          record.provider === "dry-run"
            ? t(`Ujumbe ${record.attempted} umehaririwa (majaribio)`, `${record.attempted} rendered (dry run)`)
            : record.failed > 0
              ? t(`Ujumbe ${record.accepted} kati ya ${record.attempted} umepokelewa · ${record.failed} umeshindwa`, `${record.accepted} of ${record.attempted} accepted · ${record.failed} failed`)
              : t(`Ujumbe ${record.accepted} kati ya ${record.attempted} umepokelewa`, `${record.accepted} of ${record.attempted} accepted`),
        description:
          record.provider === "dry-run"
            ? t("Ongeza SMS_GATEWAY_URL (simu ya ofisini) au BEEM_API_KEY ili kutuma halisi.", "Add SMS_GATEWAY_URL (an office phone) or BEEM_API_KEY to deliver for real.")
            : record.error ??
              t(`${where}${record.testMode ? " · nambari za majaribio tu" : ""} · ukaguzi ${record.auditId.slice(0, 8)}`, `${where}${record.testMode ? " · test numbers only" : ""} · audit ${record.auditId.slice(0, 8)}`),
      });
    } catch {
      toast({ variant: "destructive", title: t("Hitilafu ya mtandao", "Network error"), description: t("Hakuna kilichotoka nje.", "Nothing left the school.") });
    } finally {
      setBusy(null);
    }
  };

  const totalAccepted = sent.reduce((sum, run) => sum + Number(run.accepted || 0), 0);
  const totalFailed = sent.reduce((sum, run) => sum + Number(run.failed || 0), 0);
  const permitted = (caps?.templates ?? []).filter((entry) => entry.allowed);
  // The largest permitted audience, not a sum: one guardian appears on
  // several templates and would be counted twice.
  const reachable = permitted.reduce((max, entry) => Math.max(max, Number(entry.audienceSize || 0)), 0);

  return (
    <section className="space-y-6 border-t border-border/60 pt-8" aria-label={t("Chumba cha SMS", "SMS room")}>
      <header className="flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
        <div className="space-y-2">
          <div className="flex items-center gap-2 text-[12px] font-semibold text-muted-foreground">
            <Smartphone className="h-3.5 w-3.5 text-primary" />
            {t("Arifa za walezi", "Guardian notifications")}
          </div>
          <h2 className="font-headline text-2xl font-semibold tracking-tight text-foreground sm:text-3xl">
            {t("Chumba cha SMS", "SMS room")}
          </h2>
          <p className="max-w-2xl text-[14px] font-medium leading-relaxed text-muted-foreground">
            {t("Ujumbe mfupi kwa walezi kwenye simu zao — kutokuwepo, ada, malipo na ripoti. Nambari hujengwa kwenye sajili kila mara, na hakuna kinachotoka nje bila kuhakiikiwa kwanza.", "Short messages to guardians on their phones — absence, fees, receipts and report cards. Numbers are recomputed from the register every time, and nothing leaves without a preview first.")}
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          {caps?.testMode?.enabled ? (
            <Badge
              variant="outline"
              className="h-7 rounded-full border-sky-500/30 bg-sky-500/10 px-3 text-[11px] font-semibold text-sky-700"
              title={caps.testMode.recipients.join(", ")}
            >
              {t("Hali ya majaribio", "Test mode")} · {caps.testMode.recipients.length} {t("nambari", "numbers")}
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
            {caps?.provider === "android-gateway"
              ? t("Gateway ya simu hai", "Phone gateway live")
              : caps?.provider === "beem"
                ? t("Beem imeunganishwa", "Beem connected")
                : t("Majaribio", "Dry run")}
          </Badge>
        </div>
      </header>

      <div className="grid gap-4 grid-cols-2 lg:grid-cols-4">
        <StatCard index={0} label={t("Yamepokelewa katika kipindi hiki", "Accepted this session")} value={totalAccepted} icon={CheckCircle2} tone="emerald" sub={t("Kupokelewa na mtoa huduma", "Taken by the provider")} />
        <StatCard index={1} label={t("Yameshindwa", "Failed")} value={totalFailed} icon={AlertTriangle} tone={totalFailed > 0 ? "rose" : "slate"} sub={totalFailed > 0 ? t("Angalia muundo wa chini", "Check the log below") : t("Hakuna yaliyokataliwa", "Nothing refused")} />
        <StatCard index={2} label={t("Walezi wenye uwezo", "Guardians reachable")} value={reachable} icon={MessageSquare} tone="primary" sub={t(`${permitted.length} kati ya ${caps?.templates?.length ?? 0} violezo vinatumika kwa wadhifa wako`, `${permitted.length} of ${caps?.templates?.length ?? 0} templates permitted for your role`)} />
        <StatCard index={3} label={t("Bajeti iliyobaki", "Budget left")} value={caps?.limits?.dailyRemaining ?? 0} icon={Send} tone="accent" sub={caps ? t(`${caps.limits.dailyLimit} kwa siku · reset saa 12 za Dar`, `${caps.limits.dailyLimit} per day · resets midnight Dar es Salaam`) : t("Inakagua bajeti…", "Checking the budget…")} />
      </div>

      <Card className="glass-panel border-border/60">
        <CardContent className="flex flex-col gap-3 p-5 sm:flex-row sm:items-center sm:justify-between">
          <div className="flex items-start gap-3">
            <span className="grid h-9 w-9 shrink-0 place-items-center rounded-xl bg-primary/10 text-primary">
              {caps && caps.provider !== "dry-run" ? <CheckCircle2 className="h-4 w-4" /> : <AlertTriangle className="h-4 w-4" />}
            </span>
            <div>
              <p className="text-[12px] font-semibold text-foreground">
                {t("Kutuma kupitia", "Sending through")}{" "}
                {caps?.provider === "android-gateway"
                  ? t("simu ya ofisini", "the office phone")
                  : caps?.provider === "beem"
                    ? "Beem"
                    : t("majaribio (hakuna kitu kinachotoka)", "a dry run (nothing leaves)")}
                {caps?.endpoint ? <span className="font-mono text-muted-foreground"> · {caps.endpoint}</span> : null}
              </p>
              <p className="mt-1 max-w-xl text-[13px] font-medium leading-relaxed text-muted-foreground">
                {caps?.note ?? t("Inakagua mtoa huduma…", "Checking the provider…")}
              </p>
              {caps ? (
                <p className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-[11px] font-semibold text-muted-foreground">
                  <span>{t("Kikomo", "Max")} {caps.limits.maxPerSend} {t("kwa bofya", "per click")}</span>
                  <span>
                    {caps.limits.dailyRemaining} {t("kati ya", "of")} {caps.limits.dailyLimit} {t("zimebaki leo", "left today")}
                  </span>
                  {caps.roleLabel ? <span>{t("Umeingia kama", "Signed in as")} {caps.roleLabel}</span> : null}
                </p>
              ) : null}
            </div>
          </div>
          <Button
            variant="outline"
            size="sm"
            className="h-8 rounded-full px-3 text-[11px] font-semibold"
            onClick={() => void load()}
            disabled={loading}
          >
            {loading ? <Loader2 className="mr-1.5 h-3 w-3 animate-spin" /> : <ShieldCheck className="mr-1.5 h-3 w-3" />}
            {t("Sasisha", "Refresh")}
          </Button>
        </CardContent>
      </Card>

      {loading ? (
        <div className="flex items-center gap-2 text-[13px] font-semibold text-muted-foreground">
          <Loader2 className="h-3.5 w-3.5 animate-spin" /> {t("Inasoma sajili…", "Reading the register…")}
        </div>
      ) : (
        <div className="grid gap-4 lg:grid-cols-2">
          {(caps?.templates ?? []).map((template) => (
            <Card key={template.id} className={`glass-panel border-border/60 ${template.allowed ? "" : "opacity-70"}`}>
              <CardContent className="space-y-4 p-5">
                <div className="flex items-start justify-between gap-3">
                  <div>
                    <h3 className="text-[15px] font-semibold text-foreground">{template.title}</h3>
                    <p className="mt-1 text-[13px] font-medium leading-relaxed text-muted-foreground">
                      {t(AUDIENCE_LABEL_SW[template.audience] ?? template.audience, AUDIENCE_LABEL[template.audience] ?? template.audience)} ·{" "}
                      <AnimatedNumber value={template.audienceSize} className="text-foreground" /> {t("walezi", "guardians")}
                      {template.sendable < template.audienceSize ? (
                        <span className="text-amber-600"> · <AnimatedNumber value={template.sendable} /> {t("kwa siku", "per day")}</span>
                      ) : null}
                    </p>
                    <p className="mt-1 font-mono text-[12px] text-muted-foreground/80">
                      {template.sample ?? t("hakuna nambari zilizohifadhiwa", "no numbers on file")}
                    </p>
                  </div>
                  <Badge variant="outline" className="shrink-0 rounded-full border-border/70 text-[10px] font-semibold">
                    {template.allowed ? t("Ruhusiwa", "Permitted") : t("Imezuiwa", "Restricted")}
                  </Badge>
                </div>

                {!template.allowed && (
                  <p className="flex items-start gap-2 rounded-xl border border-border/60 bg-muted/30 px-3 py-2 text-[12px] font-medium leading-relaxed text-muted-foreground">
                    <ShieldCheck className="mt-0.5 h-3 w-3 shrink-0 text-primary" />
                    {template.reason} — {template.roles.join(", ")}.
                  </p>
                )}

                <div className="flex flex-wrap gap-2">
                  <Button
                    size="sm"
                    variant="outline"
                    disabled={!template.allowed || busy !== null}
                    onClick={() => void open(template, false)}
                    className="h-8 rounded-full text-[11px] font-semibold"
                  >
                    {busy === `${template.id}:preview` ? <Loader2 className="mr-1.5 h-3 w-3 animate-spin" /> : <Eye className="mr-1.5 h-3 w-3" />}
                    {t("Hakiki", "Preview")}
                  </Button>
                  <Button
                    size="sm"
                    disabled={!template.allowed || busy !== null}
                    onClick={() => void open(template, true)}
                    className="h-8 rounded-full colorful-gradient text-[11px] font-semibold text-white"
                  >
                    {busy === `${template.id}:send` ? <Loader2 className="mr-1.5 h-3 w-3 animate-spin" /> : <Send className="mr-1.5 h-3 w-3" />}
                    {t("Tuma", "Send")}
                  </Button>
                </div>
              </CardContent>
            </Card>
          ))}
        </div>
      )}

      {sent.length > 0 && (
        <section className="space-y-3">
          <h3 className="text-[12px] font-semibold text-muted-foreground">{t("Kipindi hiki", "This session")}</h3>
          <div className="space-y-2">
            {sent.map((record) => (
              <div key={record.auditId} className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-border/60 bg-card px-4 py-3">
                <div>
                  <p className="text-[13px] font-semibold text-foreground">{record.title}</p>
                  <p className="mt-0.5 text-[12px] font-medium text-muted-foreground">
                    {t(AUDIENCE_LABEL_SW[record.audience] ?? record.audience, AUDIENCE_LABEL[record.audience] ?? record.audience)} · {record.attempted} {t("ujumbe", "messages")}
                    {record.failed > 0 ? t(` · ${record.failed} umeshindwa`, ` · ${record.failed} failed`) : ""}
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
                    {record.provider === "dry-run"
                      ? t("Imehaririwa", "Rendered")
                      : t(`${record.accepted} yamepokelewa`, `${record.accepted} accepted`)}
                  </Badge>
                </div>
              </div>
            ))}
          </div>
        </section>
      )}

      {preview && (
        <div
          className="fixed inset-0 z-[120] flex items-center justify-center bg-foreground/50 p-4 backdrop-blur-sm"
          role="dialog"
          aria-modal="true"
          onClick={() => setPreview(null)}
        >
          <div
            className="flex max-h-[90vh] w-full max-w-2xl flex-col overflow-hidden rounded-3xl border border-border/60 bg-background shadow-2xl"
            onClick={(event) => event.stopPropagation()}
          >
            <div className="flex items-start justify-between gap-4 border-b border-border/60 px-5 py-4">
              <div>
                <p className="text-[12px] font-semibold text-muted-foreground">
                  {t("Hakiki", "Preview")} · {preview.recipients} {t("walezi", "guardians")} · {t("kwa", "to")} {preview.to} ·{" "}
                  {t(`segu ${preview.segments}`, `${preview.segments} segment${preview.segments === 1 ? "" : "s"}`)}
                </p>
                <p className="mt-1 text-[14px] font-semibold text-foreground">{preview.title}</p>
              </div>
              <button
                onClick={() => setPreview(null)}
                className="grid h-8 w-8 place-items-center rounded-full border border-border/60 text-muted-foreground transition-colors hover:text-foreground"
                aria-label={t("Funga hakiki", "Close preview")}
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="flex-1 overflow-y-auto px-5 py-4">
              <pre className="whitespace-pre-wrap rounded-2xl border border-border/60 bg-muted/40 px-4 py-4 font-mono text-[13px] leading-relaxed text-foreground">
                {preview.text}
              </pre>
              <p className="mt-3 flex items-start gap-2 text-[12px] font-medium leading-relaxed text-muted-foreground">
                {preview.provider === "dry-run" ? (
                  <AlertTriangle className="mt-0.5 h-3.5 w-3.5 shrink-0 text-amber-600" />
                ) : (
                  <CheckCircle2 className="mt-0.5 h-3.5 w-3.5 shrink-0 text-emerald-600" />
                )}
                {preview.note}
              </p>
            </div>

            <div className="flex items-center justify-end gap-2 border-t border-border/60 px-5 py-4">
              <Button variant="outline" size="sm" className="h-9 rounded-full px-4 text-[12px] font-semibold" onClick={() => setPreview(null)}>
                {t("Funga", "Close")}
              </Button>
              {preview.confirm ? (
                <Button
                  size="sm"
                  disabled={busy !== null}
                  onClick={() => void confirmSend()}
                  className="h-9 rounded-full colorful-gradient px-4 text-[12px] font-semibold text-white"
                >
                  {busy === `${preview.template}:send` ? <Loader2 className="mr-1.5 h-3.5 w-3.5 animate-spin" /> : <Send className="mr-1.5 h-3.5 w-3.5" />}
                  {t("Thibitisha kutuma", "Confirm send")}
                </Button>
              ) : null}
            </div>
          </div>
        </div>
      )}
    </section>
  );
}
