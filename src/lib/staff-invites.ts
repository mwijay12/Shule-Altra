/**
 * @fileOverview The pre-authorised door into a school: `staff_invites/{email}`.
 *
 * Mobile (v0.8.0) lets an administrator invite a colleague by address; when
 * that person signs in with Google, `_tryClaimStaffInvite` reads the invite and
 * creates `staff/{uid}` for them. Web used to enrol people without writing the
 * invite, so a teacher added on web could only sign in if an administrator
 * happened to know their Firebase UID — which nobody does. Enrolling here now
 * writes the same document mobile writes, so both surfaces hand out access the
 * same way.
 *
 * The shape below is not a suggestion: `validStaffInvite` in firestore.rules
 * requires exactly these keys, an all-lowercase address, `invitedByUid` equal to
 * the caller, and server timestamps on create. `describeInviteProblem` restates
 * the rule's own checks so the dialog can say what is wrong instead of surfacing
 * a bare `permission-denied`.
 */

import { doc, runTransaction, serverTimestamp, type Firestore } from 'firebase/firestore';

/** Roles `isAssignableStaffRole` accepts. SUPER_ADMIN is deliberately absent. */
export const INVITABLE_ROLES = [
  'VIEWER',
  'TEACHER',
  'ACCOUNTANT',
  'BURSAR',
  'HOSTEL',
  'TRANSPORT',
  'CANTEEN',
  'ADMIN',
] as const;

export type InvitableRole = (typeof INVITABLE_ROLES)[number];

export interface StaffInviteInput {
  email: string;
  fullName: string;
  role: InvitableRole;
  department?: string;
  title?: string;
  phone?: string;
  staffNo?: string;
  notes?: string;
}

const ROLE_TITLES: Record<string, string> = {
  ADMIN: 'Administrator',
  TEACHER: 'Teacher',
  ACCOUNTANT: 'Accountant',
  BURSAR: 'Bursar',
  VIEWER: 'Viewer',
  HOSTEL: 'Warden',
  TRANSPORT: 'Transport Officer',
  CANTEEN: 'Canteen Officer',
};

export function defaultTitleForRole(role: string): string {
  return ROLE_TITLES[role] ?? 'Staff';
}

/**
 * Same expression as `isValidEmail` in firestore.rules. Deliberately stricter
 * than the browser's `type="email"`: the rule rejects doubled dots and needs a
 * two-letter-plus TLD, and an address that fails here fails the write.
 */
export function isValidInviteEmail(email: string): boolean {
  if (typeof email !== 'string') return false;
  if (email.length < 3 || email.length > 254) return false;
  if (/\.\..*/.test(email)) return false;
  return /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/.test(email);
}

/** The document body, exactly as `validStaffInvite` expects it. */
export function buildStaffInvite(input: StaffInviteInput, invitedByUid: string) {
  const email = input.email.trim().toLowerCase();
  // Rules allow empty department/title (only a length cap), but an empty title
  // would render as a blank chip on mobile, so fall back to the role's name.
  // 'General' rather than '': mobile prints the department under the name, and
  // an empty string there reads as a missing record.
  const department = (input.department ?? '').trim() || 'General';
  const title = (input.title ?? '').trim() || defaultTitleForRole(input.role);
  const phone = (input.phone ?? '').trim();
  const staffNo = (input.staffNo ?? '').trim();
  const notes = (input.notes ?? '').trim();

  return {
    email,
    fullName: input.fullName.trim(),
    role: input.role,
    department,
    title,
    active: true,
    invitedByUid,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...(phone ? { phone } : {}),
    ...(staffNo ? { staffNo } : {}),
    ...(notes ? { notes } : {}),
  };
}

/**
 * Why this invite would be refused, in the words an administrator can act on.
 * Returns null when the document satisfies every local restatement of the rule.
 */
export function describeInviteProblem(input: StaffInviteInput): string | null {
  const email = input.email.trim().toLowerCase();
  if (!isValidInviteEmail(email)) {
    return 'That address will be rejected. Use a single @ with a real domain, e.g. neema@shule.sc.tz.';
  }
  if (email !== input.email.trim()) {
    // Not a failure — we lowercase before writing — but worth saying out loud
    // because the document ID is the lowercased address.
    return null;
  }
  const fullName = input.fullName.trim();
  if (fullName.length < 1) return 'The full name is required — mobile shows it on the claim card.';
  if (fullName.length > 120) return 'The full name must be 120 characters or fewer.';
  if (!INVITABLE_ROLES.includes(input.role)) return 'That role cannot be assigned through an invite.';
  if ((input.department ?? '').trim().length > 120) return 'The department must be 120 characters or fewer.';
  if ((input.title ?? '').trim().length > 120) return 'The title must be 120 characters or fewer.';
  if ((input.phone ?? '').trim().length > 40) return 'The phone number must be 40 characters or fewer.';
  if ((input.staffNo ?? '').trim().length > 40) return 'The staff number must be 40 characters or fewer.';
  if ((input.notes ?? '').trim().length > 500) return 'Notes must be 500 characters or fewer.';
  return null;
}

/**
 * Writes the invite in a transaction so a re-enrolment cannot silently
 * overwrite the record of who authorised the original one.
 */
export async function writeStaffInvite(
  db: Firestore,
  schoolId: string,
  input: StaffInviteInput,
  invitedByUid: string
): Promise<{ email: string; created: boolean }> {
  if (!schoolId) throw new Error('No school is loaded, so no invite could be written.');
  if (!invitedByUid) throw new Error('Sign in again — the invite records who authorised it.');

  const problem = describeInviteProblem(input);
  if (problem) throw new Error(problem);

  const body = buildStaffInvite(input, invitedByUid);
  const ref = doc(db, 'schools', schoolId, 'staff_invites', body.email);

  return runTransaction(db, async (tx) => {
    const existing = await tx.get(ref);
    // An existing invite keeps its original author and creation time; the rule
    // pins both, so only the mutable fields are refreshed.
    if (existing.exists()) {
      tx.update(ref, {
        fullName: body.fullName,
        role: body.role,
        department: body.department,
        title: body.title,
        active: true,
        updatedAt: serverTimestamp(),
        updatedByUid: invitedByUid,
      });
      return { email: body.email, created: false };
    }
    tx.set(ref, body);
    return { email: body.email, created: true };
  });
}
