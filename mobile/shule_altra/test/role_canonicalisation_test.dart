/// A role written as a job title must not cost the person their access.
///
/// Roles reach the app from two surfaces. Web's staff form and seed write the
/// canonical words, but an administrator can also type what the person is
/// called — "Administrator", "Managing Director", "Head Master", "Warden" — and
/// that string lands in `staff/{uid}.role`. Until this was normalised, such a
/// string fell through `RoleAccess.forRole`'s switch to the least privileged
/// case, so an ADMIN typed as "Administrator" lost academics and the timetable.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/data/demo_school_store.dart';

void main() {
  test('canonical words pass through unchanged', () {
    for (final role in <String>[
      'ADMIN',
      'TEACHER',
      'ACCOUNTANT',
      'BURSAR',
      'VIEWER',
      'HOSTEL',
      'TRANSPORT',
      'CANTEEN',
    ]) {
      expect(RoleAccess.canonicalRole(role), role);
      // Case and stray whitespace are not meaning.
      expect(RoleAccess.canonicalRole('  ${role.toLowerCase()} '), role);
    }
  });

  test('job titles resolve to the access they describe', () {
    const titles = <String, String>{
      'Administrator': 'ADMIN',
      'Managing Director': 'ADMIN',
      'Head Master': 'ADMIN',
      'Principal': 'ADMIN',
      'School Proprietor': 'ADMIN',
      'Install Owner': 'SUPER_ADMIN',
      'Bursar': 'BURSAR',
      'Accounts Officer': 'BURSAR',
      'Senior Teacher': 'TEACHER',
      'Academic Master': 'TEACHER',
      'Mwalimu wa Hisabati': 'TEACHER',
      'Hostel Warden': 'HOSTEL',
      'Matron': 'HOSTEL',
      'Transport Officer': 'TRANSPORT',
      'Canteen Officer': 'CANTEEN',
    };
    titles.forEach((title, expected) {
      expect(RoleAccess.canonicalRole(title), expected, reason: title);
    });
  });

  test('an ADMIN title really receives the academic access it implies', () {
    // The regression that mattered: this used to be false.
    expect(RoleAccess.forRole('Administrator').canViewAcademics, isTrue);
    expect(RoleAccess.forRole('Head Master').canManageStaff, isTrue);
    expect(RoleAccess.forRole('ADMIN').canViewAcademics, isTrue);
  });

  test('an unrecognised word stays least privilege, never guessed upward', () {
    expect(RoleAccess.canonicalRole(''), 'VIEWER');
    expect(RoleAccess.canonicalRole('   '), 'VIEWER');
    expect(RoleAccess.canonicalRole('Visiting Parent'), 'VIEWER');
    expect(RoleAccess.forRole('Visiting Parent').canViewFinance, isFalse);
  });
}
