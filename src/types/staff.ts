import type { StaffDuty } from '@/lib/staff-duties';

// Roles `firestore.rules` will accept on a staff document. HOSTEL/TRANSPORT/
// CANTEEN exist on mobile (warden, driver, kitchen) and the rules already grant
// them narrow powers, so the shared type names them; STAFF_ACCESS_ROLES still
// limits which ones the role editor here is willing to change.
export type StaffRole =
  | 'ADMIN'
  | 'TEACHER'
  | 'ACCOUNTANT'
  | 'BURSAR'
  | 'VIEWER'
  | 'HOSTEL'
  | 'TRANSPORT'
  | 'CANTEEN';

export interface Staff {
  id: string;
  staffNo: string;
  fullName: string;
  email: string;
  phone: string;
  role: StaffRole;
  department?: string;
  /** Mobile shows this under the name in the hub; defaults to the role's title. */
  title?: string;
  /** Set when the record was created by claiming a staff_invites document. */
  claimedFromInvite?: boolean;
  duties?: StaffDuty[];
  classTeacherClasses?: string[];
  active: boolean;
  joinedDate: string;
  createdAt: any;
}
