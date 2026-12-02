/**
 * School announcements contract shared identically between the Next.js Web
 * Dashboard and the Shule Altra Flutter Mobile App under:
 *
 *   `schools/{schoolId}/announcements/{announcementId}`
 *
 * Strictly matches `validAnnouncement()` in `firestore.rules` (lines 650-674)
 * and `FirestoreSchoolRepository.publishAnnouncement` / `watchAnnouncements`
 * in `mobile/shule_altra/lib/data/firestore_school_repository.dart`.
 *
 * Allowed keys (`hasOnly`):
 *   - `title`        (string, 1..140)
 *   - `body`         (string, 1..1000)
 *   - `audience`     (string, 1..60)
 *   - `createdBy`    (string, 1..120)
 *   - `createdByUid` (string, == request.auth.uid)
 *   - `createdAt`    (serverTimestamp / request.time)
 */

export const ANNOUNCEMENT_AUDIENCES = [
  'All Guardians & Staff',
  'All Teachers & Staff',
  'Form 4 Parents',
  'Boarding & Hostel',
  'Finance & Bursar',
] as const;

export type AnnouncementAudience = (typeof ANNOUNCEMENT_AUDIENCES)[number] | string;

export interface AnnouncementRow {
  id: string;
  title: string;
  body: string;
  audience: string;
  createdBy: string;
  createdByUid: string;
  createdAt: Date | null;
}

export interface AnnouncementPayload<TTimestamp = unknown> {
  title: string;
  body: string;
  audience: string;
  createdBy: string;
  createdByUid: string;
  createdAt: TTimestamp;
}

const PUBLISH_ROLES = new Set([
  'SUPER_ADMIN',
  'ADMIN',
  'TEACHER',
  'BURSAR',
  'HOSTEL',
  'TRANSPORT',
  'CANTEEN',
]);

const DELETE_ROLES = new Set(['SUPER_ADMIN', 'ADMIN']);

const asText = (value: unknown, fallback = ''): string =>
  typeof value === 'string' && value.trim().length > 0 ? value.trim() : fallback;

const asDate = (value: unknown): Date | null => {
  if (value instanceof Date) return Number.isNaN(value.getTime()) ? null : value;
  if (typeof value === 'number') {
    const parsed = new Date(value);
    return Number.isNaN(parsed.getTime()) ? null : parsed;
  }
  if (typeof value === 'string') {
    const parsed = new Date(value);
    return Number.isNaN(parsed.getTime()) ? null : parsed;
  }
  if (value && typeof value === 'object' && 'toDate' in value) {
    const toDate = (value as { toDate?: unknown }).toDate;
    if (typeof toDate === 'function') {
      const parsed = (toDate as () => Date).call(value);
      return parsed instanceof Date && !Number.isNaN(parsed.getTime()) ? parsed : null;
    }
  }
  return null;
};

const clip = (raw: string, max: number): string => {
  const trimmed = raw.trim();
  return trimmed.length > max ? trimmed.slice(0, max) : trimmed;
};

export function canPublishAnnouncement(role: string | null | undefined): boolean {
  if (!role) return false;
  return PUBLISH_ROLES.has(role.trim().toUpperCase());
}

export function canDeleteAnnouncement(role: string | null | undefined): boolean {
  if (!role) return false;
  return DELETE_ROLES.has(role.trim().toUpperCase());
}

export function announcementFromDocument(
  id: string,
  data: Record<string, unknown> | undefined
): AnnouncementRow {
  const doc = data ?? {};
  return {
    id,
    title: asText(doc.title, 'School notice'),
    body: asText(doc.body, ''),
    audience: asText(doc.audience, 'All Guardians & Staff'),
    createdBy: asText(doc.createdBy, 'School Office'),
    createdByUid: asText(doc.createdByUid, ''),
    createdAt: asDate(doc.createdAt),
  };
}

/**
 * Produces a Firestore-rule-compliant document matching `validAnnouncement()`
 * with ONLY the 6 allowed keys (`hasOnly`).
 */
export function buildAnnouncementPayload<TTimestamp>(input: {
  title: string;
  body: string;
  audience: string;
  createdBy: string;
  createdByUid: string;
  createdAt: TTimestamp;
}): AnnouncementPayload<TTimestamp> {
  const title = clip(input.title, 140);
  const body = clip(input.body, 1000);
  const audience = clip(input.audience, 60) || 'All Guardians & Staff';
  const createdBy = clip(input.createdBy, 120) || 'School Office';
  const createdByUid = input.createdByUid.trim();

  if (!title) {
    throw new Error('Announcement title is required.');
  }
  if (!body) {
    throw new Error('Announcement message is required.');
  }
  if (!createdByUid) {
    throw new Error('Sign in is required to publish a school announcement.');
  }

  return {
    title,
    body,
    audience,
    createdBy,
    createdByUid,
    createdAt: input.createdAt,
  };
}

export function formatAnnouncementAge(date: Date | null, locale: 'en' | 'sw' = 'en'): string {
  if (!date) return locale === 'sw' ? 'Sasa hivi' : 'Just now';
  const diffMs = Math.max(0, Date.now() - date.getTime());
  const mins = Math.floor(diffMs / 60_000);
  if (mins < 1) return locale === 'sw' ? 'Sasa hivi' : 'Just now';
  if (mins < 60) return locale === 'sw' ? `Dak ${mins} zilizopita` : `${mins}m ago`;
  const hours = Math.floor(mins / 60);
  if (hours < 24) return locale === 'sw' ? `Saa ${hours} zilizopita` : `${hours}h ago`;
  const days = Math.floor(hours / 24);
  if (days < 7) return locale === 'sw' ? `Siku ${days} zilizopita` : `${days}d ago`;
  return date.toLocaleDateString(locale === 'sw' ? 'sw-TZ' : 'en-GB', {
    day: 'numeric',
    month: 'short',
  });
}
