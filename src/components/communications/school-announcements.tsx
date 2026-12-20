'use client';

import * as React from 'react';
import { addDoc, collection, deleteDoc, doc, limit, orderBy, query, serverTimestamp } from 'firebase/firestore';
import { BellRing, Loader2, Megaphone, Send, Smartphone, Trash2 } from 'lucide-react';

import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import { useCollection, useFirestore, useMemoFirebase } from '@/firebase';
import { useAuth } from '@/hooks/use-auth';
import { useToast } from '@/hooks/use-toast';
import {
  ANNOUNCEMENT_AUDIENCES,
  announcementFromDocument,
  buildAnnouncementPayload,
  canDeleteAnnouncement,
  canPublishAnnouncement,
  formatAnnouncementAge,
  type AnnouncementRow,
} from '@/lib/announcements';
import { recordAudit } from '@/lib/audit/record';
import { useDashboardLocale } from '@/lib/i18n/locale-context';

const SCHOOL_ID = 'school-001';

export function SchoolAnnouncementsBoard() {
  const db = useFirestore();
  const { user, role } = useAuth();
  const { toast } = useToast();
  const { locale } = useDashboardLocale();

  const [title, setTitle] = React.useState('');
  const [body, setBody] = React.useState('');
  const [audience, setAudience] = React.useState<string>(ANNOUNCEMENT_AUDIENCES[0]);
  const [publishing, setPublishing] = React.useState(false);
  const [deletingId, setDeletingId] = React.useState<string | null>(null);

  const announcementsQuery = useMemoFirebase(
    () =>
      query(
        collection(db, 'schools', SCHOOL_ID, 'announcements'),
        orderBy('createdAt', 'desc'),
        limit(30)
      ),
    [db]
  );
  const { data: rawRows, isLoading } = useCollection<Record<string, unknown>>(announcementsQuery);

  const items = React.useMemo<AnnouncementRow[]>(
    () =>
      (rawRows ?? []).map((row) =>
        announcementFromDocument(String((row as { id?: string }).id ?? ''), row)
      ),
    [rawRows]
  );

  const canPublish = canPublishAnnouncement(role);
  const canDelete = canDeleteAnnouncement(role);

  const handlePublish = async (event: React.FormEvent) => {
    event.preventDefault();
    if (!canPublish || !user) return;
    if (!title.trim() || !body.trim()) {
      toast({
        variant: 'destructive',
        title: locale === 'sw' ? 'Jaza kichwa na ujumbe' : 'Title and message are required',
      });
      return;
    }

    setPublishing(true);
    try {
      const actorName = user.displayName || user.email || (locale === 'sw' ? 'Msimamizi wa Shule' : 'School Admin');
      const payload = buildAnnouncementPayload({
        title,
        body,
        audience,
        createdBy: actorName,
        createdByUid: user.uid,
        createdAt: serverTimestamp(),
      });

      const ref = await addDoc(collection(db, 'schools', SCHOOL_ID, 'announcements'), payload);

      void recordAudit({
        action: 'create',
        path: `schools/${SCHOOL_ID}/announcements/${ref.id}`,
        label: payload.title,
        summary: `Broadcast "${payload.title}" to ${payload.audience}.`,
      });

      setTitle('');
      setBody('');
      toast({
        title:
          locale === 'sw'
            ? 'Tangazo limetumwa kwenye Web na Mobile App'
            : 'Announcement published to Web & Mobile App',
        description: `${payload.audience} · ${payload.title}`,
      });
    } catch (error) {
      toast({
        variant: 'destructive',
        title: locale === 'sw' ? 'Imeshindikana kutuma tangazo' : 'Could not publish announcement',
        description: error instanceof Error ? error.message : (locale === 'sw' ? 'Angalia ruhusa zako na ujaribu tena.' : 'Check your permissions and try again.'),
      });
    } finally {
      setPublishing(false);
    }
  };

  const handleDelete = async (item: AnnouncementRow) => {
    if (!canDelete) return;
    setDeletingId(item.id);
    try {
      await deleteDoc(doc(db, 'schools', SCHOOL_ID, 'announcements', item.id));
      void recordAudit({
        action: 'delete',
        path: `schools/${SCHOOL_ID}/announcements/${item.id}`,
        label: item.title,
        summary: `Removed announcement "${item.title}".`,
      });
      toast({
        title: locale === 'sw' ? 'Tangazo limefutwa' : 'Announcement removed',
        description: item.title,
      });
    } catch (error) {
      toast({
        variant: 'destructive',
        title: locale === 'sw' ? 'Imeshindikana kufuta tangazo' : 'Could not remove announcement',
        description: error instanceof Error ? error.message : (locale === 'sw' ? 'Wasimamizi pekee wanaona kufuta matangazo.' : 'Only administrators can delete notices.'),
      });
    } finally {
      setDeletingId(null);
    }
  };

  return (
    <section id="school-announcements" className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-2.5">
          <span className="grid h-9 w-9 place-items-center rounded-xl bg-primary/10 text-primary">
            <Megaphone className="h-4 w-4" />
          </span>
          <div>
            <h2 className="font-headline text-lg font-semibold tracking-tight text-foreground">
              {locale === 'sw'
                ? 'Matangazo ya Shule (Web & Mobile App)'
                : 'School announcements (Web & Mobile App)'}
            </h2>
            <p className="text-xs font-medium text-muted-foreground">
              {locale === 'sw'
                ? 'Tangazo lolote unalotuma hapa linaonekana papo hapo kwenye Kengele ya Web na Mobile App ya walimu/wazazi.'
                : 'Notices published here sync live to the Web notification bell and every signed-in Shule Altra mobile app.'}
            </p>
          </div>
        </div>
        <Badge
          variant="outline"
          className="h-7 gap-1.5 rounded-full border-primary/25 bg-primary/5 px-3 text-[11px] font-semibold text-primary"
        >
          <Smartphone className="h-3 w-3" />
          {locale === 'sw' ? 'Two-way live sync' : 'Two-way live sync'}
        </Badge>
      </div>

      <div className="grid gap-4 lg:grid-cols-12">
        <Card className="glass-panel border-border/60 lg:col-span-5">
          <CardContent className="p-5">
            <form onSubmit={handlePublish} className="space-y-3.5">
              <div className="flex items-center justify-between gap-2">
                <p className="text-xs font-semibold text-foreground">
                  {locale === 'sw' ? 'Tuma tangazo jipya' : 'Publish a live notice'}
                </p>
                <span className="text-[11px] font-medium text-muted-foreground tabular-nums">
                  {body.length}/1000
                </span>
              </div>

              <div className="space-y-1.5">
                <label
                  htmlFor="announcement-audience"
                  className="text-[11px] font-semibold text-muted-foreground"
                >
                  {locale === 'sw' ? 'Walengwa' : 'Audience'}
                </label>
                <select
                  id="announcement-audience"
                  value={audience}
                  onChange={(e) => setAudience(e.target.value)}
                  disabled={!canPublish || publishing}
                  className="flex h-10 w-full rounded-lg border border-input bg-background px-3 py-2 text-sm text-foreground ring-offset-background focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:cursor-not-allowed disabled:opacity-50"
                >
                  {ANNOUNCEMENT_AUDIENCES.map((option) => (
                    <option key={option} value={option}>
                      {option}
                    </option>
                  ))}
                </select>
              </div>

              <div className="space-y-1.5">
                <label
                  htmlFor="announcement-title"
                  className="text-[11px] font-semibold text-muted-foreground"
                >
                  {locale === 'sw' ? 'Kichwa cha tangazo' : 'Title'}
                </label>
                <Input
                  id="announcement-title"
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  maxLength={140}
                  disabled={!canPublish || publishing}
                  placeholder={
                    locale === 'sw'
                      ? 'Mf. Kikao cha Wazazi Form 4 — Ijumaa Saa 4'
                      : 'e.g. Form 4 Parent Briefing — Friday 10:00 AM'
                  }
                />
              </div>

              <div className="space-y-1.5">
                <label
                  htmlFor="announcement-body"
                  className="text-[11px] font-semibold text-muted-foreground"
                >
                  {locale === 'sw' ? 'Ujumbe kamili' : 'Message'}
                </label>
                <Textarea
                  id="announcement-body"
                  value={body}
                  onChange={(e) => setBody(e.target.value)}
                  maxLength={1000}
                  rows={4}
                  disabled={!canPublish || publishing}
                  placeholder={
                    locale === 'sw'
                      ? 'Andika taarifa fupi na yenye maelekezo kamili...'
                      : 'Write the announcement details that staff and mobile users should see...'
                  }
                />
              </div>

              <div className="flex items-center justify-between gap-3 pt-1">
                <p className="text-[11px] font-medium text-muted-foreground">
                  {canPublish
                    ? locale === 'sw'
                      ? 'Inatuma papo hapo kwenye App na Web.'
                      : 'Delivered instantly to mobile & web bell.'
                    : locale === 'sw'
                      ? 'Nafasi yako hairuhusu kutuma matangazo.'
                      : 'Your role has read-only notice access.'}
                </p>
                <Button
                  type="submit"
                  size="sm"
                  disabled={!canPublish || !user || publishing || !title.trim() || !body.trim()}
                  className="h-9 rounded-full px-4 text-xs font-semibold"
                >
                  {publishing ? (
                    <Loader2 className="mr-1.5 h-3.5 w-3.5 animate-spin" />
                  ) : (
                    <Send className="mr-1.5 h-3.5 w-3.5" />
                  )}
                  {locale === 'sw' ? 'Tuma tangazo' : 'Publish notice'}
                </Button>
              </div>
            </form>
          </CardContent>
        </Card>

        <Card className="glass-panel border-border/60 lg:col-span-7">
          <CardContent className="p-5">
            <div className="mb-3 flex items-center justify-between gap-2">
              <div className="flex items-center gap-2">
                <BellRing className="h-4 w-4 text-primary" />
                <p className="text-xs font-semibold text-foreground">
                  {locale === 'sw' ? 'Matangazo ya hivi karibuni' : 'Live notice feed'}
                </p>
              </div>
              <span className="text-xs font-medium text-muted-foreground tabular-nums">
                {items.length}
              </span>
            </div>

            {isLoading ? (
              <div className="flex items-center gap-2 py-8 text-xs font-medium text-muted-foreground">
                <Loader2 className="h-3.5 w-3.5 animate-spin" />
                {locale === 'sw' ? 'Inasoma matangazo...' : 'Loading live notices...'}
              </div>
            ) : items.length === 0 ? (
              <div className="rounded-xl border border-dashed border-border/70 bg-muted/20 px-4 py-8 text-center">
                <p className="text-xs font-semibold text-foreground">
                  {locale === 'sw' ? 'Bado hakuna tangazo lililotumwa' : 'No live announcements yet'}
                </p>
                <p className="mt-1 text-xs text-muted-foreground">
                  {locale === 'sw'
                    ? 'Tuma tangazo hapa au kwenye Shule Altra Mobile App — zote zitaonekana hapa papo hapo.'
                    : 'Publish a notice here or from the Shule Altra mobile app — both appear here instantly.'}
                </p>
              </div>
            ) : (
              <div className="max-h-[340px] divide-y divide-border/60 overflow-y-auto pr-1">
                {items.map((item) => (
                  <div key={item.id} className="flex items-start justify-between gap-3 py-3 first:pt-0 last:pb-0">
                    <div className="min-w-0 flex-1 space-y-1">
                      <div className="flex flex-wrap items-center gap-2">
                        <p className="text-sm font-semibold text-foreground">{item.title}</p>
                        <Badge
                          variant="outline"
                          className="rounded-full border-border/70 px-2 py-0 text-[10px] font-semibold text-muted-foreground"
                        >
                          {item.audience}
                        </Badge>
                      </div>
                      <p className="whitespace-pre-line text-xs leading-relaxed text-muted-foreground">
                        {item.body}
                      </p>
                      <p className="text-[11px] font-medium text-muted-foreground/80">
                        {item.createdBy} · {formatAnnouncementAge(item.createdAt, locale)}
                      </p>
                    </div>
                    {canDelete ? (
                      <Button
                        type="button"
                        variant="ghost"
                        size="icon"
                        aria-label={`Delete ${item.title}`}
                        disabled={deletingId === item.id}
                        onClick={() => void handleDelete(item)}
                        className="h-8 w-8 shrink-0 text-muted-foreground hover:text-destructive"
                      >
                        {deletingId === item.id ? (
                          <Loader2 className="h-3.5 w-3.5 animate-spin" />
                        ) : (
                          <Trash2 className="h-3.5 w-3.5" />
                        )}
                      </Button>
                    ) : null}
                  </div>
                ))}
              </div>
            )}
          </CardContent>
        </Card>
      </div>
    </section>
  );
}
