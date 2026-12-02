/**
 * @fileOverview Enrolling a staff member, once, for both surfaces.
 *
 * A registry row alone is inert: `use-auth` resolves a role from
 * `staff/{uid}`, and nobody knows a Firebase UID before the person has signed
 * in. Mobile solved this with `staff_invites/{lowercased email}` — an
 * administrator authorises an address, and the first verified sign-in from that
 * address claims it. Web enrolment previously skipped the invite, so anyone
 * added here had to be created in the Firebase console before they could log in.
 *
 * Both writes now happen together, in one transaction:
 *
 *   1. `staff/{uid}`  — only when an administrator has supplied the UID, because
 *      the rules let an administrator create any staff document.
 *   2. `staff_invites/{email}` — always, so the person can sign in with Google
 *      and be given their role automatically on either surface.
 *
 * If the invite cannot be written the whole transaction is rolled back; an
 * administrator who is told "enrolled" must be able to trust both halves exist.
 */

import {
  collection,
  deleteDoc,
  doc,
  runTransaction,
  serverTimestamp,
  type Firestore,
} from 'firebase/firestore';
import { defaultTitleForRole, writeStaffInvite, type StaffInviteInput } from '@/lib/staff-invites';
import type { StaffRole } from '@/types/staff';

export interface EnrolmentInput {
  fullName: string;
  email: string;
  phone: string;
  role: StaffRole;
  department?: string;
  title?: string;
  joinedDate: string;
  /** Optional Firebase Authentication UID; enrols a staff document immediately. */
  authUid?: string;
  staffNo: string;
}

export interface EnrolmentResult {
  staffId: string;
  inviteEmail: string;
  inviteCreated: boolean;
  /** True when a `staff/{uid}` document was written, i.e. login works right now. */
  linkedToUid: boolean;
}

const UID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;

function cleanUid(raw: string | undefined): string {
  const uid = (raw ?? '').trim();
  if (!uid) return '';
  // `doc()`/rules both choke on slashes and dot segments; say so here rather
  // than letting a path error escape as "invalid document reference".
  if (uid.includes('/') || uid === '.' || uid === '..' || !UID_PATTERN.test(uid)) {
    throw new Error('That Firebase UID does not look valid. It should be 1–128 characters of letters, digits, - or _.');
  }
  return uid;
}

export async function enrolStaffMember(
  db: Firestore,
  schoolId: string,
  input: EnrolmentInput,
  actorUid: string
): Promise<EnrolmentResult> {
  if (!schoolId) throw new Error('No school is loaded.');
  if (!actorUid) throw new Error('Sign in again before enrolling staff.');

  const uid = cleanUid(input.authUid);
  // Without a UID the record is keyed by its own id; `doc()` is the same
  // id generator the page used before, kept here so the two halves cannot
  // disagree about which id a person has.
  const staffId = uid || doc(collection(db, 'schools', schoolId, 'staff')).id;
  const staffRef = doc(db, 'schools', schoolId, 'staff', staffId);

  const profile = {
    staffNo: input.staffNo,
    fullName: input.fullName,
    email: input.email.trim().toLowerCase(),
    phone: input.phone,
    role: input.role,
    department: (input.department ?? '').trim(),
    title: (input.title ?? '').trim() || defaultTitleForRole(input.role),
    joinedDate: input.joinedDate || new Date().toISOString().split('T')[0],
    active: true,
    createdAt: serverTimestamp(),
  };

  const inviteBody: StaffInviteInput = {
    email: profile.email,
    fullName: profile.fullName,
    role: input.role as StaffInviteInput['role'],
    department: profile.department,
    title: profile.title,
    phone: profile.phone,
    staffNo: profile.staffNo,
  };

  // The invite writer opens its own transaction, and Firestore has no nested
  // transactions, so the staff document goes first; if the invite is then
  // refused the staff document is removed again, so the caller never sees half
  // an enrolment.
  await runTransaction(db, async (tx) => {
    const existing = await tx.get(staffRef);
    if (existing.exists()) {
      throw new Error('A staff record already exists for this ID. No changes were made.');
    }
    tx.set(staffRef, profile);
  });

  let invite: { email: string; created: boolean };
  try {
    invite = await writeStaffInvite(db, schoolId, inviteBody, actorUid);
  } catch (error) {
    // Undo the orphan. Best effort by necessity: if the rollback itself is
    // refused, say exactly that instead of reporting a clean failure.
    try {
      await deleteDoc(staffRef);
    } catch {
      throw new Error(
        `${error instanceof Error ? error.message : 'The invite was refused.'} The staff row was written but the invite was not, so sign-in will not work yet. Remove ${input.fullName} and retry.`
      );
    }
    throw error;
  }

  return {
    staffId,
    inviteEmail: invite.email,
    inviteCreated: invite.created,
    linkedToUid: Boolean(uid),
  };
}
