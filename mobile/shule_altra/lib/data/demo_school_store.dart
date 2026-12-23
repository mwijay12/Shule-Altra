/// Single-school Shule Altra workspace & EXACT website-parity dataset engine.
///
/// Ports the exact `mulberry32(20260406)` deterministic generator from the web
/// dashboard (`src/lib/demo/seed-data.ts`) so the Flutter app shows the EXACT
/// same 150 O-Level students (`ALT-2026-001` – `ALT-2026-150`), exact fee
/// balances (`TZS 20,247,000` outstanding, `101` boarders, `96.7%` presence),
/// exact top-6 follow-up queue (`FARAJA MUSSA SHAYO · ALT-2026-107`, etc.),
/// 140 ClickPesa/Accounts office ledger entries (`CP-2026-...`), 16 staff,
/// 5 hostel wings, 5 transport routes, 18 inventory assets, canteen POS,
/// petty cash expenses, NECTA O-Level grades, and live audit trail.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../design/widgets.dart';
import '../services/device_services.dart';
import '../services/n8n_ai_service.dart';
import 'demo_account.g.dart';
import 'demo_credentials.dart';
import 'learner.dart';
import 'sample_timetable.dart';
import 'school_level.dart';
import 'school_repository.dart';

enum SyncStatus { demo, synced, syncing, offline, error }

/// One way this school is paid: a Lipa Namba, a bank account, a wallet, or a
/// ClickPesa merchant.
///
/// Parsed by [parsePaymentChannels] from `config/identity.paymentChannels`, the
/// same array the web fee statement prints. The two platforms cannot share code,
/// so both implement these rules and both are tested against the same fixture
/// (`scripts/demo-smoke/payment-channels.ts` and
/// `test/payment_channels_test.dart`): a row is printed only when it is payable
/// *and* names its holder, because a wrong account number on a statement is
/// worse than a missing one — a parent will pay into it.
@immutable
class PaymentChannel {
  const PaymentChannel({
    required this.kind,
    required this.label,
    required this.number,
    required this.accountName,
    this.merchantId = '',
  });

  final String kind;
  final String label;
  final String number;
  final String accountName;
  final String merchantId;

  /// "[Lipa Namba] 5512345 · SHULE ALTRA", the line a PDF prints.
  String get printable {
    final parts = <String>[label];
    if (number.isNotEmpty) parts.add(number);
    if (merchantId.isNotEmpty && number.isEmpty) parts.add('merchant $merchantId');
    if (accountName.isNotEmpty) parts.add(accountName);
    return parts.join(' · ');
  }
}

const List<String> kPaymentChannelKinds = <String>[
  'LIPA_NAMBA',
  'CRDB',
  'NMB',
  'NBC',
  'TIGO_PESA',
  'AIRTEL_MONEY',
  'CLICKPESA',
  'OTHER',
];

const Map<String, String> kPaymentChannelLabels = <String, String>{
  'LIPA_NAMBA': 'Lipa Namba',
  'CRDB': 'CRDB Bank',
  'NMB': 'NMB Bank',
  'NBC': 'NBC Bank',
  'TIGO_PESA': 'Mixx by Yas',
  'AIRTEL_MONEY': 'Airtel Money',
  'CLICKPESA': 'ClickPesa',
  'OTHER': 'Other',
};

const int kMaxPaymentNumber = 40;
const int kMaxPaymentHolder = 80;

/// Mirrors `normalisePaymentChannels` in `src/lib/payments/channels.ts`.
List<PaymentChannel> parsePaymentChannels(Object? raw) {
  if (raw is! List) return const <PaymentChannel>[];
  final seen = <String>{};
  final out = <PaymentChannel>[];

  String text(Object? value) => value is String ? value.trim() : '';

  for (final entry in raw) {
    if (entry is! Map) continue;
    final row = entry;

    final declared = text(row['kind']).toUpperCase();
    var kind = kPaymentChannelKinds.contains(declared) ? declared : '';
    if (kind.isEmpty) {
      // A label with no kind is still recognisable: "M-Pesa Lipa Namba".
      final fromLabel = text(row['label']).toUpperCase().replaceAll(RegExp(r'[\s-]+'), '_');
      kind = kPaymentChannelKinds.contains(fromLabel) ? fromLabel : 'OTHER';
    }

    final number = text(row['number']).isNotEmpty
        ? text(row['number'])
        : (text(row['accountNumber']).isNotEmpty
            ? text(row['accountNumber'])
            : text(row['lipaNamba']));
    final merchantId = text(row['merchantId']);
    final accountName = text(row['accountName']).isNotEmpty
        ? text(row['accountName'])
        : (text(row['holder']).isNotEmpty ? text(row['holder']) : text(row['name']));
    final label = text(row['label']).isNotEmpty
        ? text(row['label'])
        : (kPaymentChannelLabels[kind] ?? 'Other');

    if (number.length > kMaxPaymentNumber) continue;
    if (accountName.length > kMaxPaymentHolder) continue;
    if (number.isEmpty && merchantId.isEmpty) continue;
    if (accountName.isEmpty) continue;

    final key = '$kind|$number|$merchantId|$accountName';
    if (!seen.add(key)) continue;

    out.add(PaymentChannel(
      kind: kind,
      label: label,
      number: number,
      accountName: accountName,
      merchantId: merchantId,
    ));
  }

  return out;
}

@immutable
class SchoolIdentity {
  const SchoolIdentity({
    required this.name,
    required this.shortName,
    required this.motto,
    required this.address,
    required this.district,
    required this.region,
    required this.contactEmail,
    required this.contactPhone,
    required this.centerId,
    this.logo = '',
    this.paymentChannels = const <PaymentChannel>[],
  });

  final String name;
  final String shortName;
  final String motto;
  final String address;
  final String district;
  final String region;
  final String contactEmail;
  final String contactPhone;
  final String centerId;
  final String logo;

  /// Where parents actually send money. Empty when the school has configured
  /// none, in which case statements keep their generic wording rather than
  /// inventing an account number.
  final List<PaymentChannel> paymentChannels;

  static const fallback = SchoolIdentity(
    name: 'SHULE ALTRA',
    shortName: 'Shule Altra',
    motto: 'Elimu Kwanza · Excellence & Discipline',
    address: 'Plot 45, Ali Hassan Mwinyi Road',
    district: 'Kinondoni',
    region: 'Dar es Salaam',
    contactEmail: 'info@shulealtra.ac.tz',
    contactPhone: '+255 712 410 100',
    centerId: 'Reg. TZ-SHULE-ALTRA-2026',
  );

  String get locationLabel {
    final parts = <String>[
      if (district.trim().isNotEmpty) district.trim(),
      if (region.trim().isNotEmpty) region.trim(),
    ];
    return parts.isEmpty ? 'Kinondoni, Dar es Salaam · TZ' : '${parts.join(', ')} · TZ';
  }

  factory SchoolIdentity.fromDocument(Map<String, dynamic> data) {
    String text(String key, String alt) {
      final v = data[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : alt;
    }

    return SchoolIdentity(
      name: text('name', fallback.name),
      shortName: text('shortName', fallback.shortName),
      motto: text('motto', fallback.motto),
      address: text('address', fallback.address),
      district: text('district', fallback.district),
      region: text('region', fallback.region),
      contactEmail: text('contactEmail', fallback.contactEmail),
      contactPhone: text('contactPhone', fallback.contactPhone),
      centerId: text('centerId', fallback.centerId),
      logo: data['logo'] is String ? (data['logo'] as String).trim() : '',
      paymentChannels: parsePaymentChannels(data['paymentChannels']),
    );
  }
}

/* -------------------------------------------------------------------------- */
/*  Exact Mulberry32 PRNG matching JavaScript Math.imul & >>> 0               */
/* -------------------------------------------------------------------------- */

class _Mulberry32 {
  _Mulberry32(int seed) : _a = seed & 0xFFFFFFFF;
  int _a;

  static int _imul(int x, int y) {
    final xLo = x & 0xFFFF;
    final xHi = (x >>> 16) & 0xFFFF;
    final yLo = y & 0xFFFF;
    final yHi = (y >>> 16) & 0xFFFF;
    return ((xLo * yLo) + (((xHi * yLo + xLo * yHi) & 0xFFFF) << 16)) & 0xFFFFFFFF;
  }

  double next() {
    _a = (_a + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _imul(_a ^ (_a >>> 15), _a | 1);
    t = ((t + _imul(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF) ^ t;
    return ((t ^ (t >>> 14)) & 0xFFFFFFFF) / 4294967296.0;
  }

  T pick<T>(List<T> items) => items[(next() * items.length).floor()];
  int between(int min, int max) => (next() * (max - min + 1)).floor() + min;
  bool chance(double p) => next() < p;
}

/* -------------------------------------------------------------------------- */
/*  Domain Models                                                             */
/* -------------------------------------------------------------------------- */

@immutable
class DemoRoleAccount {
  const DemoRoleAccount({
    required this.uid,
    required this.email,
    required this.fullName,
    required this.role,
    required this.label,
    required this.title,
    required this.department,
    required this.scope,
    this.subjectSpecialty = '',
  });

  final String uid;
  final String email;
  final String fullName;
  final String role;
  final String label;
  final String title;
  final String department;
  final String scope;
  final String subjectSpecialty;
}

@immutable
class LearnerExtra {
  const LearnerExtra({
    required this.expectedFee,
    required this.arrears,
    required this.totalPaid,
    required this.conductPoints,
    required this.hostel,
    required this.route,
    required this.lastAttendanceUpdate,
    required this.gender,
    this.hostelRoom = '',
  });

  final double expectedFee;
  final double arrears;
  final double totalPaid;
  final int conductPoints;
  final String hostel;
  final String route;
  final String lastAttendanceUpdate;
  final String gender;
  final String hostelRoom;

  LearnerExtra copyWith({
    double? totalPaid,
    int? conductPoints,
    String? hostel,
    String? hostelRoom,
    String? lastAttendanceUpdate,
  }) =>
      LearnerExtra(
        expectedFee: expectedFee,
        arrears: arrears,
        totalPaid: totalPaid ?? this.totalPaid,
        conductPoints: conductPoints ?? this.conductPoints,
        hostel: hostel ?? this.hostel,
        route: route,
        lastAttendanceUpdate: lastAttendanceUpdate ?? this.lastAttendanceUpdate,
        gender: gender,
        hostelRoom: hostelRoom ?? this.hostelRoom,
      );
}

@immutable
class StaffMember {
  const StaffMember({
    required this.id,
    required this.staffNo,
    required this.fullName,
    required this.role,
    required this.department,
    required this.title,
    required this.email,
    required this.phone,
    required this.active,
    this.subjectSpecialty = '',
  });

  final String id;
  final String staffNo;
  final String fullName;
  final String role;
  final String department;
  final String title;
  final String email;
  final String phone;
  final bool active;
  final String subjectSpecialty;

  StaffMember copyWith({
    String? fullName,
    String? role,
    String? department,
    String? title,
    String? email,
    String? phone,
    bool? active,
    String? subjectSpecialty,
  }) =>
      StaffMember(
        id: id,
        staffNo: staffNo,
        fullName: fullName ?? this.fullName,
        role: role ?? this.role,
        department: department ?? this.department,
        title: title ?? this.title,
        email: email ?? this.email,
        phone: phone ?? this.phone,
        active: active ?? this.active,
        subjectSpecialty: subjectSpecialty ?? this.subjectSpecialty,
      );
}

/// Strict Role-Based Access Control (RBAC) matrix for Shule Altra staff.
///
/// Guarantees strict data isolation:
///  * Hostel wardens & transport drivers/coordinators NEVER see NECTA exam
///    results, academic grades, report cards, or tuition fee ledgers.
///  * Bursars see finance & balances, NOT NECTA subject scores.
///  * Teachers see academics, attendance & timetable, NOT tuition ledgers.
///  * Canteen staff see POS cards & baskets, NOT exam grades or tuition fees.
///  * Admins manage staff, roles, permissions, and every school desk.
@immutable
class RoleAccess {
  const RoleAccess({
    required this.role,
    required this.canViewAcademics,
    required this.canViewFinance,
    required this.canViewHostels,
    required this.canViewTransport,
    required this.canViewCanteen,
    required this.canManageStaff,
    required this.canEnrolLearners,
    required this.canViewAnalytics,
    required this.canViewInventory,
    required this.canViewAudit,
    required this.canBroadcast,
    required this.canPrintReportCards,
    required this.canPrintFeeDocs,
    required this.canPrintIdCards,
    required this.summary,
  });

  final String role;
  final bool canViewAcademics;
  final bool canViewFinance;
  final bool canViewHostels;
  final bool canViewTransport;
  final bool canViewCanteen;
  final bool canManageStaff;
  final bool canEnrolLearners;
  final bool canViewAnalytics;
  final bool canViewInventory;
  final bool canViewAudit;
  final bool canBroadcast;
  final bool canPrintReportCards;
  final bool canPrintFeeDocs;
  final bool canPrintIdCards;
  final String summary;

  /// Roles are written by both surfaces. Web's seed and staff tooling use the
  /// same canonical words mobile does (`ADMIN`, `TEACHER`, ...), but a staff
  /// document may carry the job title instead ("Administrator", "Managing
  /// Director", "Head Master"), and those are what an administrator types into
  /// a form. Normalising here, at the one place a role string becomes
  /// permissions, means a title can never silently downgrade someone to the
  /// least privileged access — which is what happened to an ADMIN typed as
  /// "Administrator": no academics, no timetable.
  static String canonicalRole(String role) {
    final trimmed = role.trim();
    if (trimmed.isEmpty) return 'VIEWER';
    final upper = trimmed.toUpperCase();
    const known = <String>{
      'VIEWER', 'TEACHER', 'ACCOUNTANT', 'BURSAR', 'HOSTEL', 'TRANSPORT',
      'CANTEEN', 'ADMIN', 'SUPER_ADMIN',
    };
    if (known.contains(upper)) return upper;
    final lower = trimmed.toLowerCase();
    if (lower.contains('super') || lower.contains('owner') || lower.contains('installer')) {
      return 'SUPER_ADMIN';
    }
    if (lower.contains('admin') || lower.contains('head') || lower.contains('director') ||
        lower.contains('principal') || lower.contains('proprietor')) {
      return 'ADMIN';
    }
    if (lower.contains('bursar') || lower.contains('accountant') || lower.contains('finance') ||
        lower.contains('accounts')) {
      return 'BURSAR';
    }
    if (lower.contains('warden') || lower.contains('hostel') || lower.contains('matron') ||
        lower.contains('patron')) {
      return 'HOSTEL';
    }
    if (lower.contains('driver') || lower.contains('transport')) return 'TRANSPORT';
    if (lower.contains('canteen') || lower.contains('cook') || lower.contains('kitchen')) {
      return 'CANTEEN';
    }
    if (lower.contains('teacher') || lower.contains('master') || lower.contains('tutor') ||
        lower.contains('mwalimu') || lower.contains('academic')) {
      return 'TEACHER';
    }
    // Unknown words keep the least privilege rather than being guessed upward.
    return 'VIEWER';
  }

  /// Full administration. Named rather than being the switch's `_` arm: the
  /// dangerous default is least privilege, so anything unrecognised lands on
  /// [viewer] below, not here.
  static const RoleAccess administrator = RoleAccess(
    role: 'ADMIN',
    canViewAcademics: true,
    canViewFinance: true,
    canViewHostels: true,
    canViewTransport: true,
    canViewCanteen: true,
    canManageStaff: true,
    canEnrolLearners: true,
    canViewAnalytics: true,
    canViewInventory: true,
    canViewAudit: true,
    canBroadcast: true,
    canPrintReportCards: true,
    canPrintFeeDocs: true,
    canPrintIdCards: true,
    summary: 'Full administration: staff & role management, academics, finance & operations',
  );

  static const RoleAccess viewer = RoleAccess(
    role: 'VIEWER',
    canViewAcademics: false,
    canViewFinance: false,
    canViewHostels: false,
    canViewTransport: true,
    canViewCanteen: false,
    canManageStaff: false,
    canEnrolLearners: false,
    canViewAnalytics: true,
    canViewInventory: false,
    canViewAudit: false,
    canBroadcast: false,
    canPrintReportCards: false,
    canPrintFeeDocs: false,
    canPrintIdCards: false,
    summary: 'Read-only visitor: timetable, routes and analytics',
  );

  static RoleAccess forRole(String role) => switch (canonicalRole(role)) {
        'HOSTEL' => const RoleAccess(
            role: 'HOSTEL',
            canViewAcademics: false,
            canViewFinance: false,
            canViewHostels: true,
            canViewTransport: false,
            canViewCanteen: false,
            canManageStaff: false,
            canEnrolLearners: false,
            canViewAnalytics: true,
            canViewInventory: false,
            canViewAudit: false,
            canBroadcast: true,
            canPrintReportCards: false,
            canPrintFeeDocs: false,
            canPrintIdCards: true,
            summary: 'Hostel wings, boarders, roll call & boarding analytics only',
          ),
        'TRANSPORT' => const RoleAccess(
            role: 'TRANSPORT',
            canViewAcademics: false,
            canViewFinance: false,
            canViewHostels: false,
            canViewTransport: true,
            canViewCanteen: false,
            canManageStaff: false,
            canEnrolLearners: false,
            canViewAnalytics: true,
            canViewInventory: false,
            canViewAudit: false,
            canBroadcast: false,
            canPrintReportCards: false,
            canPrintFeeDocs: false,
            canPrintIdCards: true,
            summary: 'Bus corridors, boarding checklists, manifests & route analytics only',
          ),
        'TEACHER' => const RoleAccess(
            role: 'TEACHER',
            canViewAcademics: true,
            canViewFinance: false,
            canViewHostels: false,
            canViewTransport: false,
            canViewCanteen: false,
            canManageStaff: false,
            canEnrolLearners: false,
            canViewAnalytics: true,
            canViewInventory: false,
            canViewAudit: false,
            canBroadcast: true,
            canPrintReportCards: true,
            canPrintFeeDocs: false,
            canPrintIdCards: true,
            summary: 'NECTA academics, duties, attendance, timetable & academic analytics only',
          ),
        'BURSAR' => const RoleAccess(
            role: 'BURSAR',
            canViewAcademics: false,
            canViewFinance: true,
            canViewHostels: false,
            canViewTransport: false,
            canViewCanteen: false,
            canManageStaff: false,
            canEnrolLearners: false,
            canViewAnalytics: true,
            canViewInventory: true,
            canViewAudit: true,
            canBroadcast: true,
            canPrintReportCards: false,
            canPrintFeeDocs: true,
            canPrintIdCards: false,
            summary: 'ClickPesa ledger, fee statements, balances, petty cash & revenue',
          ),
        'CANTEEN' => const RoleAccess(
            role: 'CANTEEN',
            canViewAcademics: false,
            canViewFinance: false,
            canViewHostels: false,
            canViewTransport: false,
            canViewCanteen: true,
            canManageStaff: false,
            canEnrolLearners: false,
            canViewAnalytics: true,
            canViewInventory: false,
            canViewAudit: false,
            canBroadcast: false,
            canPrintReportCards: false,
            canPrintFeeDocs: false,
            canPrintIdCards: true,
            summary: 'School food store, cooking gas/mkaa, suppliers, meals & tuckshop only',
          ),
        'ADMIN' || 'SUPER_ADMIN' => administrator,
        _ => viewer,
      };
}

@immutable
class FeeTransaction {
  const FeeTransaction({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.className,
    required this.amount,
    required this.feeType,
    required this.paymentMethod,
    required this.controlNumber,
    required this.status,
    required this.recordedBy,
    required this.dateLabel,
    required this.sortOrder,
  });

  final String id;
  final String studentId;
  final String studentName;
  final String className;
  final double amount;
  final String feeType;
  final String paymentMethod;
  final String controlNumber;
  final String status; // Verified, Pending, Disputed
  final String recordedBy;
  final String dateLabel;
  final int sortOrder; // Lower = more recent

  FeeTransaction copyWith({String? status}) => FeeTransaction(
        id: id,
        studentId: studentId,
        studentName: studentName,
        className: className,
        amount: amount,
        feeType: feeType,
        paymentMethod: paymentMethod,
        controlNumber: controlNumber,
        status: status ?? this.status,
        recordedBy: recordedBy,
        dateLabel: dateLabel,
        sortOrder: sortOrder,
      );
}

@immutable
class SchoolAnnouncement {
  const SchoolAnnouncement({
    required this.id,
    required this.title,
    required this.body,
    required this.audience,
    required this.timeLabel,
    required this.unread,
    this.createdByUid = '',
  });

  final String id;
  final String title;
  final String body;
  final String audience;
  final String timeLabel;
  final bool unread;
  final String createdByUid;

  SchoolAnnouncement copyWith({bool? unread}) => SchoolAnnouncement(
        id: id,
        title: title,
        body: body,
        audience: audience,
        timeLabel: timeLabel,
        unread: unread ?? this.unread,
        createdByUid: createdByUid,
      );
}

@immutable
class HostelWing {
  const HostelWing({
    this.id = '',
    required this.name,
    required this.type,
    required this.warden,
    required this.block,
    required this.rooms,
    required this.capacity,
    this.status = 'Operational',
  });

  final String id;
  final String name;
  final String type;
  final String warden;
  final String block;
  final int rooms;
  final int capacity;
  final String status;
}

@immutable
class TransportRoute {
  const TransportRoute({
    this.id = '',
    required this.name,
    required this.driver,
    required this.phone,
    required this.vehicle,
    required this.status,
    required this.departureTime,
    this.capacity = 49,
  });

  final String id;
  final String name;
  final String driver;
  final String phone;
  final String vehicle;
  final String status;
  final String departureTime;
  final int capacity;
}

@immutable
class SchoolAsset {
  const SchoolAsset({
    this.id = '',
    required this.tag,
    required this.name,
    required this.category,
    required this.location,
    required this.condition,
    required this.status,
    required this.value,
  });

  final String id;
  final String tag;
  final String name;
  final String category;
  final String location;
  final String condition;
  final String status;
  final double value;
}

@immutable
class CanteenMenuItem {
  const CanteenMenuItem({required this.item, required this.amount});
  final String item;
  final double amount;
}

@immutable
class CanteenSale {
  const CanteenSale({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.item,
    required this.amount,
    required this.timeLabel,
  });

  final String id;
  final String studentId;
  final String studentName;
  final String item;
  final double amount;
  final String timeLabel;
}

@immutable
class PettyCashExpense {
  const PettyCashExpense({
    required this.id,
    required this.department,
    required this.category,
    required this.description,
    required this.amount,
    required this.status,
    required this.dateLabel,
  });

  final String id;
  final String department;
  final String category;
  final String description;
  final double amount;
  final String status;
  final String dateLabel;
}

@immutable
class AuditEntry {
  const AuditEntry({
    required this.actor,
    required this.action,
    required this.target,
    required this.timeLabel,
  });

  final String actor;
  final String action;
  final String target;
  final String timeLabel;
}

@immutable
class NectaDivisionResult {
  const NectaDivisionResult({
    required this.average,
    required this.points,
    required this.division,
  });

  final double average;
  final int points;
  final String division;
}

@immutable
class ExamSession {
  const ExamSession({
    required this.id,
    required this.academicYear,
    required this.term,
    required this.examType,
    required this.status,
    required this.title,
    this.publishedBy = '',
    this.publishedAtLabel = '',
  });

  final String id;
  final String academicYear;
  final String term;
  final String examType;
  final String status; // 'open_entry' | 'published' | 'locked'
  final String title;
  final String publishedBy;
  final String publishedAtLabel;

  ExamSession copyWith({
    String? status,
    String? title,
    String? publishedBy,
    String? publishedAtLabel,
  }) =>
      ExamSession(
        id: id,
        academicYear: academicYear,
        term: term,
        examType: examType,
        status: status ?? this.status,
        title: title ?? this.title,
        publishedBy: publishedBy ?? this.publishedBy,
        publishedAtLabel: publishedAtLabel ?? this.publishedAtLabel,
      );
}

@immutable
class LibraryItem {
  const LibraryItem({
    required this.id,
    required this.title,
    required this.category,
    required this.examLevel,
    required this.subject,
    required this.year,
    this.fileKey = '',
    this.fileUrl = '',
    this.fileSizeBytes = 0,
    this.markingSchemeId = '',
    this.summaryText = '',
    this.uploadedBy = 'Academic Office',
  });

  final String id;
  final String title;
  final String category; // 'past_paper' | 'marking_scheme' | 'notes' | 'syllabus'
  final String examLevel; // 'Form 1–4' | 'FTNA' | 'CSEE' | 'ACSEE'
  final String subject;
  final int year;
  final String fileKey;
  final String fileUrl;
  final int fileSizeBytes;
  final String markingSchemeId;
  final String summaryText;
  final String uploadedBy;

  String get categoryLabel => switch (category) {
        'past_paper' => 'Past Paper',
        'marking_scheme' => 'Marking Scheme',
        'notes' => 'Revision Notes',
        'syllabus' => 'Syllabus',
        _ => category,
      };

  String get formattedSize {
    if (fileSizeBytes <= 0) return 'Offline note';
    if (fileSizeBytes >= 1024 * 1024) {
      return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(fileSizeBytes / 1024).round()} KB';
  }
}

@immutable
class SubjectPerformance {
  const SubjectPerformance({
    required this.subject,
    required this.average,
    required this.grade,
    required this.gradedCount,
    required this.passRate,
  });

  final String subject;
  final double average;
  final String grade;
  final int gradedCount;
  final double passRate;
}

@immutable
class TeacherSubjectLoad {
  const TeacherSubjectLoad({
    required this.className,
    required this.subject,
    required this.periodsPerWeek,
  });

  final String className;
  final String subject;
  final int periodsPerWeek;
}

@immutable
class TeacherDutyProfile {
  const TeacherDutyProfile({
    required this.classTeacherClass,
    required this.classTeacherStream,
    required this.dutyTitle,
    required this.assignedSubjects,
  });

  final String classTeacherClass;
  final String classTeacherStream;
  final String dutyTitle;
  final List<TeacherSubjectLoad> assignedSubjects;

  String get classLabel => '$classTeacherClass$classTeacherStream';
}

@immutable
class SchoolClub {
  const SchoolClub({
    required this.id,
    required this.name,
    required this.category,
    required this.patron,
    required this.meetingSlot,
    required this.memberIds,
    this.latestNote = '',
  });

  final String id;
  final String name;
  final String category;
  final String patron;
  final String meetingSlot;
  final List<String> memberIds;
  final String latestNote;

  SchoolClub copyWith({
    List<String>? memberIds,
    String? latestNote,
  }) =>
      SchoolClub(
        id: id,
        name: name,
        category: category,
        patron: patron,
        meetingSlot: meetingSlot,
        memberIds: memberIds ?? this.memberIds,
        latestNote: latestNote ?? this.latestNote,
      );
}

@immutable
class TodLogEntry {
  const TodLogEntry({
    required this.id,
    required this.slot,
    required this.note,
    required this.status,
    required this.recordedBy,
    required this.timeLabel,
  });

  final String id;
  final String slot;
  final String note;
  final String status; // 'Normal' | 'Attention' | 'Resolved'
  final String recordedBy;
  final String timeLabel;
}

@immutable
class LearnerConductNote {
  const LearnerConductNote({
    required this.id,
    required this.learnerId,
    required this.learnerName,
    required this.pointsDelta,
    required this.category,
    required this.note,
    required this.recordedBy,
    required this.timeLabel,
  });

  final String id;
  final String learnerId;
  final String learnerName;
  final int pointsDelta;
  final String category;
  final String note;
  final String recordedBy;
  final String timeLabel;
}

@immutable
class FoodStockItem {
  const FoodStockItem({
    required this.id,
    required this.name,
    required this.category,
    required this.quantity,
    required this.unit,
    required this.reorderThreshold,
    required this.unitCostTzs,
    required this.lastUpdated,
  });

  final String id;
  final String name;
  final String category; // 'Grain' | 'Fuel' | 'Oil & Spices' | 'Produce'
  final double quantity;
  final String unit; // 'kg' | 'Litres' | 'Cylinders' | 'Bags'
  final double reorderThreshold;
  final double unitCostTzs;
  final String lastUpdated;

  bool get isLowStock => quantity <= reorderThreshold;

  FoodStockItem copyWith({double? quantity, String? lastUpdated}) => FoodStockItem(
        id: id,
        name: name,
        category: category,
        quantity: quantity ?? this.quantity,
        unit: unit,
        reorderThreshold: reorderThreshold,
        unitCostTzs: unitCostTzs,
        lastUpdated: lastUpdated ?? this.lastUpdated,
      );
}

@immutable
class FoodSupplierDelivery {
  const FoodSupplierDelivery({
    required this.id,
    required this.supplierName,
    required this.supplierPhone,
    required this.itemName,
    required this.quantity,
    required this.unit,
    required this.totalCostTzs,
    required this.status,
    required this.dateLabel,
  });

  final String id;
  final String supplierName;
  final String supplierPhone;
  final String itemName;
  final double quantity;
  final String unit;
  final double totalCostTzs;
  final String status; // 'Paid' | 'Pending Invoice'
  final String dateLabel;

  FoodSupplierDelivery copyWith({String? status}) => FoodSupplierDelivery(
        id: id,
        supplierName: supplierName,
        supplierPhone: supplierPhone,
        itemName: itemName,
        quantity: quantity,
        unit: unit,
        totalCostTzs: totalCostTzs,
        status: status ?? this.status,
        dateLabel: dateLabel,
      );
}

@immutable
class MealServiceLog {
  const MealServiceLog({
    required this.id,
    required this.meal,
    required this.menu,
    required this.servedCount,
    required this.expectedCount,
    required this.dateLabel,
    required this.recordedBy,
  });

  final String id;
  final String meal; // 'Breakfast' | 'Lunch' | 'Dinner'
  final String menu;
  final int servedCount;
  final int expectedCount;
  final String dateLabel;
  final String recordedBy;
}

@immutable
class FoodIssueRecord {
  const FoodIssueRecord({
    required this.id,
    required this.stockId,
    required this.itemName,
    required this.amount,
    required this.unit,
    required this.mealLabel,
    required this.issuedBy,
    required this.timeLabel,
  });

  final String id;
  final String stockId;
  final String itemName;
  final double amount;
  final String unit;
  final String mealLabel;
  final String issuedBy;
  final String timeLabel;
}

@immutable
class WeeklyMenuDay {
  const WeeklyMenuDay({
    required this.day,
    required this.breakfast,
    required this.lunch,
    required this.dinner,
  });

  final String day;
  final String breakfast;
  final String lunch;
  final String dinner;

  WeeklyMenuDay copyWith({String? breakfast, String? lunch, String? dinner}) =>
      WeeklyMenuDay(
        day: day,
        breakfast: breakfast ?? this.breakfast,
        lunch: lunch ?? this.lunch,
        dinner: dinner ?? this.dinner,
      );
}

@immutable
class PhysicalBook {
  const PhysicalBook({
    required this.id,
    required this.title,
    required this.subject,
    required this.formLevel,
    required this.code,
    required this.shelf,
    required this.totalCopies,
    required this.availableCopies,
    required this.replacementCostTzs,
  });

  final String id;
  final String title;
  final String subject;
  final String formLevel;
  final String code;
  final String shelf;
  final int totalCopies;
  final int availableCopies;
  final double replacementCostTzs;

  int get borrowedCopies => (totalCopies - availableCopies).clamp(0, totalCopies);

  /// `physical_books/{id}`. Web reads these same keys (`src/lib/library/loans.ts`),
  /// so a book registered on a phone appears in the web library unchanged.
  Map<String, dynamic> toDocument() => <String, dynamic>{
        'title': title,
        'subject': subject,
        'formLevel': formLevel,
        'code': code,
        'shelf': shelf,
        'totalCopies': totalCopies,
        'replacementCostTzs': replacementCostTzs,
      };

  /// `availableCopies` is not stored: it is derived from the loans still out, so
  /// the shelf count and the loan register cannot disagree after an offline
  /// return. This reader keeps the constructor's contract by assuming every
  /// copy is on the shelf; the workspace recomputes it from [BookLoan]s.
  factory PhysicalBook.fromDocument(String id, Map<String, dynamic> data) {
    final total = (data['totalCopies'] as num?)?.toInt() ?? 0;
    return PhysicalBook(
      id: id,
      title: (data['title'] as String?)?.trim() ?? '',
      subject: (data['subject'] as String?)?.trim() ?? '',
      formLevel: (data['formLevel'] as String?)?.trim() ?? '',
      code: (data['code'] as String?)?.trim().toUpperCase() ?? '',
      shelf: (data['shelf'] as String?)?.trim().toUpperCase() ?? '',
      totalCopies: total,
      availableCopies: total,
      replacementCostTzs: (data['replacementCostTzs'] as num?)?.toDouble() ?? 0,
    );
  }

  PhysicalBook copyWith({int? totalCopies, int? availableCopies}) => PhysicalBook(
        id: id,
        title: title,
        subject: subject,
        formLevel: formLevel,
        code: code,
        shelf: shelf,
        totalCopies: totalCopies ?? this.totalCopies,
        availableCopies: availableCopies ?? this.availableCopies,
        replacementCostTzs: replacementCostTzs,
      );
}

@immutable
class BookLoan {
  const BookLoan({
    required this.id,
    required this.bookId,
    required this.bookTitle,
    required this.copyCode,
    required this.learnerId,
    required this.learnerName,
    required this.className,
    required this.dueDateLabel,
    required this.status,
    required this.fineTzs,
    required this.issuedBy,
    this.issuedAt,
  });

  final String id;
  final String bookId;
  final String bookTitle;
  final String copyCode;
  final String learnerId;
  final String learnerName;
  final String className;
  final String dueDateLabel;
  final String status; // 'Borrowed' | 'Returned' | 'Lost'
  final double fineTzs;
  final String issuedBy;

  /// When the copy left the shelf. Null for the demo register, which is seeded
  /// with display labels rather than timestamps.
  final DateTime? issuedAt;

  /// Sort key for the register, newest first. Display-only loans fall back to 0.
  int get issuedAtMillis => issuedAt?.millisecondsSinceEpoch ?? 0;

  /// `book_loans/{id}` — one row per copy handed to one learner.
  Map<String, dynamic> toDocument() => <String, dynamic>{
        'bookId': bookId,
        'bookTitle': bookTitle,
        'copyCode': copyCode,
        'learnerId': learnerId,
        'learnerName': learnerName,
        'class': className,
        'dueDateLabel': dueDateLabel,
        'status': status,
        'fineTzs': fineTzs,
        'issuedBy': issuedBy,
      };

  /// Reads a stored timestamp without importing Cloud Firestore.
  ///
  /// The demo engine deliberately has no Firebase dependency — every test runs
  /// without it — so a `Timestamp` is recognised by its own `toDate()` rather
  /// than by type. An ISO string, epoch millis and DateTime all work too, which
  /// is what a document written by a Cloud Function looks like.
  static DateTime? readTimestamp(Object? value) {
    if (value is DateTime) return value;
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is String) return DateTime.tryParse(value);
    try {
      final dynamic candidate = value;
      final converted = candidate?.toDate();
      if (converted is DateTime) return converted;
    } catch (_) {
      // Not a timestamp; fall through to null rather than guessing.
    }
    return null;
  }

  factory BookLoan.fromDocument(String id, Map<String, dynamic> data) {
    final issued = readTimestamp(data['createdAt']);
    final rawFine = (data['fineTzs'] as num?)?.toDouble() ?? 0;
    return BookLoan(
      id: id,
      bookId: (data['bookId'] as String?)?.trim() ?? '',
      bookTitle: (data['bookTitle'] as String?)?.trim() ?? '',
      copyCode: (data['copyCode'] as String?)?.trim() ?? '',
      learnerId: (data['learnerId'] as String?)?.trim() ?? '',
      learnerName: (data['learnerName'] as String?)?.trim() ?? '',
      // The learner's class field is stored as `class` on students; the loan
      // keeps the same word so a report can group by it without a second read.
      className: (data['class'] as String?)?.trim() ?? '',
      dueDateLabel: (data['dueDateLabel'] as String?)?.trim() ?? 'End of Term',
      status: (data['status'] as String?)?.trim() ?? 'Borrowed',
      fineTzs: rawFine,
      issuedBy: (data['issuedBy'] as String?)?.trim() ?? '',
      issuedAt: issued,
    );
  }

  BookLoan copyWith({String? status, double? fineTzs}) => BookLoan(
        id: id,
        bookId: bookId,
        bookTitle: bookTitle,
        copyCode: copyCode,
        learnerId: learnerId,
        learnerName: learnerName,
        className: className,
        dueDateLabel: dueDateLabel,
        status: status ?? this.status,
        fineTzs: fineTzs ?? this.fineTzs,
        issuedBy: issuedBy,
        issuedAt: issuedAt,
      );
}

@immutable
class CampusFacility {
  const CampusFacility({
    required this.id,
    required this.name,
    required this.type,
    required this.capacity,
    required this.status,
    this.nextBooking = '',
  });

  final String id;
  final String name;
  final String type; // 'Lab' | 'Classroom' | 'Dormitory' | 'Hall' | 'Utility'
  final int capacity;
  final String status; // 'Ready' | 'Needs Repair' | 'Under Maintenance'
  final String nextBooking;

  CampusFacility copyWith({String? status, String? nextBooking}) => CampusFacility(
        id: id,
        name: name,
        type: type,
        capacity: capacity,
        status: status ?? this.status,
        nextBooking: nextBooking ?? this.nextBooking,
      );
}

@immutable
class MaintenanceTicket {
  const MaintenanceTicket({
    required this.id,
    required this.facilityName,
    required this.issue,
    required this.priority,
    required this.assignedFundi,
    required this.estimatedCostTzs,
    required this.status,
    required this.reportedBy,
    required this.timeLabel,
  });

  final String id;
  final String facilityName;
  final String issue;
  final String priority; // 'Urgent' | 'Normal'
  final String assignedFundi;
  final double estimatedCostTzs;
  final String status; // 'Open' | 'In Progress' | 'Fixed'
  final String reportedBy;
  final String timeLabel;

  MaintenanceTicket copyWith({String? status}) => MaintenanceTicket(
        id: id,
        facilityName: facilityName,
        issue: issue,
        priority: priority,
        assignedFundi: assignedFundi,
        estimatedCostTzs: estimatedCostTzs,
        status: status ?? this.status,
        reportedBy: reportedBy,
        timeLabel: timeLabel,
      );
}

@immutable
class SickBayVisit {
  const SickBayVisit({
    required this.id,
    required this.learnerId,
    required this.learnerName,
    required this.className,
    required this.symptoms,
    required this.treatment,
    required this.disposition,
    required this.parentNotified,
    required this.recordedBy,
    required this.timeLabel,
  });

  final String id;
  final String learnerId;
  final String learnerName;
  final String className;
  final String symptoms;
  final String treatment;
  final String disposition; // 'Resting' | 'Returned to Class' | 'Hospital Referral'
  final bool parentNotified;
  final String recordedBy;
  final String timeLabel;

  SickBayVisit copyWith({String? disposition, bool? parentNotified}) => SickBayVisit(
        id: id,
        learnerId: learnerId,
        learnerName: learnerName,
        className: className,
        symptoms: symptoms,
        treatment: treatment,
        disposition: disposition ?? this.disposition,
        parentNotified: parentNotified ?? this.parentNotified,
        recordedBy: recordedBy,
        timeLabel: timeLabel,
      );
}

@immutable
class GatePassRecord {
  const GatePassRecord({
    required this.id,
    required this.learnerId,
    required this.learnerName,
    required this.className,
    required this.reason,
    required this.escortName,
    required this.escortPhone,
    required this.status,
    required this.approvedBy,
    required this.timeLabel,
  });

  final String id;
  final String learnerId;
  final String learnerName;
  final String className;
  final String reason;
  final String escortName;
  final String escortPhone;
  final String status; // 'Approved' | 'Checked Out' | 'Returned'
  final String approvedBy;
  final String timeLabel;

  GatePassRecord copyWith({String? status}) => GatePassRecord(
        id: id,
        learnerId: learnerId,
        learnerName: learnerName,
        className: className,
        reason: reason,
        escortName: escortName,
        escortPhone: escortPhone,
        status: status ?? this.status,
        approvedBy: approvedBy,
        timeLabel: timeLabel,
      );
}

@immutable
class StudentClearanceStatus {
  const StudentClearanceStatus({
    required this.feesCleared,
    required this.libraryCleared,
    required this.gateCleared,
    required this.conductCleared,
    required this.feeBalance,
    required this.unreturnedBookCount,
    required this.bookFineTzs,
    required this.conductPoints,
  });

  final bool feesCleared;
  final bool libraryCleared;
  final bool gateCleared;
  final bool conductCleared;
  final double feeBalance;
  final int unreturnedBookCount;
  final double bookFineTzs;
  final int conductPoints;

  bool get allCleared => feesCleared && libraryCleared && gateCleared && conductCleared;
  int get clearedCount =>
      (feesCleared ? 1 : 0) +
      (libraryCleared ? 1 : 0) +
      (gateCleared ? 1 : 0) +
      (conductCleared ? 1 : 0);
}

@immutable
class DormInspectionEntry {
  const DormInspectionEntry({
    required this.id,
    required this.wingName,
    required this.cleanliness,
    required this.note,
    required this.inspector,
    required this.timeLabel,
  });

  final String id;
  final String wingName;
  final String cleanliness; // 'Excellent' | 'Satisfactory' | 'Needs Attention'
  final String note;
  final String inspector;
  final String timeLabel;
}

/// NECTA CSEE O-Level grading logic matching `src/lib/necta-logic.ts`.
abstract final class NectaGrading {
  static const List<String> subjects = <String>[
    'Mathematics',
    'English',
    'Kiswahili',
    'Civics',
    'Physics',
    'Chemistry',
    'Biology',
    'Geography',
    'History',
    'Commerce',
  ];

  /// Subject pool for a school level — Primary gets the PSLE set, Chekechea
  /// its early-learning activities; `subjects` above stays the O-Level pool
  /// so existing callers keep their behaviour.
  static List<String> subjectsFor(SchoolLevel level) =>
      kLevelSubjects[level] ?? subjects;

  static String gradeLetter(int score) {
    if (score >= 75) return 'A';
    if (score >= 65) return 'B';
    if (score >= 45) return 'C';
    if (score >= 30) return 'D';
    return 'F';
  }

  static int gradePoints(int score) {
    if (score >= 75) return 1;
    if (score >= 65) return 2;
    if (score >= 45) return 3;
    if (score >= 30) return 4;
    return 5;
  }

  static NectaDivisionResult evaluate(Map<String, int> scores) {
    if (scores.isEmpty) {
      return const NectaDivisionResult(average: 0, points: 35, division: 'Not graded');
    }
    final values = scores.values.toList();
    final avg = values.reduce((a, b) => a + b) / values.length;
    final pts = values.map(gradePoints).toList()..sort();
    final bestSeven = pts.take(7).toList();
    while (bestSeven.length < 7) {
      bestSeven.add(5);
    }
    final total = bestSeven.reduce((a, b) => a + b);
    final div = switch (total) {
      <= 17 => 'Division I',
      <= 21 => 'Division II',
      <= 25 => 'Division III',
      <= 33 => 'Division IV',
      _ => 'Division 0',
    };
    return NectaDivisionResult(average: avg, points: total, division: div);
  }
}

/// Exact website institutional identity & demo accounts.
abstract final class SchoolProfile {
  static const String schoolId = DemoAccount.schoolId;
  static const String brandName = 'Shule Altra';
  static const String brandTagline = 'Elimu Kwanza';
  static const String schoolName = 'Shule Altra';
  static const String location = 'Kinondoni, Dar es Salaam · TZ';
  static const String contacts = 'info@shulealtra.ac.tz · +255 712 410 100';
  static const String registration = 'Reg. TZ-SHULE-ALTRA-2026';
  static const String motto = 'Elimu Kwanza · Excellence & Discipline';
  static const String termLabel = '2026 Academic Year';

  /// The level this build runs at. Registers, roll call, fee scales and
  /// subject pools read their classes from here — mirrors the website's
  /// Settings switcher (`src/lib/academics/level.ts`).
  static const SchoolLevel level = SchoolLevel.oLevel;

  /// Classes the active level enrolls (Form 1–4 for the O-Level demo).
  static final List<String> classTiers =
      kClassTiers[SchoolLevel.oLevel] ?? <String>[];

  /// `O-Level` short label for headers and captions.
  static String get levelLabel => kLevelLabels[level]!;

  /// `Form 1–4` class-span caption.
  static String get classSpan => kLevelSublabels[level]!;

  static final Map<String, double> annualFeeByClass =
      kAnnualFeesByLevel[SchoolLevel.oLevel] ?? <String, double>{};

  static const List<DemoRoleAccount> demoRoles = <DemoRoleAccount>[
    DemoRoleAccount(
      uid: DemoAccount.uid,
      email: DemoAccount.email,
      fullName: 'DR. JOSEPHAT MWAKALINGA',
      role: DemoAccount.role,
      label: 'Administrator',
      title: 'Head Master',
      department: 'Administration',
      scope: 'Full Command Deck · All 17 modules',
    ),
    DemoRoleAccount(
      uid: 'demo-hostel',
      email: 'warden@shule.pro',
      fullName: 'MWL. ELIZABETH MUSHI',
      role: 'HOSTEL',
      label: 'Hostel Warden',
      title: 'Boarding Master',
      department: 'Boarding & Hostels',
      scope: '5 hostel wings · 101 boarders · Roll call',
    ),
    DemoRoleAccount(
      uid: 'demo-teacher',
      email: 'teacher@shule.pro',
      fullName: 'MWL. NEEMA KESSY',
      role: 'TEACHER',
      label: 'Teacher',
      title: 'Academic Master',
      department: 'Sciences',
      scope: 'Academics · Attendance · Timetable',
    ),
    DemoRoleAccount(
      uid: 'demo-bursar',
      email: 'bursar@shule.pro',
      fullName: 'CPA. ABDULRAZAQ MTENGA',
      role: 'BURSAR',
      label: 'Bursar',
      title: 'School Bursar',
      department: 'Accounts',
      scope: 'Finance · Balances · Revenue analytics',
    ),
    DemoRoleAccount(
      uid: 'demo-transport',
      email: 'transport@shule.pro',
      fullName: 'BAKARI SAID',
      role: 'TRANSPORT',
      label: 'Transport',
      title: 'Fleet Coordinator',
      department: 'Campus Transport',
      scope: '5 school bus routes · 49 day riders',
    ),
    DemoRoleAccount(
      uid: 'demo-canteen',
      email: 'canteen@shule.pro',
      fullName: 'MARIAM HASSAN',
      role: 'CANTEEN',
      label: 'Food & Kitchen',
      title: 'Food & Kitchen Manager',
      department: 'Food, Store & Catering',
      scope: 'Dry store · Gas & Mkaa · Suppliers · Meals',
    ),
  ];

  static DemoRoleAccount? matchDemoLogin(String email, String password) {
    final normalized = email.trim().toLowerCase();
    if (password != DemoCredentials.demoPassword) return null;
    for (final role in demoRoles) {
      if (role.email == normalized) return role;
    }
    return null;
  }

  static const List<HostelWing> hostels = <HostelWing>[
    HostelWing(name: 'Kilimanjaro Wing', type: 'Boys', warden: 'Mwl. Elizabeth Mushi', block: 'Block A', rooms: 24, capacity: 96),
    HostelWing(name: 'Serengeti Wing', type: 'Girls', warden: 'Mwl. Hamisi Msuya', block: 'Block B', rooms: 20, capacity: 80),
    HostelWing(name: 'Lake Victoria Wing', type: 'Boys', warden: 'Mwl. Grace Ndosi', block: 'Block C', rooms: 18, capacity: 72),
    HostelWing(name: 'Zanzibar Wing', type: 'Girls', warden: 'Mwl. Salum Kivuyo', block: 'Block D', rooms: 16, capacity: 64),
    HostelWing(name: 'Ruaha Wing', type: 'Boys', warden: 'Mwl. Tumaini Mrema', block: 'Block E', rooms: 14, capacity: 56),
  ];

  static const List<TransportRoute> routes = <TransportRoute>[
    TransportRoute(name: 'Mbezi Beach - Kawe', driver: 'Bakari Said', phone: '0712 333 444', vehicle: 'T 442 ABC', status: 'Active', departureTime: '06:15 AM'),
    TransportRoute(name: 'Kijitonyama - Sinza', driver: 'John Mrema', phone: '0754 111 222', vehicle: 'T 119 XYZ', status: 'Active', departureTime: '06:30 AM'),
    TransportRoute(name: 'Posta - Kariakoo', driver: 'Athumani Juma', phone: '0765 877 001', vehicle: 'T 908 KLM', status: 'Active', departureTime: '06:15 AM'),
    TransportRoute(name: 'Mbagala - Temeke', driver: 'Peter Mwakalinga', phone: '0784 552 118', vehicle: 'T 771 MNO', status: 'Active', departureTime: '05:45 AM'),
    TransportRoute(name: 'Ubungo - Kimara', driver: 'Salum Kizinga', phone: '0742 660 913', vehicle: 'T 330 PQR', status: 'Standby', departureTime: '06:00 AM'),
  ];

  static const List<CanteenMenuItem> canteenMenu = <CanteenMenuItem>[
    CanteenMenuItem(item: 'Balanced lunch', amount: 2500),
    CanteenMenuItem(item: 'Healthy snack', amount: 1200),
    CanteenMenuItem(item: 'Chapati & Beans Plate', amount: 1800),
    CanteenMenuItem(item: 'Fresh Fruit Bowl', amount: 900),
    CanteenMenuItem(item: 'Milk Tea + Mandazi', amount: 700),
    CanteenMenuItem(item: 'Rice & Beef Stew', amount: 3000),
    CanteenMenuItem(item: 'Bottled Water 500ml', amount: 500),
    CanteenMenuItem(item: 'School Exercise Book', amount: 1500),
  ];

  static const List<StaffMember> staffRoster = <StaffMember>[
    StaffMember(id: 'demo-admin', staffNo: 'ALT-STF-2026-001', fullName: 'DR. JOSEPHAT MWAKALINGA', role: 'ADMIN', department: 'Administration', title: 'Head Master', email: 'admin@shule.pro', phone: '+255 712 410 100', active: true, subjectSpecialty: 'Administration'),
    StaffMember(id: 'demo-teacher', staffNo: 'ALT-STF-2026-002', fullName: 'MWL. NEEMA KESSY', role: 'TEACHER', department: 'Sciences', title: 'Academic Master · Physics', email: 'teacher@shule.pro', phone: '+255 754 220 315', active: true, subjectSpecialty: 'Physics'),
    StaffMember(id: 'demo-bursar', staffNo: 'ALT-STF-2026-003', fullName: 'CPA. ABDULRAZAQ MTENGA', role: 'BURSAR', department: 'Accounts', title: 'Bursar', email: 'bursar@shule.pro', phone: '+255 765 890 421', active: true, subjectSpecialty: 'Finance & Accounts'),
    StaffMember(id: 'demo-accountant', staffNo: 'ALT-STF-2026-004', fullName: 'BI. REHEMA SHAYO', role: 'ACCOUNTANT', department: 'Accounts', title: 'Accounts Officer', email: 'accounts@shule.pro', phone: '+255 714 550 201', active: true, subjectSpecialty: 'Fee Reconciliation'),
    StaffMember(id: 'staff-005', staffNo: 'ALT-STF-2026-005', fullName: 'MWL. ELIZABETH MUSHI', role: 'HOSTEL', department: 'Boarding & Hostels', title: 'Boarding Master', email: 'warden@shule.pro', phone: '+255 784 311 089', active: true, subjectSpecialty: 'Boarding & Welfare'),
    StaffMember(id: 'staff-006', staffNo: 'ALT-STF-2026-006', fullName: 'BAKARI SAID', role: 'TRANSPORT', department: 'Campus Transport', title: 'Fleet Coordinator', email: 'transport@shule.pro', phone: '+255 712 333 444', active: true, subjectSpecialty: 'School Transport'),
    StaffMember(id: 'staff-007', staffNo: 'ALT-STF-2026-007', fullName: 'MARIAM HASSAN', role: 'CANTEEN', department: 'Food & Catering', title: 'Food & Kitchen Manager', email: 'canteen@shule.pro', phone: '+255 756 914 203', active: true, subjectSpecialty: 'Food, Rations & Suppliers'),
    StaffMember(id: 'staff-008', staffNo: 'ALT-STF-2026-008', fullName: 'MWL. ZAINAB ALLY', role: 'TEACHER', department: 'Sciences', title: 'Chemistry Mistress', email: 'z.ally@shulealtra.ac.tz', phone: '+255 742 781 664', active: true, subjectSpecialty: 'Chemistry'),
    StaffMember(id: 'staff-009', staffNo: 'ALT-STF-2026-009', fullName: 'MWL. BARAKA MSUYA', role: 'TEACHER', department: 'Languages', title: 'Kiswahili Master', email: 'b.msuya@shulealtra.ac.tz', phone: '+255 788 129 440', active: true, subjectSpecialty: 'Kiswahili'),
    StaffMember(id: 'staff-010', staffNo: 'ALT-STF-2026-010', fullName: 'MWL. UPENDO MATERU', role: 'TEACHER', department: 'Humanities', title: 'History & Civics Mistress', email: 'u.materu@shulealtra.ac.tz', phone: '+255 755 301 921', active: true, subjectSpecialty: 'History'),
    StaffMember(id: 'staff-011', staffNo: 'ALT-STF-2026-011', fullName: 'MWL. FRANK SHAYO', role: 'TEACHER', department: 'Business', title: 'Commerce Master', email: 'f.shayo@shulealtra.ac.tz', phone: '+255 717 624 880', active: true, subjectSpecialty: 'Commerce'),
    StaffMember(id: 'staff-012', staffNo: 'ALT-STF-2026-012', fullName: 'MWL. LIGHTNESS KIVUYO', role: 'TEACHER', department: 'Languages', title: 'English Mistress', email: 'l.kivuyo@shulealtra.ac.tz', phone: '+255 768 109 412', active: true, subjectSpecialty: 'English'),
    StaffMember(id: 'staff-013', staffNo: 'ALT-STF-2026-013', fullName: 'MWL. SAID NGOWI', role: 'TEACHER', department: 'Mathematics', title: 'Mathematics Master', email: 's.ngowi@shulealtra.ac.tz', phone: '+255 782 440 715', active: true, subjectSpecialty: 'Mathematics'),
    StaffMember(id: 'staff-014', staffNo: 'ALT-STF-2026-014', fullName: 'MWL. KELVIN LEMA', role: 'TEACHER', department: 'Humanities', title: 'Geography & Civics Master', email: 'k.lema@shulealtra.ac.tz', phone: '+255 719 882 301', active: true, subjectSpecialty: 'Geography'),
    StaffMember(id: 'staff-015', staffNo: 'ALT-STF-2026-015', fullName: 'MWL. GODFREY URIO', role: 'TEACHER', department: 'Sciences', title: 'Biology Master', email: 'g.urio@shulealtra.ac.tz', phone: '+255 744 217 990', active: true, subjectSpecialty: 'Biology'),
    StaffMember(id: 'staff-016', staffNo: 'ALT-STF-2026-016', fullName: 'MWL. ASHA MWANGOSI', role: 'HOSTEL', department: 'Boarding & Hostels', title: 'Girls Wing Matron', email: 'a.mwangosi@shulealtra.ac.tz', phone: '+255 758 903 114', active: true, subjectSpecialty: 'Boarding & Sick Bay'),
  ];
}

/* -------------------------------------------------------------------------- */
/*  Interactive Single-School Workspace (100% Website Parity)                 */
/* -------------------------------------------------------------------------- */

class SchoolWorkspace extends ChangeNotifier {
  SchoolWorkspace() {
    _seedFromWebsiteAlgorithm();
  }

  static const List<String> _maleFirst = [
    'Juma', 'Baraka', 'Emmanuel', 'Hamisi', 'Said', 'Yusuf', 'Daudi',
    'Ally', 'Mussa', 'Ibrahim', 'Godfrey', 'Patrick', 'Augustino',
    'Frank', 'Deogratius', 'Shabani', 'Rashid', 'Jackson', 'Edward', 'Castro',
  ];

  static const List<String> _femaleFirst = [
    'Neema', 'Zainab', 'Asha', 'Mwanaisha', 'Grace', 'Happiness', 'Faraja',
    'Fatuma', 'Agnes', 'Veronica', 'Esther', 'Upendo', 'Consolata',
    'Beatrice', 'Salma', 'Rehema', 'Tumaini', 'Lightness', 'Magreth', 'Joyce',
  ];

  static const List<String> _lastNames = [
    'Mushi', 'Kessy', 'Mwakalinga', 'Komba', 'Shayo', 'Mbwambo', 'Kimaro',
    'Mallya', 'Mrema', 'Lyimo', 'Ndosi', 'Kilonzo', 'Mapunda', 'Chuma',
    'Ngowi', 'Masawe', 'Materu', 'Sanga', 'Massawe', 'Mwangosi', 'Temba',
    'Urio', 'Minja', 'Swai', 'Mosha', 'Kivuyo', 'Laizer', 'Sanare',
  ];

  static const List<String> attendanceSessions = <String>[
    'Morning 07:30',
    'Afternoon 14:00',
    'Evening Prep',
  ];
  static const List<String> formLevels = <String>['Form 1', 'Form 2', 'Form 3', 'Form 4'];
  static const List<String> streamNames = <String>['A', 'B', 'C'];
  static const List<String> weekDays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
  ];

  DemoRoleAccount _authenticatedStaff = SchoolProfile.demoRoles.first;
  DemoRoleAccount _activeStaff = SchoolProfile.demoRoles.first;
  final List<Learner> _learners = <Learner>[];
  final Map<String, LearnerExtra> _extras = <String, LearnerExtra>{};
  final Map<String, Uint8List> _photos = <String, Uint8List>{};
  final Map<String, Map<String, int>> _scores = <String, Map<String, int>>{};
  final Map<String, String> _attendance = <String, String>{};
  final Map<String, Map<String, String>> _attendanceBySession =
      <String, Map<String, String>>{
    'Morning 07:30': <String, String>{},
    'Afternoon 14:00': <String, String>{},
    'Evening Prep': <String, String>{},
  };
  final List<FeeTransaction> _transactions = <FeeTransaction>[];
  final List<SchoolAsset> _assets = <SchoolAsset>[];
  final List<CanteenSale> _canteenSales = <CanteenSale>[];
  final List<PettyCashExpense> _pettyCash = <PettyCashExpense>[];
  final List<SchoolAnnouncement> _announcements = <SchoolAnnouncement>[];
  final List<AuditEntry> _auditTrail = <AuditEntry>[];
  final List<StaffMember> _staff = <StaffMember>[];
  final List<ExamSession> _examSessions = <ExamSession>[];
  final List<LibraryItem> _libraryItems = <LibraryItem>[];
  final List<SchoolClub> _clubs = <SchoolClub>[];
  final List<TodLogEntry> _todLogs = <TodLogEntry>[];
  final List<LearnerConductNote> _conductNotes = <LearnerConductNote>[];
  final Map<String, String> _classTeacherRemarks = <String, String>{};
  final List<FoodStockItem> _foodStock = <FoodStockItem>[];
  final List<FoodSupplierDelivery> _foodDeliveries = <FoodSupplierDelivery>[];
  final List<MealServiceLog> _mealLogs = <MealServiceLog>[];
  final List<FoodIssueRecord> _foodIssues = <FoodIssueRecord>[];
  final List<WeeklyMenuDay> _weeklyMenu = <WeeklyMenuDay>[];
  final List<PhysicalBook> _physicalBooks = <PhysicalBook>[];
  final List<BookLoan> _bookLoans = <BookLoan>[];
  final List<CampusFacility> _facilities = <CampusFacility>[];
  final List<MaintenanceTicket> _maintenanceTickets = <MaintenanceTicket>[];
  final List<SickBayVisit> _sickBayVisits = <SickBayVisit>[];
  final List<GatePassRecord> _gatePasses = <GatePassRecord>[];
  final List<DormInspectionEntry> _dormInspections = <DormInspectionEntry>[];
  final Map<String, String> _boarderRooms = <String, String>{};
  final Map<String, String> _busBoarding = <String, String>{};
  final Map<String, String> _routeTripStatus = <String, String>{};
  final Map<String, List<SampleLesson>> _timetableByKey = <String, List<SampleLesson>>{};
  LibraryItem? _aiPaperContext;
  String _activeTerm = 'Term 2';
  String _activeExamType = 'Annual';
  String _activeAcademicYear = '2026';
  bool _isSandboxTester = false;
  String _sandboxVisitorName = '';
  String _sandboxVisitorEmail = '';
  bool _isPitchCustomized = false;
  Uint8List? _customLogoBytes;
  bool _teacherIsAcademicMaster = false;
  bool _demoModulesEnabled = true;
  String _aiSubjectSpecialty = '';

  SchoolRepository? _liveRepo;
  SyncStatus _syncStatus = SyncStatus.demo;
  SchoolIdentity _identity = SchoolIdentity.fallback;
  List<HostelWing> _hostels = List<HostelWing>.of(SchoolProfile.hostels);
  List<TransportRoute> _routes = List<TransportRoute>.of(SchoolProfile.routes);
  final Set<String> _teachingAssignments = <String>{};
  String? _lastSyncError;
  final List<StreamSubscription<dynamic>> _coreSubs = <StreamSubscription<dynamic>>[];
  final List<StreamSubscription<dynamic>> _roleSubs = <StreamSubscription<dynamic>>[];
  StreamSubscription<Map<String, Map<String, int>>>? _gradesSub;
  final Set<String> _seenAnnouncementIds = <String>{};
  bool _announcementsInitialized = false;
  final Set<String> _seenTransactionIds = <String>{};
  bool _transactionsInitialized = false;
  void Function(String title, String body)? onLiveNotification;
  bool _disposed = false;

  bool get isLive => _liveRepo != null;
  SyncStatus get syncStatus => _syncStatus;
  SchoolIdentity get identity => _identity;
  List<HostelWing> get hostels => List.unmodifiable(_hostels);
  List<TransportRoute> get routes => List.unmodifiable(_routes);
  Set<String> get teachingAssignments => Set.unmodifiable(_teachingAssignments);
  String? get lastSyncError => _lastSyncError;

  DemoRoleAccount get authenticatedStaff => _authenticatedStaff;
  DemoRoleAccount get activeStaff => _activeStaff;
  bool get isActualAdmin => _authenticatedStaff.role == 'ADMIN';
  bool get canPreviewRoles => !isLive || isActualAdmin;
  bool get isPreviewingRole =>
      isActualAdmin && _activeStaff.role != _authenticatedStaff.role;
  RoleAccess get access => RoleAccess.forRole(_activeStaff.role);
  List<StaffMember> get staffRoster => List.unmodifiable(_staff);
  int get activeStaffCount => _staff.where((s) => s.active).length;
  List<Learner> get learners => List.unmodifiable(_learners);
  List<FeeTransaction> get transactions => List.unmodifiable(_transactions);
  List<SchoolAsset> get assets => List.unmodifiable(_assets);
  List<CanteenSale> get canteenSales => List.unmodifiable(_canteenSales);
  List<PettyCashExpense> get pettyCash => List.unmodifiable(_pettyCash);
  List<SchoolAnnouncement> get announcements => List.unmodifiable(_announcements);
  List<AuditEntry> get auditTrail => List.unmodifiable(_auditTrail);
  int get unreadAnnouncements => _announcements.where((a) => a.unread).length;
  String get activeTerm => _activeTerm;
  String get activeExamType => _activeExamType;
  String get activeAcademicYear => _activeAcademicYear;
  List<ExamSession> get examSessions => List.unmodifiable(_examSessions);
  List<LibraryItem> get libraryItems => List.unmodifiable(_libraryItems);
  List<SchoolClub> get clubs => List.unmodifiable(_clubs);
  List<TodLogEntry> get todLogs => List.unmodifiable(_todLogs);
  List<LearnerConductNote> get conductNotes => List.unmodifiable(_conductNotes);
  List<FoodStockItem> get foodStock => List.unmodifiable(_foodStock);
  List<FoodSupplierDelivery> get foodDeliveries => List.unmodifiable(_foodDeliveries);
  List<MealServiceLog> get mealLogs => List.unmodifiable(_mealLogs);
  List<FoodIssueRecord> get foodIssues => List.unmodifiable(_foodIssues);
  List<WeeklyMenuDay> get weeklyMenu => List.unmodifiable(_weeklyMenu);
  List<PhysicalBook> get physicalBooks => List.unmodifiable(_physicalBooks);
  List<BookLoan> get bookLoans => List.unmodifiable(_bookLoans);
  List<CampusFacility> get facilities => List.unmodifiable(_facilities);
  List<MaintenanceTicket> get maintenanceTickets => List.unmodifiable(_maintenanceTickets);
  List<SickBayVisit> get sickBayVisits => List.unmodifiable(_sickBayVisits);
  List<GatePassRecord> get gatePasses => List.unmodifiable(_gatePasses);
  List<DormInspectionEntry> get dormInspections => List.unmodifiable(_dormInspections);
  bool get demoModulesEnabled => _demoModulesEnabled;
  String get activeSubjectSpecialty {
    if (_aiSubjectSpecialty.isNotEmpty) return _aiSubjectSpecialty;
    if (_activeStaff.subjectSpecialty.isNotEmpty) return _activeStaff.subjectSpecialty;
    return switch (_activeStaff.role) {
      'ADMIN' => 'School Administration',
      'BURSAR' || 'ACCOUNTANT' => 'Finance & Accounts',
      'HOSTEL' => 'Boarding & Welfare',
      'TRANSPORT' => 'School Transport',
      'CANTEEN' => 'Food, Rations & Suppliers',
      'TEACHER' => 'Physics & Mathematics',
      _ => 'General',
    };
  }

  void setAiSubjectSpecialty(String specialty) {
    final clean = specialty.trim();
    if (_aiSubjectSpecialty == clean) return;
    _aiSubjectSpecialty = clean;
    notifyListeners();
  }

  List<StaffMember> get subjectTeachers => _staff
      .where((s) => s.active && (s.role == 'TEACHER' || s.subjectSpecialty.isNotEmpty))
      .toList();

  StaffMember? defaultTeacherForSubject(String subject) {
    final lower = subject.toLowerCase();
    for (final s in _staff) {
      if (!s.active || s.role != 'TEACHER') continue;
      if (s.subjectSpecialty.toLowerCase() == lower ||
          s.title.toLowerCase().contains(lower)) {
        return s;
      }
    }
    for (final s in SchoolProfile.staffRoster) {
      if (s.role == 'TEACHER' &&
          (s.subjectSpecialty.toLowerCase() == lower ||
              s.title.toLowerCase().contains(lower))) {
        return s;
      }
    }
    return null;
  }

  /// Wipes local pitch/demo operational records so a newly onboarded school
  /// client starts with a clean production slate (Admin only).
  void wipeOperationalDemoData() {
    _demoModulesEnabled = false;
    _foodStock.clear();
    _foodDeliveries.clear();
    _mealLogs.clear();
    _foodIssues.clear();
    _weeklyMenu.clear();
    _physicalBooks.clear();
    _bookLoans.clear();
    _facilities.clear();
    _maintenanceTickets.clear();
    _sickBayVisits.clear();
    _gatePasses.clear();
    _dormInspections.clear();
    _clubs.clear();
    _todLogs.clear();
    _conductNotes.clear();
    _logAudit('Wiped operational demo data', 'Clean production client slate enabled');
    notifyListeners();
  }

  /// Restores realistic Tanzanian operational demo data across Food/Fuel/Menu,
  /// Physical TIE Library, Facilities, Sick Bay, Gate Pass, Hostels & Timetables.
  void restoreOperationalDemoData() {
    _demoModulesEnabled = true;
    _seedOperationalDemoModules();
    _logAudit('Restored operational demo data', 'Pitch & showcase data active');
    notifyListeners();
  }
  int get openMaintenanceCount =>
      _maintenanceTickets.where((t) => t.status != 'Fixed').length;
  int get activeBookLoansCount =>
      _bookLoans.where((l) => l.status == 'Borrowed').length;
  int get activeSickBayCount =>
      _sickBayVisits.where((v) => v.disposition == 'Resting').length;
  int get activeGateOutCount =>
      _gatePasses.where((g) => g.status == 'Checked Out').length;
  int get lowFoodStockCount => _foodStock.where((s) => s.isLowStock).length;
  double get totalFoodSpendTzs =>
      _foodDeliveries.fold<double>(0, (sum, d) => sum + d.totalCostTzs);
  double get pendingFoodInvoicesTzs => _foodDeliveries
      .where((d) => d.status != 'Paid')
      .fold<double>(0, (sum, d) => sum + d.totalCostTzs);
  LibraryItem? get aiPaperContext => _aiPaperContext;
  bool get isSandboxTester => _isSandboxTester;
  String get sandboxVisitorName => _sandboxVisitorName;
  String get sandboxVisitorEmail => _sandboxVisitorEmail;
  bool get isPitchCustomized => _isPitchCustomized;
  Uint8List? get customLogoBytes => _customLogoBytes;
  bool get isAcademicMaster =>
      _activeStaff.role == 'ADMIN' || _teacherIsAcademicMaster;

  void setTeacherAcademicMasterMode(bool value) {
    if (_teacherIsAcademicMaster == value) return;
    _teacherIsAcademicMaster = value;
    notifyListeners();
  }

  /// Subject teachers can only edit marks & attach past exams for their own
  /// assigned subjects unless they are Admin or toggled as Academic Master.
  bool canEditSubjectFor(String className, String subject) {
    if (isAcademicMaster) return true;
    if (!access.canViewAcademics) return false;
    final assigned = teacherDutyProfile.assignedSubjects;
    return assigned.any((s) => s.subject == subject);
  }

  Set<String> get allowedTeacherSubjects {
    if (isAcademicMaster) return NectaGrading.subjects.toSet();
    return teacherDutyProfile.assignedSubjects.map((s) => s.subject).toSet();
  }

  TeacherDutyProfile get teacherDutyProfile {
    if (_activeStaff.role == 'TEACHER') {
      return const TeacherDutyProfile(
        classTeacherClass: 'Form 4',
        classTeacherStream: 'A',
        dutyTitle: 'Class Teacher (Form 4A) · Science Master · TOD Week 8',
        assignedSubjects: <TeacherSubjectLoad>[
          TeacherSubjectLoad(className: 'Form 4', subject: 'Physics', periodsPerWeek: 6),
          TeacherSubjectLoad(className: 'Form 3', subject: 'Mathematics', periodsPerWeek: 6),
          TeacherSubjectLoad(className: 'Form 2', subject: 'Physics', periodsPerWeek: 4),
        ],
      );
    }
    return const TeacherDutyProfile(
      classTeacherClass: 'Form 4',
      classTeacherStream: 'A',
      dutyTitle: 'Head Master Supervision · All Classes, Clubs & TOD Log',
      assignedSubjects: <TeacherSubjectLoad>[
        TeacherSubjectLoad(className: 'Form 4', subject: 'Physics', periodsPerWeek: 6),
        TeacherSubjectLoad(className: 'Form 4', subject: 'Mathematics', periodsPerWeek: 6),
        TeacherSubjectLoad(className: 'Form 3', subject: 'Chemistry', periodsPerWeek: 5),
      ],
    );
  }

  String get activeExamSessionId =>
      '${_activeAcademicYear}_${_activeTerm.toLowerCase().replaceAll(' ', '')}_${_activeExamType.toLowerCase().replaceAll('-', '').replaceAll(' ', '')}';

  ExamSession get activeExamSession {
    for (final s in _examSessions) {
      if (s.academicYear == _activeAcademicYear &&
          s.term == _activeTerm &&
          s.examType == _activeExamType) {
        return s;
      }
    }
    return ExamSession(
      id: activeExamSessionId,
      academicYear: _activeAcademicYear,
      term: _activeTerm,
      examType: _activeExamType,
      status: 'open_entry',
      title: '$_activeTerm $_activeExamType Examinations $_activeAcademicYear',
    );
  }

  bool get isActiveExamLocked => activeExamSession.status == 'locked';

  /// Connects [SchoolWorkspace] to a live [SchoolRepository] and starts
  /// role-scoped real-time two-way sync. Returns the resolved staff profile,
  /// or null if the signed-in account is missing/inactive in Firestore.
  Future<DemoRoleAccount?> attachLiveRepository(
    SchoolRepository repo, {
    required String uid,
    String? email,
    bool emailVerified = false,
  }) async {
    await detachLiveRepository(reseedDemo: false);
    _liveRepo = repo;
    _syncStatus = SyncStatus.syncing;
    _lastSyncError = null;
    _clearAllData();
    _hostels = <HostelWing>[];
    _routes = <TransportRoute>[];
    if (_demoModulesEnabled) {
      _seedOperationalDemoModules();
    }
    notifyListeners();

    _coreSubs.add(
      repo.syncStatus.listen((next) {
        if (_disposed || _liveRepo != repo) return;
        _syncStatus = next;
        notifyListeners();
      }),
    );

    final resolved = Completer<DemoRoleAccount?>();
    String? subscribedRole;

    _coreSubs.add(
      repo
          .watchCurrentStaff(uid, email: email, emailVerified: emailVerified)
          .listen(
        (account) {
          if (_disposed || _liveRepo != repo) return;
          if (account == null) {
            _lastSyncError =
                'Your account (${email ?? uid}) is not on this school\'s active staff register.';
            if (!resolved.isCompleted) resolved.complete(null);
            unawaited(detachLiveRepository(reseedDemo: false, clearError: false));
            return;
          }

          _authenticatedStaff = account;
          if (account.role != 'ADMIN' || !isPreviewingRole) {
            _activeStaff = account;
          }
          _lastSyncError = null;
          if (subscribedRole != account.role) {
            subscribedRole = account.role;
            _subscribeForRole(repo, uid, account.role);
          }
          if (!resolved.isCompleted) resolved.complete(account);
          notifyListeners();
        },
        onError: (Object error) {
          if (_disposed || _liveRepo != repo) return;
          _lastSyncError = 'Could not verify staff access ($error).';
          _syncStatus = SyncStatus.error;
          if (!resolved.isCompleted) resolved.complete(null);
          notifyListeners();
        },
      ),
    );

    return resolved.future;
  }

  void _subscribeForRole(SchoolRepository repo, String uid, String role) {
    for (final sub in _roleSubs) {
      unawaited(sub.cancel());
    }
    _roleSubs.clear();
    unawaited(_gradesSub?.cancel());
    _gradesSub = null;

    final roleAccess = RoleAccess.forRole(role);
    final todayIso = DateTime.now().toIso8601String().split('T').first;

    void onStreamError(Object error) {
      if (_disposed || _liveRepo != repo) return;
      _lastSyncError = error.toString();
      _syncStatus = SyncStatus.error;
      notifyListeners();
    }

    // The physical TIE register. In live mode it is the school's, in demo mode
    // it is the seeded one; either way the screens read the same two lists.
    _roleSubs.add(
      repo.watchPhysicalBooks().listen((books) {
        if (_disposed || _liveRepo != repo) return;
        _physicalBooks
          ..clear()
          ..addAll(books);
        // Availability is derived, never trusted from the book row, so a loan
        // returned on another device shows up here as shelf stock again.
        _recomputeAvailableCopies();
        notifyListeners();
      }, onError: onStreamError),
    );

    _roleSubs.add(
      repo.watchBookLoans().listen((loans) {
        if (_disposed || _liveRepo != repo) return;
        _bookLoans
          ..clear()
          ..addAll(loans);
        _recomputeAvailableCopies();
        notifyListeners();
      }, onError: onStreamError),
    );

    _roleSubs.add(
      repo.watchIdentity().listen((id) {
        if (_disposed || _liveRepo != repo) return;
        _identity = id;
        ShulePdfService.activeIdentity = id;
        notifyListeners();
      }, onError: onStreamError),
    );

    _roleSubs.add(
      repo.watchStudents().listen((records) {
        if (_disposed || _liveRepo != repo) return;
        _learners
          ..clear()
          ..addAll(records.map((r) => r.learner));
        _extras.clear();
        for (final r in records) {
          _extras[r.learner.id] = r.extra;
          if (r.learner.attendanceStatus.isNotEmpty) {
            _attendance[r.learner.id] = r.learner.attendanceStatus;
            _attendanceBySession['Morning 07:30']![r.learner.id] = r.learner.attendanceStatus;
            _attendanceBySession['Afternoon 14:00']!.putIfAbsent(
              r.learner.id,
              () => r.learner.attendanceStatus,
            );
            _attendanceBySession['Evening Prep']!.putIfAbsent(
              r.learner.id,
              () => r.learner.attendanceStatus,
            );
          }
        }
        if (_demoModulesEnabled) {
          _seedStudentLinkedDemoModules();
        }
        notifyListeners();
      }, onError: onStreamError),
    );

    if (roleAccess.canViewAcademics) {
      _roleSubs.add(
        repo.watchAttendanceForDate(todayIso).listen((attMap) {
          if (_disposed || _liveRepo != repo) return;
          for (final entry in attMap.entries) {
            _attendance[entry.key] = entry.value;
          }
          notifyListeners();
        }, onError: onStreamError),
      );
      _subscribeGrades(repo, onStreamError);
      if (role.toUpperCase() == 'TEACHER') {
        _roleSubs.add(
          repo.watchTeachingAssignments(uid).listen((set) {
            if (_disposed || _liveRepo != repo) return;
            _teachingAssignments
              ..clear()
              ..addAll(set);
            notifyListeners();
          }, onError: onStreamError),
        );
      }
    }

    if (roleAccess.canViewFinance) {
      _roleSubs.add(
        repo.watchTransactions().listen((txs) {
          if (_disposed || _liveRepo != repo) return;
          if (_transactionsInitialized) {
            for (final tx in txs) {
              if (_seenTransactionIds.add(tx.id) &&
                  !tx.recordedBy.toLowerCase().contains(_activeStaff.fullName.toLowerCase())) {
                onLiveNotification?.call(
                  'Fee payment · ${tx.studentName}',
                  'TZS ${tx.amount.round()} via ${tx.paymentMethod}',
                );
              }
            }
          } else {
            for (final tx in txs) {
              _seenTransactionIds.add(tx.id);
            }
            _transactionsInitialized = true;
          }
          _transactions
            ..clear()
            ..addAll(txs);
          notifyListeners();
        }, onError: onStreamError),
      );
      _roleSubs.add(
        repo.watchPettyCash().listen((expenses) {
          if (_disposed || _liveRepo != repo) return;
          _pettyCash
            ..clear()
            ..addAll(expenses);
          notifyListeners();
        }, onError: onStreamError),
      );
    }

    if (roleAccess.canViewInventory) {
      _roleSubs.add(
        repo.watchAssets().listen((list) {
          if (_disposed || _liveRepo != repo) return;
          _assets
            ..clear()
            ..addAll(list);
          notifyListeners();
        }, onError: onStreamError),
      );
    }

    if (roleAccess.canViewHostels) {
      _roleSubs.add(
        repo.watchHostels().listen((list) {
          if (_disposed || _liveRepo != repo) return;
          _hostels = list;
          notifyListeners();
        }, onError: onStreamError),
      );
    }

    if (roleAccess.canViewTransport) {
      _roleSubs.add(
        repo.watchRoutes().listen((list) {
          if (_disposed || _liveRepo != repo) return;
          _routes = list;
          notifyListeners();
        }, onError: onStreamError),
      );
    }

    if (roleAccess.canViewCanteen) {
      _roleSubs.add(
        repo.watchCanteenSales().listen((list) {
          if (_disposed || _liveRepo != repo) return;
          _canteenSales
            ..clear()
            ..addAll(list);
          notifyListeners();
        }, onError: onStreamError),
      );
    }

    if (roleAccess.canManageStaff ||
        roleAccess.canViewAcademics ||
        roleAccess.canViewFinance) {
      _roleSubs.add(
        repo.watchStaff().listen((list) {
          if (_disposed || _liveRepo != repo) return;
          _staff
            ..clear()
            ..addAll(list);
          notifyListeners();
        }, onError: onStreamError),
      );
    }

    if (roleAccess.canViewAudit) {
      _roleSubs.add(
        repo.watchAudit().listen((list) {
          if (_disposed || _liveRepo != repo) return;
          _auditTrail
            ..clear()
            ..addAll(list);
          notifyListeners();
        }, onError: onStreamError),
      );
    }

    _roleSubs.add(
      repo.watchAnnouncements().listen((list) {
        if (_disposed || _liveRepo != repo) return;
        if (_announcementsInitialized) {
          for (final item in list) {
            if (_seenAnnouncementIds.add(item.id) &&
                item.createdByUid != _activeStaff.uid) {
              onLiveNotification?.call(
                '${item.title} · ${item.audience}',
                item.body,
              );
            }
          }
        } else {
          for (final item in list) {
            _seenAnnouncementIds.add(item.id);
          }
          _announcementsInitialized = true;
        }
        _announcements
          ..clear()
          ..addAll(list);
        notifyListeners();
      }, onError: onStreamError),
    );

    _roleSubs.add(
      repo.watchExamSessions().listen((sessions) {
        if (_disposed || _liveRepo != repo) return;
        _examSessions
          ..clear()
          ..addAll(sessions);
        notifyListeners();
      }, onError: onStreamError),
    );

    _roleSubs.add(
      repo.watchLibraryItems().listen((items) {
        if (_disposed || _liveRepo != repo) return;
        _libraryItems
          ..clear()
          ..addAll(items);
        notifyListeners();
      }, onError: onStreamError),
    );
  }

  void _subscribeGrades(
    SchoolRepository repo,
    void Function(Object error) onStreamError,
  ) {
    unawaited(_gradesSub?.cancel());
    _gradesSub = repo
        .watchGrades(
          term: _activeTerm,
          examType: _activeExamType,
          academicYear: _activeAcademicYear,
        )
        .listen((gradeMap) {
      if (_disposed || _liveRepo != repo) return;
      _scores
        ..clear()
        ..addAll(gradeMap);
      notifyListeners();
    }, onError: onStreamError);
  }

  /// Tears down all active live Firestore stream subscriptions and optionally
  /// restores the offline sample dataset.
  Future<void> detachLiveRepository({
    bool reseedDemo = true,
    bool clearError = true,
  }) async {
    await _gradesSub?.cancel();
    _gradesSub = null;
    for (final sub in _roleSubs) {
      await sub.cancel();
    }
    _roleSubs.clear();
    for (final sub in _coreSubs) {
      await sub.cancel();
    }
    _coreSubs.clear();

    _liveRepo?.dispose();
    _liveRepo = null;
    _teachingAssignments.clear();
    _identity = SchoolIdentity.fallback;
    ShulePdfService.activeIdentity = _identity;
    _customLogoBytes = null;
    ShulePdfService.activeLogoBytes = null;
    ShuleLogoMark.customLogoBytes = null;
    _isSandboxTester = false;
    _sandboxVisitorName = '';
    _sandboxVisitorEmail = '';
    _isPitchCustomized = false;
    _syncStatus = SyncStatus.demo;
    if (clearError) {
      _lastSyncError = null;
    }
    _clearAllData();

    if (reseedDemo) {
      _hostels = List<HostelWing>.of(SchoolProfile.hostels);
      _routes = List<TransportRoute>.of(SchoolProfile.routes);
      _authenticatedStaff = SchoolProfile.demoRoles.first;
      _activeStaff = SchoolProfile.demoRoles.first;
      _seedFromWebsiteAlgorithm();
    } else {
      _authenticatedStaff = SchoolProfile.demoRoles.first;
      _activeStaff = SchoolProfile.demoRoles.first;
    }
    if (!_disposed) notifyListeners();
  }

  void _clearAllData() {
    _learners.clear();
    _extras.clear();
    _photos.clear();
    _scores.clear();
    _attendance.clear();
    for (final m in _attendanceBySession.values) {
      m.clear();
    }
    _transactions.clear();
    _assets.clear();
    _canteenSales.clear();
    _pettyCash.clear();
    _announcements.clear();
    _auditTrail.clear();
    _staff.clear();
    _examSessions.clear();
    _libraryItems.clear();
    _clubs.clear();
    _todLogs.clear();
    _conductNotes.clear();
    _classTeacherRemarks.clear();
    _foodStock.clear();
    _foodDeliveries.clear();
    _mealLogs.clear();
    _foodIssues.clear();
    _weeklyMenu.clear();
    _physicalBooks.clear();
    _bookLoans.clear();
    _facilities.clear();
    _maintenanceTickets.clear();
    _sickBayVisits.clear();
    _gatePasses.clear();
    _dormInspections.clear();
    _boarderRooms.clear();
    _busBoarding.clear();
    _routeTripStatus.clear();
    _timetableByKey.clear();
    _aiPaperContext = null;
    _seenAnnouncementIds.clear();
    _announcementsInitialized = false;
    _seenTransactionIds.clear();
    _transactionsInitialized = false;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_gradesSub?.cancel());
    _gradesSub = null;
    for (final sub in _roleSubs) {
      unawaited(sub.cancel());
    }
    _roleSubs.clear();
    for (final sub in _coreSubs) {
      unawaited(sub.cancel());
    }
    _coreSubs.clear();
    _liveRepo?.dispose();
    _liveRepo = null;
    super.dispose();
  }

  void _runLiveWrite(Future<void> Function(SchoolRepository repo) task) {
    final repo = _liveRepo;
    if (repo == null) return;
    unawaited(
      task(repo).catchError((Object error) {
        if (_disposed || _liveRepo != repo) return;
        _lastSyncError = error.toString();
        _syncStatus = SyncStatus.error;
        notifyListeners();
      }),
    );
  }

  void setActiveStaff(DemoRoleAccount role) {
    _authenticatedStaff = role;
    _activeStaff = role;
    _logAudit('Switched active session role', '${role.label} (${role.email})');
    notifyListeners();
  }

  /// Lets a signed-in Administrator preview how the app and 5-tab navigation
  /// look for any other staff role without disconnecting live Firestore data.
  void previewAsRole(DemoRoleAccount role) {
    if (!canPreviewRoles) return;
    if (role.role == _authenticatedStaff.role) {
      _activeStaff = _authenticatedStaff;
    } else {
      _activeStaff = role;
    }
    _logAudit('Admin role preview', 'Viewing workspace as ${role.label}');
    notifyListeners();
  }

  /// Returns an Administrator from a role preview back to their live Admin desk.
  void resetRolePreview() {
    if (_activeStaff == _authenticatedStaff) return;
    _activeStaff = _authenticatedStaff;
    notifyListeners();
  }

  /// Admin people-management: add a new staff account (and pre-authorize their
  /// Google / Email role invite) and log to audit trail.
  StaffMember addStaffMember({
    required String fullName,
    required String role,
    required String department,
    required String title,
    required String email,
    required String phone,
    String subjectSpecialty = '',
  }) {
    final nextNum = _staff.length + 1;
    final member = StaffMember(
      id: 'staff-${nextNum.toString().padLeft(3, '0')}',
      staffNo: 'ALT-STF-2026-${nextNum.toString().padLeft(3, '0')}',
      fullName: fullName.trim().toUpperCase(),
      role: role.toUpperCase(),
      department: department.trim(),
      title: title.trim(),
      email: email.trim().toLowerCase(),
      phone: phone.trim(),
      active: true,
      subjectSpecialty: subjectSpecialty.trim(),
    );
    _staff.insert(0, member);
    _logAudit(
      'Authorized staff account',
      '${member.fullName} (${member.role}${member.subjectSpecialty.isNotEmpty ? ' · ${member.subjectSpecialty}' : ''} · ${member.email})',
    );
    notifyListeners();
    _runLiveWrite((repo) => repo.addStaffMember(member));
    return member;
  }

  /// Admin people-management: reassign a staff member's role & department.
  void updateStaffRole({
    required String staffId,
    required String role,
    required String department,
    String? title,
  }) {
    final idx = _staff.indexWhere((s) => s.id == staffId);
    if (idx == -1) return;
    final current = _staff[idx];
    final nextRole = role.toUpperCase();
    _staff[idx] = current.copyWith(
      role: nextRole,
      department: department.trim(),
      title: title ?? current.title,
    );
    _logAudit('Updated staff role', '${current.fullName} -> $nextRole ($department)');
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.updateStaffRole(
        staffId: staffId,
        previousRole: current.role,
        nextRole: nextRole,
        department: department,
        reason: 'Updated via Shule Altra mobile staff desk',
        actorUid: _activeStaff.uid,
        title: title,
      ),
    );
  }

  /// Admin people-management: suspend or reactivate a staff account.
  void toggleStaffStatus(String staffId) {
    final idx = _staff.indexWhere((s) => s.id == staffId);
    if (idx == -1) return;
    final current = _staff[idx];
    final nextActive = !current.active;
    _staff[idx] = current.copyWith(active: nextActive);
    _logAudit(
      nextActive ? 'Reactivated staff account' : 'Suspended staff account',
      '${current.fullName} (${current.staffNo})',
    );
    notifyListeners();
    _runLiveWrite((repo) => repo.toggleStaffStatus(staffId: staffId, active: nextActive));
  }

  LearnerExtra extraFor(String learnerId) =>
      _extras[learnerId] ??
      const LearnerExtra(
        expectedFee: 450000,
        arrears: 0,
        totalPaid: 0,
        conductPoints: 90,
        hostel: '',
        route: '',
        lastAttendanceUpdate: '08:15',
        gender: 'Female',
      );

  Uint8List? photoFor(String learnerId) => _photos[learnerId];

  void setLearnerPhoto(String learnerId, Uint8List bytes) {
    _photos[learnerId] = bytes;
    _logAudit('Updated passport photo', learnerId);
    notifyListeners();
    _runLiveWrite((repo) => repo.uploadStudentPhoto(studentId: learnerId, bytes: bytes));
  }

  String attendanceFor(String learnerId, {String? session}) {
    final sess = session ?? 'Morning 07:30';
    final sessionMap = _attendanceBySession[sess];
    if (sessionMap != null && sessionMap.containsKey(learnerId)) {
      return sessionMap[learnerId]!;
    }
    return _attendance[learnerId] ?? 'Present';
  }

  /// Smart truancy ("Mkwepa Vipindi") detector: learner checked in during
  /// Morning 07:30 (Present or Late) but vanished in Afternoon or Evening Prep.
  bool isTruant(String learnerId) {
    final morning = attendanceFor(learnerId, session: 'Morning 07:30');
    if (morning == 'Absent') return false;
    final afternoon = attendanceFor(learnerId, session: 'Afternoon 14:00');
    final evening = attendanceFor(learnerId, session: 'Evening Prep');
    return afternoon == 'Absent' || evening == 'Absent';
  }

  List<Learner> get truantLearners => _learners.where((l) => isTruant(l.id)).toList();
  int get truantCount => _learners.where((l) => isTruant(l.id)).length;

  int presentCountFor(String session) =>
      _learners.where((l) => attendanceFor(l.id, session: session) == 'Present').length;
  int lateCountFor(String session) =>
      _learners.where((l) => attendanceFor(l.id, session: session) == 'Late').length;
  int absentCountFor(String session) =>
      _learners.where((l) => attendanceFor(l.id, session: session) == 'Absent').length;
  double attendanceRateFor(String session) => _learners.isEmpty
      ? 0
      : ((presentCountFor(session) + lateCountFor(session)) / _learners.length) * 100;

  void setAttendance(
    String learnerId,
    String status, {
    String session = 'Morning 07:30',
  }) {
    (_attendanceBySession[session] ??= <String, String>{})[learnerId] = status;
    if (session == 'Morning 07:30') {
      _attendance[learnerId] = status;
    }
    final idx = _learners.indexWhere((row) => row.id == learnerId);
    Learner? updated;
    if (idx != -1) {
      final current = _learners[idx];
      if (session == 'Morning 07:30') {
        updated = Learner(
          id: current.id,
          name: current.name,
          className: current.className,
          status: current.status,
          guardianName: current.guardianName,
          guardianPhone: current.guardianPhone,
          guardianEmail: current.guardianEmail,
          balance: current.balance,
          type: current.type,
          stream: current.stream,
          attendanceStatus: status,
          photoUrl: current.photoUrl,
        );
        _learners[idx] = updated;
      } else {
        updated = current;
      }
      _logAudit('Marked attendance $status ($session)', '${current.name} (${current.id})');
    }
    notifyListeners();
    if (updated != null && session == 'Morning 07:30') {
      final todayIso = DateTime.now().toIso8601String().split('T').first;
      final target = updated;
      _runLiveWrite(
        (repo) => repo.markAttendance(
          studentId: target.id,
          studentName: target.name,
          className: target.className,
          isoDate: todayIso,
          status: status,
          recordedBy: _activeStaff.fullName,
        ),
      );
    }
  }

  void markClassPresent(
    String className, {
    String session = 'Morning 07:30',
    String stream = 'All',
  }) {
    var count = 0;
    final targets = <Learner>[];
    final sessionMap = _attendanceBySession[session] ??= <String, String>{};
    for (var i = 0; i < _learners.length; i++) {
      final row = _learners[i];
      final matchClass = className == 'All' || row.className == className;
      final matchStream = stream == 'All' || row.stream == stream;
      if (matchClass && matchStream) {
        sessionMap[row.id] = 'Present';
        if (session == 'Morning 07:30') {
          _attendance[row.id] = 'Present';
          final next = Learner(
            id: row.id,
            name: row.name,
            className: row.className,
            status: row.status,
            guardianName: row.guardianName,
            guardianPhone: row.guardianPhone,
            guardianEmail: row.guardianEmail,
            balance: row.balance,
            type: row.type,
            stream: row.stream,
            attendanceStatus: 'Present',
            photoUrl: row.photoUrl,
          );
          _learners[i] = next;
          targets.add(next);
        }
        count++;
      }
    }
    _logAudit(
      'Marked matching present ($session)',
      '$className${stream != 'All' ? ' Stream $stream' : ''} ($count learners)',
    );
    notifyListeners();
    if (targets.isNotEmpty && session == 'Morning 07:30') {
      final todayIso = DateTime.now().toIso8601String().split('T').first;
      _runLiveWrite(
        (repo) => repo.markClassPresent(
          targets: targets,
          isoDate: todayIso,
          recordedBy: _activeStaff.fullName,
        ),
      );
    }
  }

  /* ------------------------------------------------------------------------ */
  /*  Hostel Warden Management (Room Allocation, Transfers & Inspections)     */
  /* ------------------------------------------------------------------------ */

  String boarderRoomFor(String learnerId) {
    final explicit = _boarderRooms[learnerId];
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final fromExtra = extraFor(learnerId).hostelRoom;
    if (fromExtra.isNotEmpty) return fromExtra;
    final hash = learnerId.hashCode.abs();
    final room = (hash % 18) + 1;
    final bed = (hash % 4) + 1;
    return 'Room ${room.toString().padLeft(2, '0')} · Bed $bed';
  }

  List<Learner> boardersInWing(String wingName) => _learners
      .where((l) => l.type == 'Boarder' && extraFor(l.id).hostel == wingName)
      .toList();

  void transferBoarderHostel({
    required String learnerId,
    required String targetHostel,
    String? roomNumber,
  }) {
    final idx = _learners.indexWhere((l) => l.id == learnerId);
    if (idx == -1) return;
    final learner = _learners[idx];
    final prev = extraFor(learnerId);
    final nextRoom = (roomNumber != null && roomNumber.trim().isNotEmpty)
        ? roomNumber.trim()
        : boarderRoomFor(learnerId);
    _extras[learnerId] = prev.copyWith(
      hostel: targetHostel,
      hostelRoom: nextRoom,
    );
    _boarderRooms[learnerId] = nextRoom;
    _logAudit(
      'Transferred boarder hostel',
      '${learner.name}: ${prev.hostel.isEmpty ? 'Unassigned' : prev.hostel} -> $targetHostel ($nextRoom)',
    );
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.updateStudentDetails(
        studentId: learnerId,
        patch: <String, dynamic>{
          'hostel': targetHostel,
          'hostelRoom': nextRoom,
        },
      ),
    );
  }

  void recordDormInspection({
    required String wingName,
    required String cleanliness,
    required String note,
  }) {
    if (note.trim().isEmpty) return;
    _dormInspections.insert(
      0,
      DormInspectionEntry(
        id: 'insp-${DateTime.now().millisecondsSinceEpoch}',
        wingName: wingName,
        cleanliness: cleanliness,
        note: note.trim(),
        inspector: _activeStaff.fullName,
        timeLabel: 'Just now',
      ),
    );
    _logAudit('Logged dorm inspection ($cleanliness)', '$wingName · ${note.trim()}');
    notifyListeners();
  }

  int get boarderCount => _learners.where((l) => l.type == 'Boarder').length;
  int get dayScholarCount => _learners.where((l) => l.type != 'Boarder').length;
  int get presentCount => _learners.where((l) => attendanceFor(l.id) == 'Present').length;
  int get lateCount => _learners.where((l) => attendanceFor(l.id) == 'Late').length;
  int get absentCount => _learners.where((l) => attendanceFor(l.id) == 'Absent').length;
  double get attendanceRate =>
      _learners.isEmpty ? 0 : ((presentCount + lateCount) / _learners.length) * 100;

  double annualFeeFor(Learner learner) => extraFor(learner.id).expectedFee;
  double paidFor(Learner learner) => extraFor(learner.id).totalPaid;

  double get totalTargetFees => _learners.fold<double>(
        0,
        (sum, l) => sum + extraFor(l.id).expectedFee + extraFor(l.id).arrears,
      );

  double get totalOutstandingFees =>
      _learners.fold<double>(0, (sum, l) => sum + (l.balance ?? 0));

  double get totalCollectedFees =>
      _learners.fold<double>(0, (sum, l) => sum + extraFor(l.id).totalPaid);

  double get feeCollectionRate =>
      totalTargetFees <= 0 ? 0 : (totalCollectedFees / totalTargetFees) * 100;

  int get learnersWithBalanceCount =>
      _learners.where((l) => (l.balance ?? 0) > 0).length;

  int get verifiedReceiptCount =>
      _transactions.where((t) => t.status == 'Verified').length;

  int get pendingReceiptCount =>
      _transactions.where((t) => t.status == 'Pending').length;

  int get disputedReceiptCount =>
      _transactions.where((t) => t.status == 'Disputed').length;

  double get pendingPaymentsAmount => _transactions
      .where((t) => t.status == 'Pending')
      .fold<double>(0, (sum, t) => sum + t.amount);

  Map<String, double> get outstandingByClass {
    final map = <String, double>{
      'Form 4': 0,
      'Form 3': 0,
      'Form 2': 0,
      'Form 1': 0,
    };
    for (final l in _learners) {
      map[l.className] = (map[l.className] ?? 0) + (l.balance ?? 0);
    }
    return map;
  }

  List<Learner> get topFollowUpQueue {
    final owing = _learners.where((l) => (l.balance ?? 0) > 0).toList()
      ..sort((a, b) => (b.balance ?? 0).compareTo(a.balance ?? 0));
    return owing.take(6).toList();
  }

  int hostelOccupancy(String hostelName) =>
      _learners.where((l) => extraFor(l.id).hostel == hostelName).length;

  int routeRiders(String routeName) =>
      _learners.where((l) => extraFor(l.id).route == routeName).length;

  Map<String, int> scoresFor(String learnerId) =>
      Map.unmodifiable(_scores[learnerId] ?? const <String, int>{});

  NectaDivisionResult resultFor(String learnerId) =>
      NectaGrading.evaluate(_scores[learnerId] ?? const <String, int>{});

  /// Switches the active examination window (`Term 1/2/3` × `Mid-Term/Terminal/Annual/Mock`).
  /// In live mode, re-subscribes the Firestore `grades` stream immediately.
  void setActiveExam({
    required String term,
    required String examType,
    String? academicYear,
  }) {
    final nextYear = academicYear ?? _activeAcademicYear;
    if (_activeTerm == term &&
        _activeExamType == examType &&
        _activeAcademicYear == nextYear) {
      return;
    }
    _activeTerm = term;
    _activeExamType = examType;
    _activeAcademicYear = nextYear;

    final repo = _liveRepo;
    if (repo != null && RoleAccess.forRole(_authenticatedStaff.role).canViewAcademics) {
      _subscribeGrades(repo, (Object error) {
        if (_disposed || _liveRepo != repo) return;
        _lastSyncError = error.toString();
        _syncStatus = SyncStatus.error;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  /// Official NECTA 4-decimal GPA across all graded learners in [className] (1.0000 = A, 5.0000 = F).
  double classGpaFor(String className) {
    final classLearners = _learners.where((l) => l.className == className);
    var totalPts = 0;
    var subjectCount = 0;
    for (final l in classLearners) {
      final map = _scores[l.id];
      if (map == null || map.isEmpty) continue;
      for (final score in map.values) {
        totalPts += NectaGrading.gradePoints(score);
        subjectCount++;
      }
    }
    if (subjectCount == 0) return 0.0;
    return totalPts / subjectCount;
  }

  /// Counts Division I, II, III, IV, and 0 across [className].
  Map<String, int> divisionCountsFor(String className) {
    final counts = <String, int>{'I': 0, 'II': 0, 'III': 0, 'IV': 0, '0': 0};
    for (final l in _learners.where((row) => row.className == className)) {
      final res = resultFor(l.id);
      switch (res.division) {
        case 'Division I':
          counts['I'] = (counts['I'] ?? 0) + 1;
        case 'Division II':
          counts['II'] = (counts['II'] ?? 0) + 1;
        case 'Division III':
          counts['III'] = (counts['III'] ?? 0) + 1;
        case 'Division IV':
          counts['IV'] = (counts['IV'] ?? 0) + 1;
        case 'Division 0':
          counts['0'] = (counts['0'] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// Per-subject mean score, NECTA letter grade, and pass rate (>= 30%) for [className].
  List<SubjectPerformance> subjectPerformanceFor(String className) {
    final buckets = <String, List<int>>{};
    for (final l in _learners.where((row) => row.className == className)) {
      final map = _scores[l.id];
      if (map == null) continue;
      for (final entry in map.entries) {
        buckets.putIfAbsent(entry.key, () => <int>[]).add(entry.value);
      }
    }
    final list = buckets.entries.map((entry) {
      final vals = entry.value;
      final avg = vals.reduce((a, b) => a + b) / vals.length;
      final passed = vals.where((v) => v >= 30).length;
      return SubjectPerformance(
        subject: entry.key,
        average: avg,
        grade: NectaGrading.gradeLetter(avg.round()),
        gradedCount: vals.length,
        passRate: (passed / vals.length) * 100,
      );
    }).toList()
      ..sort((a, b) => b.average.compareTo(a.average));
    return list;
  }

  /// Admin publishes or locks the active examination window across Web + Mobile,
  /// optionally notifying EC2 n8n when running in live Firestore mode.
  void publishActiveExamSession({bool lock = false}) {
    if (!isActualAdmin && !access.canManageStaff) return;
    final current = activeExamSession;
    final nextStatus = lock ? 'locked' : 'published';
    final updated = current.copyWith(
      status: nextStatus,
      publishedBy: _activeStaff.fullName,
      publishedAtLabel: 'Today',
    );
    final idx = _examSessions.indexWhere((s) => s.id == updated.id);
    if (idx != -1) {
      _examSessions[idx] = updated;
    } else {
      _examSessions.insert(0, updated);
    }
    _logAudit(
      lock ? 'Locked exam session' : 'Published exam results',
      '${updated.title} (${updated.term} · ${updated.examType})',
    );
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.saveExamSession(updated, actorUid: _authenticatedStaff.uid),
    );
    if (isLive && !lock) {
      final f4Gpa = classGpaFor('Form 4');
      unawaited(
        N8nAiService().dispatchSchoolEvent(
          eventType: 'exam_results_published',
          role: _activeStaff.role,
          actor: _activeStaff.fullName,
          notifyOwner: true,
          data: {
            'sessionId': updated.id,
            'title': updated.title,
            'term': updated.term,
            'examType': updated.examType,
            'academicYear': updated.academicYear,
            'form4Gpa': f4Gpa.toStringAsFixed(4),
          },
        ),
      );
    }
  }

  /// Admin reopens a published or locked exam session for mark entry.
  void reopenActiveExamSession() {
    if (!isActualAdmin && !access.canManageStaff) return;
    final current = activeExamSession;
    final updated = current.copyWith(status: 'open_entry');
    final idx = _examSessions.indexWhere((s) => s.id == updated.id);
    if (idx != -1) {
      _examSessions[idx] = updated;
    } else {
      _examSessions.insert(0, updated);
    }
    _logAudit('Reopened exam entry', updated.title);
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.saveExamSession(updated, actorUid: _authenticatedStaff.uid),
    );
  }

  /// Adds a study resource (past paper, marking scheme, notes, or syllabus) to Maktaba.
  void addLibraryResource(LibraryItem item) {
    _libraryItems.insert(0, item);
    _logAudit('Added Maktaba resource', '${item.title} (${item.examLevel} · ${item.subject})');
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.addLibraryItem(item, uploadedByUid: _authenticatedStaff.uid),
    );
  }

  /// Pins or clears a Maktaba past paper / note as active context inside the AI tab.
  void setAiPaperContext(LibraryItem? item) {
    if (_aiPaperContext?.id == item?.id) return;
    _aiPaperContext = item;
    notifyListeners();
  }

  /// Launches a zero-DB-pollution interactive Sandbox session for any visitor
  /// signing in with Google who is not on the live school staff roster, and
  /// optionally dispatches a non-blocking Altraware lead alert to EC2 n8n.
  Future<void> enterGoogleSandbox({
    required String name,
    required String email,
    bool notifyLeadHub = true,
  }) async {
    await detachLiveRepository(reseedDemo: true);
    final cleanName = name.trim().isNotEmpty ? name.trim() : 'School Visitor';
    final cleanEmail = email.trim().toLowerCase();
    _isSandboxTester = true;
    _sandboxVisitorName = cleanName;
    _sandboxVisitorEmail = cleanEmail;
    final sandboxAdmin = DemoRoleAccount(
      uid: 'sandbox-${cleanEmail.hashCode.abs()}',
      email: cleanEmail.isNotEmpty ? cleanEmail : 'visitor@sandbox.shulealtra.tz',
      fullName: cleanName.toUpperCase(),
      role: 'ADMIN',
      label: '$cleanName (Sandbox)',
      title: 'Guest Evaluator',
      department: 'Interactive Sandbox',
      scope: 'Local device preview · zero live DB writes',
    );
    _authenticatedStaff = sandboxAdmin;
    _activeStaff = sandboxAdmin;
    _logAudit('Entered Google Sandbox', '$cleanName ($cleanEmail)');
    notifyListeners();

    if (notifyLeadHub && cleanEmail.isNotEmpty) {
      unawaited(
        N8nAiService().dispatchSchoolEvent(
          eventType: 'sandbox_tester_login',
          role: 'SANDBOX_VISITOR',
          actor: cleanName,
          notifyOwner: true,
          data: {
            'visitorName': cleanName,
            'visitorEmail': cleanEmail,
            'platform': 'android',
            'schoolNamePreview': _identity.name,
          },
        ),
      );
    }
  }

  /// 5-Minute White-Label Pitch Studio: swaps school branding & logo locally on
  /// the device (including printed PDF Report Cards & Fee Receipts!) without
  /// touching live Firestore data.
  void customizePitchIdentity({
    required String name,
    String? motto,
    String? district,
    String? region,
    String? centerId,
    Uint8List? logoBytes,
  }) {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    _identity = SchoolIdentity(
      name: cleanName.toUpperCase(),
      shortName: cleanName,
      motto: (motto != null && motto.trim().isNotEmpty) ? motto.trim() : _identity.motto,
      address: _identity.address,
      district: (district != null && district.trim().isNotEmpty) ? district.trim() : _identity.district,
      region: (region != null && region.trim().isNotEmpty) ? region.trim() : _identity.region,
      contactEmail: _identity.contactEmail,
      contactPhone: _identity.contactPhone,
      centerId: (centerId != null && centerId.trim().isNotEmpty) ? centerId.trim() : _identity.centerId,
    );
    if (logoBytes != null && logoBytes.isNotEmpty) {
      _customLogoBytes = logoBytes;
      ShulePdfService.activeLogoBytes = logoBytes;
      ShuleLogoMark.customLogoBytes = logoBytes;
    }
    ShulePdfService.activeIdentity = _identity;
    _isPitchCustomized = true;
    _logAudit('White-Label Pitch Preview', '${_identity.shortName} (${_identity.locationLabel})');
    notifyListeners();
  }

  /// Restores default Shule Altra identity & logo after a white-label pitch demo.
  void resetPitchIdentity() {
    _identity = SchoolIdentity.fallback;
    ShulePdfService.activeIdentity = _identity;
    _customLogoBytes = null;
    ShulePdfService.activeLogoBytes = null;
    ShuleLogoMark.customLogoBytes = null;
    _isPitchCustomized = false;
    notifyListeners();
  }

  /// Batch-saves marks across many learners (500+ roster scroll or Excel/CSV import).
  int bulkUpdateScores({
    required String subject,
    required Map<String, int> scoresByLearnerId,
  }) {
    if (isActiveExamLocked && !isActualAdmin) return 0;
    var updated = 0;
    for (final entry in scoresByLearnerId.entries) {
      final idx = _learners.indexWhere((l) => l.id == entry.key);
      if (idx == -1) continue;
      final student = _learners[idx];
      if (!canEditSubjectFor(student.className, subject)) continue;
      final clamped = entry.value.clamp(0, 100);
      final current = Map<String, int>.from(_scores[student.id] ?? const <String, int>{});
      current[subject] = clamped;
      _scores[student.id] = current;
      updated++;
      _runLiveWrite(
        (repo) => repo.recordGrade(
          studentId: student.id,
          studentName: student.name,
          className: student.className,
          subject: subject,
          score: clamped,
          term: _activeTerm,
          examType: _activeExamType,
          academicYear: _activeAcademicYear,
          recordedBy: _activeStaff.fullName,
          recordedByUid: _activeStaff.uid,
        ),
      );
    }
    if (updated > 0) {
      _logAudit('Bulk-imported $subject marks', '$updated learners ($_activeTerm · $_activeExamType)');
      notifyListeners();
    }
    return updated;
  }

  /// Simple practical Transport boarding checklist (no complex GPS tracking).
  String busBoardingFor(String learnerId) => _busBoarding[learnerId] ?? 'Boarded';

  void setBusBoarding(String learnerId, String status) {
    _busBoarding[learnerId] = status;
    _logAudit('Bus boarding status ($status)', learnerId);
    notifyListeners();
  }

  String routeTripStatusFor(String routeName) =>
      _routeTripStatus[routeName] ?? 'At School';

  void setRouteTripStatus(String routeName, String status) {
    _routeTripStatus[routeName] = status;
    _logAudit('Updated bus route status', '$routeName -> $status');
    notifyListeners();
  }

  /// Estimates daily consumption rate for a kitchen staple based on current
  /// enrolled learners (Day + Boarding school ration standard).
  double dailyUsageFor(FoodStockItem item) {
    final diners = _learners.isEmpty ? 150 : _learners.length;
    final lower = item.name.toLowerCase();
    if (lower.contains('mchele') || lower.contains('rice')) return diners * 0.18;
    if (lower.contains('maharage') || lower.contains('bean')) return diners * 0.10;
    if (lower.contains('sembe') || lower.contains('unga')) return diners * 0.16;
    if (lower.contains('mafuta') || lower.contains('oil')) return diners * 0.03;
    if (lower.contains('sukari') || lower.contains('sugar')) return diners * 0.035;
    if (item.unit == 'Cylinders') return 0.35;
    if (item.unit == 'Bags') return 0.8;
    return (item.reorderThreshold / 5).clamp(1.0, 50.0);
  }

  /// Estimated days of kitchen stock remaining before stockout.
  int daysRemainingFor(FoodStockItem item) {
    final rate = dailyUsageFor(item);
    if (rate <= 0) return 99;
    return (item.quantity / rate).floor().clamp(0, 365);
  }

  /// Food & Kitchen store, fuel (Gas/Mkaa), suppliers, menu, and daily meals logic.
  void issueFoodStock({
    required String stockId,
    required double amount,
    required String mealLabel,
  }) {
    final idx = _foodStock.indexWhere((s) => s.id == stockId);
    if (idx == -1 || amount <= 0) return;
    final item = _foodStock[idx];
    final nextQty = (item.quantity - amount).clamp(0.0, double.infinity);
    _foodStock[idx] = item.copyWith(quantity: nextQty, lastUpdated: 'Just now');
    _foodIssues.insert(
      0,
      FoodIssueRecord(
        id: 'iss-${DateTime.now().millisecondsSinceEpoch}',
        stockId: item.id,
        itemName: item.name,
        amount: amount,
        unit: item.unit,
        mealLabel: mealLabel,
        issuedBy: _activeStaff.fullName,
        timeLabel: 'Just now',
      ),
    );
    _logAudit('Issued kitchen stock', '${amount.toStringAsFixed(1)} ${item.unit} ${item.name} ($mealLabel)');
    notifyListeners();
  }

  void updateMenuDay({
    required String day,
    required String breakfast,
    required String lunch,
    required String dinner,
  }) {
    final idx = _weeklyMenu.indexWhere((d) => d.day == day);
    if (idx == -1) return;
    _weeklyMenu[idx] = _weeklyMenu[idx].copyWith(
      breakfast: breakfast.trim(),
      lunch: lunch.trim(),
      dinner: dinner.trim(),
    );
    _logAudit('Updated weekly school menu', day);
    notifyListeners();
  }

  /* ------------------------------------------------------------------------ */
  /*  Physical Library Books (TIE Textbooks Register & Borrowing)             */
  /* ------------------------------------------------------------------------ */

  /// Copies on the shelf = copies owned − copies not on the shelf. A copy is
  /// off the shelf while a learner holds it (`Borrowed`) and, once written off,
  /// it never comes back (`Lost`); only a `Returned` copy is stock again.
  /// Called after every change to a book or a loan, so the two registers — the
  /// shelf count on this device and the loan register on every other — cannot
  /// drift apart.
  void _recomputeAvailableCopies() {
    if (_physicalBooks.isEmpty) return;
    final outByBook = <String, int>{};
    for (final loan in _bookLoans) {
      if (loan.status == 'Returned') continue;
      outByBook[loan.bookId] = (outByBook[loan.bookId] ?? 0) + 1;
    }
    for (var i = 0; i < _physicalBooks.length; i++) {
      final book = _physicalBooks[i];
      final available = (book.totalCopies - (outByBook[book.id] ?? 0)).clamp(0, book.totalCopies);
      if (available != book.availableCopies) {
        _physicalBooks[i] = book.copyWith(availableCopies: available);
      }
    }
  }

  /// Sends a book to Firestore when a live repository is attached; the demo
  /// workspace keeps it in memory, so both modes run the same code below.
  void _syncBook(PhysicalBook book) {
    final repo = _liveRepo;
    if (repo == null) return;
    unawaited(
      repo.addPhysicalBook(book, actorUid: _activeStaff.uid).catchError((Object error) {
        _lastSyncError = 'Could not save the book to the school register ($error).';
        notifyListeners();
      }),
    );
  }

  void _syncLoan(BookLoan loan) {
    final repo = _liveRepo;
    if (repo == null) return;
    unawaited(
      // issueBookLoan answers whether the register accepted the copy, so the
      // error path has to answer too instead of ending silently.
      repo.issueBookLoan(loan, actorUid: _activeStaff.uid).catchError((Object error) {
        _lastSyncError = 'Could not issue the book on the school register ($error).';
        notifyListeners();
        return false;
      }),
    );
  }

  PhysicalBook registerPhysicalBook({
    required String title,
    required String subject,
    required String formLevel,
    required String code,
    required String shelf,
    required int totalCopies,
    required double replacementCostTzs,
    String? id,
  }) {
    final book = PhysicalBook(
      id: id ?? 'bk-${DateTime.now().millisecondsSinceEpoch}',
      title: title.trim(),
      subject: subject.trim(),
      formLevel: formLevel.trim(),
      code: code.trim().toUpperCase(),
      shelf: shelf.trim().toUpperCase(),
      totalCopies: totalCopies.clamp(1, 5000),
      availableCopies: totalCopies.clamp(1, 5000),
      replacementCostTzs: replacementCostTzs.clamp(0, 1000000),
    );
    _physicalBooks.insert(0, book);
    _syncBook(book);
    _logAudit('Registered physical library book', '${book.title} (${book.totalCopies} copies · ${book.shelf})');
    notifyListeners();
    return book;
  }

  bool borrowPhysicalBook({
    required String bookId,
    required Learner learner,
    required String copyCode,
    required String dueDateLabel,
  }) {
    final idx = _physicalBooks.indexWhere((b) => b.id == bookId);
    if (idx == -1) return false;
    final book = _physicalBooks[idx];
    if (book.availableCopies <= 0) return false;
    final copy = copyCode.trim().isNotEmpty
        ? copyCode.trim().toUpperCase()
        : '${book.code}-0${book.borrowedCopies + 1}';
    // One document per copy: reissuing the same copy cannot leave two live
    // loans for it, because the id is the copy, not the moment it was issued.
    // The separator is written with ${'$'} escapes only because Dart would read
    // a bare $bookId__ as one identifier.
    final loanId = '${bookId}__$copy';
    if (_bookLoans.any((l) => l.id == loanId && l.status != 'Returned')) return false;
    final loan = BookLoan(
      id: loanId,
      bookId: book.id,
      bookTitle: book.title,
      copyCode: copy,
      learnerId: learner.id,
      learnerName: learner.name,
      className: learner.className,
      dueDateLabel: dueDateLabel.trim().isNotEmpty ? dueDateLabel.trim() : 'End of Term',
      status: 'Borrowed',
      fineTzs: 0,
      issuedBy: _activeStaff.fullName,
      issuedAt: DateTime.now(),
    );
    _bookLoans.insert(0, loan);
    _syncLoan(loan);
    _recomputeAvailableCopies();
    _logAudit('Issued library book', '${book.title} -> ${learner.name} (${learner.id})');
    notifyListeners();
    return true;
  }

  void returnPhysicalBook(String loanId) {
    final idx = _bookLoans.indexWhere((l) => l.id == loanId);
    if (idx == -1) return;
    final loan = _bookLoans[idx];
    if (loan.status == 'Returned') return;
    _bookLoans[idx] = loan.copyWith(status: 'Returned', fineTzs: 0);
    final repo = _liveRepo;
    if (repo != null) {
      unawaited(
        repo.returnBookLoan(loan.id, actorUid: _activeStaff.uid).catchError((Object error) {
          _lastSyncError = 'Could not record the return on the school register ($error).';
          notifyListeners();
        }),
      );
    }
    _recomputeAvailableCopies();
    _logAudit('Returned library book', '${loan.bookTitle} (${loan.learnerName})');
    notifyListeners();
  }

  void markBookLost(String loanId) {
    final idx = _bookLoans.indexWhere((l) => l.id == loanId);
    if (idx == -1) return;
    final loan = _bookLoans[idx];
    final bIdx = _physicalBooks.indexWhere((b) => b.id == loan.bookId);
    final fine = bIdx != -1 ? _physicalBooks[bIdx].replacementCostTzs : 18000.0;
    _bookLoans[idx] = loan.copyWith(status: 'Lost', fineTzs: fine);
    final repo = _liveRepo;
    if (repo != null) {
      unawaited(
        repo.markBookLoanLost(loan.id, actorUid: _activeStaff.uid).catchError((Object error) {
          _lastSyncError = 'Could not mark the book lost on the school register ($error).';
          notifyListeners();
        }),
      );
    }
    _logAudit('Marked library book lost', '${loan.bookTitle} (${loan.learnerName} · Fine TZS ${fine.round()})');
    notifyListeners();
  }

  List<BookLoan> unreturnedBooksFor(String learnerId) => _bookLoans
      .where((l) => l.learnerId == learnerId && l.status != 'Returned')
      .toList();

  double unpaidBookFinesFor(String learnerId) => _bookLoans
      .where((l) => l.learnerId == learnerId && l.status == 'Lost')
      .fold<double>(0, (s, l) => s + l.fineTzs);

  /* ------------------------------------------------------------------------ */
  /*  Facilities, Labs & Maintenance Ticketing                                */
  /* ------------------------------------------------------------------------ */

  void updateFacilityStatus(String id, String status, {String? nextBooking}) {
    final idx = _facilities.indexWhere((f) => f.id == id);
    if (idx == -1) return;
    _facilities[idx] = _facilities[idx].copyWith(
      status: status,
      nextBooking: nextBooking,
    );
    _logAudit('Updated facility status', '${_facilities[idx].name} -> $status');
    notifyListeners();
  }

  void reportMaintenanceTicket({
    required String facilityName,
    required String issue,
    String priority = 'Normal',
    String assignedFundi = 'Campus Maintenance Team',
    double estimatedCostTzs = 0,
  }) {
    if (issue.trim().isEmpty) return;
    _maintenanceTickets.insert(
      0,
      MaintenanceTicket(
        id: 'mnt-${DateTime.now().millisecondsSinceEpoch}',
        facilityName: facilityName,
        issue: issue.trim(),
        priority: priority,
        assignedFundi: assignedFundi.trim().isNotEmpty ? assignedFundi.trim() : 'Campus Fundi',
        estimatedCostTzs: estimatedCostTzs,
        status: 'Open',
        reportedBy: _activeStaff.fullName,
        timeLabel: 'Just now',
      ),
    );
    final fIdx = _facilities.indexWhere((f) => f.name == facilityName);
    if (fIdx != -1) {
      _facilities[fIdx] = _facilities[fIdx].copyWith(status: 'Needs Repair');
    }
    _logAudit('Reported facility fault ($priority)', '$facilityName · ${issue.trim()}');
    notifyListeners();
  }

  void updateMaintenanceStatus(String ticketId, String status) {
    final idx = _maintenanceTickets.indexWhere((t) => t.id == ticketId);
    if (idx == -1) return;
    final t = _maintenanceTickets[idx];
    _maintenanceTickets[idx] = t.copyWith(status: status);
    if (status == 'Fixed') {
      final fIdx = _facilities.indexWhere((f) => f.name == t.facilityName);
      if (fIdx != -1) {
        _facilities[fIdx] = _facilities[fIdx].copyWith(status: 'Ready');
      }
    }
    _logAudit('Maintenance ticket -> $status', '${t.facilityName} · ${t.issue}');
    notifyListeners();
  }

  /* ------------------------------------------------------------------------ */
  /*  Sick Bay (Zahanati) & Gate Pass / Exeat                                 */
  /* ------------------------------------------------------------------------ */

  void recordSickBayVisit({
    required Learner learner,
    required String symptoms,
    required String treatment,
    String disposition = 'Resting',
    bool parentNotified = true,
  }) {
    if (symptoms.trim().isEmpty) return;
    _sickBayVisits.insert(
      0,
      SickBayVisit(
        id: 'sick-${DateTime.now().millisecondsSinceEpoch}',
        learnerId: learner.id,
        learnerName: learner.name,
        className: learner.className,
        symptoms: symptoms.trim(),
        treatment: treatment.trim(),
        disposition: disposition,
        parentNotified: parentNotified,
        recordedBy: _activeStaff.fullName,
        timeLabel: 'Just now',
      ),
    );
    _logAudit('Recorded Sick Bay visit', '${learner.name} · ${symptoms.trim()} ($disposition)');
    notifyListeners();
  }

  void updateSickBayDisposition(String visitId, String disposition) {
    final idx = _sickBayVisits.indexWhere((v) => v.id == visitId);
    if (idx == -1) return;
    _sickBayVisits[idx] = _sickBayVisits[idx].copyWith(disposition: disposition);
    _logAudit('Updated Sick Bay status', '${_sickBayVisits[idx].learnerName} -> $disposition');
    notifyListeners();
  }

  void issueGatePass({
    required Learner learner,
    required String reason,
    required String escortName,
    required String escortPhone,
  }) {
    if (reason.trim().isEmpty) return;
    _gatePasses.insert(
      0,
      GatePassRecord(
        id: 'gp-${DateTime.now().millisecondsSinceEpoch}',
        learnerId: learner.id,
        learnerName: learner.name,
        className: learner.className,
        reason: reason.trim(),
        escortName: escortName.trim().isNotEmpty ? escortName.trim() : learner.guardianName,
        escortPhone: escortPhone.trim().isNotEmpty ? escortPhone.trim() : learner.guardianPhone,
        status: 'Approved',
        approvedBy: _activeStaff.fullName,
        timeLabel: 'Just now',
      ),
    );
    _logAudit('Issued Gate Pass', '${learner.name} · ${reason.trim()}');
    notifyListeners();
  }

  void updateGatePassStatus(String passId, String status) {
    final idx = _gatePasses.indexWhere((g) => g.id == passId);
    if (idx == -1) return;
    _gatePasses[idx] = _gatePasses[idx].copyWith(status: status);
    _logAudit('Gate Pass -> $status', _gatePasses[idx].learnerName);
    notifyListeners();
  }

  List<GatePassRecord> activeGatePassesFor(String learnerId) => _gatePasses
      .where((g) => g.learnerId == learnerId && g.status == 'Checked Out')
      .toList();

  /* ------------------------------------------------------------------------ */
  /*  4-Department Auto Student Clearance                                     */
  /* ------------------------------------------------------------------------ */

  StudentClearanceStatus clearanceFor(Learner learner) {
    final feeBalance = learner.balance ?? 0;
    final unreturned = unreturnedBooksFor(learner.id);
    final fines = unpaidBookFinesFor(learner.id);
    final outAtGate = activeGatePassesFor(learner.id);
    final conduct = extraFor(learner.id).conductPoints;

    return StudentClearanceStatus(
      feesCleared: feeBalance <= 0,
      libraryCleared: unreturned.isEmpty && fines <= 0,
      gateCleared: outAtGate.isEmpty,
      conductCleared: conduct >= 60,
      feeBalance: feeBalance,
      unreturnedBookCount: unreturned.length,
      bookFineTzs: fines,
      conductPoints: conduct,
    );
  }

  void recordFoodDelivery({
    required String supplierName,
    required String supplierPhone,
    required String itemName,
    required double quantity,
    required String unit,
    required double totalCostTzs,
    String status = 'Paid',
    String category = 'Grain',
  }) {
    if (supplierName.trim().isEmpty || itemName.trim().isEmpty || quantity <= 0) return;
    _foodDeliveries.insert(
      0,
      FoodSupplierDelivery(
        id: 'del-${DateTime.now().millisecondsSinceEpoch}',
        supplierName: supplierName.trim(),
        supplierPhone: supplierPhone.trim(),
        itemName: itemName.trim(),
        quantity: quantity,
        unit: unit,
        totalCostTzs: totalCostTzs,
        status: status,
        dateLabel: 'Today',
      ),
    );
    final matchIdx = _foodStock.indexWhere(
      (s) => s.name.toLowerCase().contains(itemName.trim().toLowerCase()) ||
          itemName.trim().toLowerCase().contains(s.name.split(' ').first.toLowerCase()),
    );
    if (matchIdx != -1) {
      final existing = _foodStock[matchIdx];
      _foodStock[matchIdx] = existing.copyWith(
        quantity: existing.quantity + quantity,
        lastUpdated: 'Today',
      );
    } else {
      _foodStock.insert(
        0,
        FoodStockItem(
          id: 'stk-${DateTime.now().millisecondsSinceEpoch}',
          name: itemName.trim(),
          category: category,
          quantity: quantity,
          unit: unit,
          reorderThreshold: (quantity * 0.25).clamp(1.0, 100.0),
          unitCostTzs: quantity > 0 ? totalCostTzs / quantity : totalCostTzs,
          lastUpdated: 'Today',
        ),
      );
    }
    _logAudit('Recorded food supplier delivery', '$supplierName · ${quantity.toStringAsFixed(0)} $unit $itemName');
    notifyListeners();
  }

  void markDeliveryPaid(String deliveryId) {
    final idx = _foodDeliveries.indexWhere((d) => d.id == deliveryId);
    if (idx == -1) return;
    _foodDeliveries[idx] = _foodDeliveries[idx].copyWith(status: 'Paid');
    _logAudit('Settled food supplier invoice', _foodDeliveries[idx].supplierName);
    notifyListeners();
  }

  void recordMealService({
    required String meal,
    required String menu,
    required int servedCount,
    int? expectedCount,
  }) {
    _mealLogs.insert(
      0,
      MealServiceLog(
        id: 'meal-${DateTime.now().millisecondsSinceEpoch}',
        meal: meal,
        menu: menu.trim().isNotEmpty ? menu.trim() : 'Standard school meal',
        servedCount: servedCount,
        expectedCount: expectedCount ?? _learners.length,
        dateLabel: 'Today',
        recordedBy: _activeStaff.fullName,
      ),
    );
    _logAudit('Recorded meal service', '$meal · $servedCount plates ($menu)');
    notifyListeners();
  }

  /* ------------------------------------------------------------------------ */
  /*  Multi-Class & Multi-Stream Editable Timetable (Form 1–4 × Streams A–C)  */
  /* ------------------------------------------------------------------------ */

  static String _ttKey(String className, String stream, String day) =>
      '$className|$stream|$day';

  /// Generates a realistic, clash-minimized Mon–Fri timetable for any
  /// [className] + [stream] using real named O-Level subject teachers.
  List<SampleLesson> _defaultLessonsFor(String className, String stream, String day) {
    const slots = <String>[
      '08:00 - 08:40',
      '08:40 - 09:20',
      '09:20 - 10:00',
      '10:20 - 11:00',
      '11:00 - 11:40',
      '11:40 - 12:20',
      '12:20 - 13:00',
      '14:00 - 14:40',
    ];
    const teacherBySubject = <String, String>{
      'Mathematics': 'Mwl. Said Ngowi',
      'Physics': 'Mwl. Neema Kessy',
      'Chemistry': 'Mwl. Zainab Ally',
      'Biology': 'Mwl. Godfrey Urio',
      'Kiswahili': 'Mwl. Baraka Msuya',
      'English': 'Mwl. Lightness Kivuyo',
      'Geography': 'Mwl. Kelvin Lema',
      'History': 'Mwl. Upendo Materu',
      'Civics': 'Mwl. Upendo Materu',
      'Commerce': 'Mwl. Frank Shayo',
    };
    final dayIdx = weekDays.indexOf(day).clamp(0, 4);
    final formIdx = formLevels.indexOf(className).clamp(0, 3);
    final streamIdx = streamNames.indexOf(stream).clamp(0, 2);
    final offset = (dayIdx * 3 + formIdx * 2 + streamIdx) % NectaGrading.subjects.length;

    // Preserve distinct weekday profiles (e.g., Form 4A Tuesday focuses on
    // Humanities, Languages & Sciences without repeating Monday's Mathematics).
    final daySubjects = (className == 'Form 4' && stream == 'A' && day == 'Tuesday')
        ? const <String>[
            'History',
            'Kiswahili',
            'Biology',
            'Chemistry',
            'English',
            'Geography',
            'Civics',
            'Commerce',
          ]
        : <String>[
            for (var i = 0; i < slots.length; i++)
              NectaGrading.subjects[(offset + i) % NectaGrading.subjects.length],
          ];

    return <SampleLesson>[
      for (var i = 0; i < slots.length; i++)
        () {
          final subj = daySubjects[i];
          final assigned = defaultTeacherForSubject(subj)?.fullName ??
              teacherBySubject[subj] ??
              'Subject Master';
          return (time: slots[i], subject: subj, teacher: assigned);
        }(),
    ];
  }

  /// Timetable lessons for a specific [className], [stream], and [day].
  List<SampleLesson> lessonsForDay(
    String day, {
    String className = 'Form 4',
    String stream = 'A',
  }) {
    final key = _ttKey(className, stream, day);
    final list = _timetableByKey[key];
    if (list != null) return List.unmodifiable(list);
    return List.unmodifiable(_defaultLessonsFor(className, stream, day));
  }

  void addTimetableLesson(
    String day,
    SampleLesson slot, {
    String className = 'Form 4',
    String stream = 'A',
  }) {
    final key = _ttKey(className, stream, day);
    final current = List<SampleLesson>.of(
      lessonsForDay(day, className: className, stream: stream),
    );
    current.add(slot);
    current.sort((a, b) => a.time.compareTo(b.time));
    _timetableByKey[key] = current;
    _logAudit(
      'Added timetable slot',
      '$className$stream · $day · ${slot.time} ${slot.subject} (${slot.teacher})',
    );
    notifyListeners();
  }

  void updateTimetableLesson({
    required String className,
    required String stream,
    required String day,
    required int index,
    required SampleLesson updated,
  }) {
    final key = _ttKey(className, stream, day);
    final current = List<SampleLesson>.of(
      lessonsForDay(day, className: className, stream: stream),
    );
    if (index < 0 || index >= current.length) return;
    current[index] = updated;
    current.sort((a, b) => a.time.compareTo(b.time));
    _timetableByKey[key] = current;
    _logAudit(
      'Edited timetable slot',
      '$className$stream · $day · ${updated.time} ${updated.subject} (${updated.teacher})',
    );
    notifyListeners();
  }

  void deleteTimetableLesson({
    required String className,
    required String stream,
    required String day,
    required int index,
  }) {
    final key = _ttKey(className, stream, day);
    final current = List<SampleLesson>.of(
      lessonsForDay(day, className: className, stream: stream),
    );
    if (index < 0 || index >= current.length) return;
    final removed = current.removeAt(index);
    _timetableByKey[key] = current;
    _logAudit(
      'Removed timetable slot',
      '$className$stream · $day · ${removed.time} ${removed.subject}',
    );
    notifyListeners();
  }

  /// Checks if [teacher] is already assigned to another class/stream at the
  /// exact same [day] and [time], preventing double-booking!
  String? teacherClashWarning({
    required String day,
    required String time,
    required String teacher,
    required String excludeClassName,
    required String excludeStream,
  }) {
    final normTeacher = teacher.trim().toLowerCase();
    final normTime = time.trim();
    if (normTeacher.isEmpty || normTime.isEmpty) return null;
    for (final form in formLevels) {
      for (final st in streamNames) {
        if (form == excludeClassName && st == excludeStream) continue;
        final list = lessonsForDay(day, className: form, stream: st);
        for (final slot in list) {
          if (slot.time.trim() == normTime &&
              slot.teacher.trim().toLowerCase() == normTeacher) {
            return '$teacher is already teaching ${slot.subject} in $form $st at $normTime on $day.';
          }
        }
      }
    }
    return null;
  }

  /// Builds a concise, RBAC-safe, profession-aware live operational snapshot
  /// fed directly into Shule Altra AI so every staff member (Admin, Kiswahili
  /// Teacher, Maths Teacher, Kitchen Manager, Hostel Warden, Bursar) receives
  /// tailored expert guidance.
  String buildAiSchoolContext() {
    final buf = StringBuffer()
      ..writeln('School: ${_identity.shortName} (${_identity.locationLabel}, Centre ${_identity.centerId})')
      ..writeln('Active User Role: ${_activeStaff.label} (${_activeStaff.role} · ${_activeStaff.department})')
      ..writeln('Professional Specialty: $activeSubjectSpecialty — tailor tone, examples, lesson plans, and recommendations directly for this exact specialty in Tanzania.')
      ..writeln('Register: ${_learners.length} learners ($boarderCount boarders, $dayScholarCount day). Morning attendance: ${attendanceRate.toStringAsFixed(1)}% ($presentCount present, $lateCount late, $absentCount absent). Afternoon/Prep truants (wakwepa vipindi): $truantCount.');
    if (access.canViewAcademics) {
      final f4Gpa = classGpaFor('Form 4');
      final f4Divs = divisionCountsFor('Form 4');
      buf.writeln('Academics ($_activeTerm $_activeExamType $_activeAcademicYear · ${activeExamSession.status}): Form 4 GPA ${f4Gpa.toStringAsFixed(4)}, Div I=${f4Divs['I']}, II=${f4Divs['II']}, III=${f4Divs['III']}, IV=${f4Divs['IV']}, 0=${f4Divs['0']}. Digital Maktaba: ${_libraryItems.length} files. Physical TIE Library: ${_physicalBooks.length} titles, $activeBookLoansCount books currently borrowed. Clubs: ${_clubs.length}. TOD logs: ${_todLogs.length}.');
    }
    if (access.canViewFinance) {
      buf.writeln('Finance: Collected TZS ${totalCollectedFees.round()}, Outstanding TZS ${totalOutstandingFees.round()} (${feeCollectionRate.toStringAsFixed(1)}%), $learnersWithBalanceCount learners with balance, $pendingReceiptCount pending receipts, $disputedReceiptCount disputed.');
    }
    if (access.canViewCanteen) {
      final lowItems = _foodStock.where((s) => s.isLowStock).map((s) => '${s.name} (${s.quantity.toStringAsFixed(0)} ${s.unit}, ~${daysRemainingFor(s)}d left)').join(', ');
      final todayMenu = _weeklyMenu.isNotEmpty ? '${_weeklyMenu.first.lunch} / ${_weeklyMenu.first.dinner}' : '';
      buf.writeln('Food & Kitchen: ${_foodStock.length} staples tracked, $lowFoodStockCount low-stock alerts${lowItems.isNotEmpty ? ' ($lowItems)' : ''}, Food supplier spend TZS ${totalFoodSpendTzs.round()}, Pending invoices TZS ${pendingFoodInvoicesTzs.round()}. Menu: $todayMenu.');
    }
    if (access.canViewInventory) {
      buf.writeln('Facilities & Maintenance: ${_facilities.length} rooms/labs, $openMaintenanceCount open maintenance tickets.');
    }
    buf.writeln('Campus Care: $activeSickBayCount in Sick Bay, $activeGateOutCount learners currently checked out on Gate Pass.');
    if (access.canViewHostels) {
      buf.writeln('Hostels: ${_hostels.length} wings housing $boarderCount boarders, ${_dormInspections.length} dorm inspections logged.');
    }
    if (access.canViewTransport) {
      buf.writeln('Transport: ${_routes.length} bus corridors serving $dayScholarCount day riders.');
    }
    return buf.toString().trim();
  }

  /// Class Teacher Report Card remark for a learner.
  String classTeacherRemarkFor(String learnerId) {
    final custom = _classTeacherRemarks[learnerId];
    if (custom != null && custom.trim().isNotEmpty) return custom;
    final res = resultFor(learnerId);
    return switch (res.division) {
      'Division I' => 'Excellent academic discipline and leadership. Keep aiming for top NECTA honors.',
      'Division II' => 'Strong term performance. Focused revision in core sciences will lift into Division I.',
      'Division III' => 'Steady effort shown; regular remedial practice recommended in weak subjects.',
      'Division IV' => 'Needs closer academic supervision and evening prep follow-up with subject teachers.',
      _ => 'Requires urgent parent-teacher academic review and daily attendance monitoring.',
    };
  }

  void setClassTeacherRemark(String learnerId, String remark) {
    final clean = remark.trim();
    if (clean.isEmpty) return;
    _classTeacherRemarks[learnerId] = clean;
    _logAudit('Updated Class Teacher remark', learnerId);
    notifyListeners();
  }

  /// Records a Teacher on Duty (TOD) school supervision logbook entry.
  void addTodLog({
    required String slot,
    required String note,
    String status = 'Normal',
  }) {
    final cleanNote = note.trim();
    if (cleanNote.isEmpty) return;
    _todLogs.insert(
      0,
      TodLogEntry(
        id: 'tod-${DateTime.now().millisecondsSinceEpoch}',
        slot: slot,
        note: cleanNote,
        status: status,
        recordedBy: _activeStaff.fullName,
        timeLabel: 'Just now',
      ),
    );
    _logAudit('Logged TOD entry ($status)', '$slot · $cleanNote');
    notifyListeners();
  }

  /// Records a student commendation (+5) or caution (-5) and updates conduct points.
  void addConductNote({
    required Learner learner,
    required int pointsDelta,
    required String category,
    required String note,
  }) {
    final cleanNote = note.trim();
    if (cleanNote.isEmpty) return;
    final prev = extraFor(learner.id);
    final nextPts = (prev.conductPoints + pointsDelta).clamp(0, 100);
    _extras[learner.id] = prev.copyWith(conductPoints: nextPts);
    _conductNotes.insert(
      0,
      LearnerConductNote(
        id: 'cond-${DateTime.now().millisecondsSinceEpoch}',
        learnerId: learner.id,
        learnerName: learner.name,
        pointsDelta: pointsDelta,
        category: category,
        note: cleanNote,
        recordedBy: _activeStaff.fullName,
        timeLabel: 'Just now',
      ),
    );
    _logAudit(
      pointsDelta >= 0 ? 'Awarded conduct commendation' : 'Logged conduct caution',
      '${learner.name} (${pointsDelta >= 0 ? '+$pointsDelta' : '$pointsDelta'} pts · $category)',
    );
    notifyListeners();
  }

  /// Logs a club/sports patron activity update for a school club.
  void logClubSession({required String clubId, required String note}) {
    final idx = _clubs.indexWhere((c) => c.id == clubId);
    if (idx == -1 || note.trim().isEmpty) return;
    final club = _clubs[idx];
    _clubs[idx] = club.copyWith(latestNote: note.trim());
    _logAudit('Logged club session', '${club.name} · ${note.trim()}');
    notifyListeners();
  }

  /// Adds or removes a learner from a school club roster.
  void toggleClubMember({required String clubId, required String learnerId}) {
    final idx = _clubs.indexWhere((c) => c.id == clubId);
    if (idx == -1) return;
    final club = _clubs[idx];
    final nextMembers = List<String>.of(club.memberIds);
    if (nextMembers.contains(learnerId)) {
      nextMembers.remove(learnerId);
    } else {
      nextMembers.add(learnerId);
    }
    _clubs[idx] = club.copyWith(memberIds: nextMembers);
    notifyListeners();
  }

  void updateScore(
    String learnerId,
    String subject,
    int score, {
    String? term,
    String? examType,
    String? academicYear,
  }) {
    if (isActiveExamLocked && !isActualAdmin) return;
    final resolvedTerm = term ?? _activeTerm;
    final resolvedExamType = examType ?? _activeExamType;
    final resolvedYear = academicYear ?? _activeAcademicYear;
    final clamped = score.clamp(0, 100);
    final current = Map<String, int>.from(_scores[learnerId] ?? const <String, int>{});
    current[subject] = clamped;
    _scores[learnerId] = current;
    _logAudit(
      'Updated $subject score to $clamped% ($resolvedTerm · $resolvedExamType)',
      learnerId,
    );
    notifyListeners();

    final idx = _learners.indexWhere((l) => l.id == learnerId);
    if (idx != -1) {
      final student = _learners[idx];
      _runLiveWrite(
        (repo) => repo.recordGrade(
          studentId: student.id,
          studentName: student.name,
          className: student.className,
          subject: subject,
          score: clamped,
          term: resolvedTerm,
          examType: resolvedExamType,
          academicYear: resolvedYear,
          recordedBy: _activeStaff.fullName,
          recordedByUid: _activeStaff.uid,
        ),
      );
    }
  }

  Learner enrolLearner({
    required String name,
    required String className,
    required String stream,
    required String type,
    required String guardianName,
    required String guardianPhone,
    required String guardianEmail,
    String? hostel,
    String? route,
    Uint8List? photoBytes,
  }) {
    final nextNum = _learners.length + 1;
    final id = 'ALT-2026-${nextNum.toString().padLeft(3, '0')}';
    final fee = SchoolProfile.annualFeeByClass[className] ?? 450000;
    final upperName = name.trim().toUpperCase();
    final isBoarder = type == 'Boarder' || type == 'Boarding';
    final learner = Learner(
      id: id,
      name: upperName,
      className: className,
      status: 'Active',
      guardianName: guardianName.trim().toUpperCase(),
      guardianPhone: guardianPhone.trim(),
      guardianEmail: guardianEmail.trim(),
      balance: fee,
      type: isBoarder ? 'Boarder' : 'Day',
      stream: stream,
      attendanceStatus: 'Present',
    );
    final extra = LearnerExtra(
      expectedFee: fee,
      arrears: 0,
      totalPaid: 0,
      conductPoints: 100,
      hostel: isBoarder
          ? (hostel ?? (_hostels.isNotEmpty ? _hostels.first.name : SchoolProfile.hostels.first.name))
          : '',
      route: isBoarder
          ? ''
          : (route ?? (_routes.isNotEmpty ? _routes.first.name : SchoolProfile.routes.first.name)),
      lastAttendanceUpdate: '08:15',
      gender: 'Female',
    );
    _learners.insert(0, learner);
    _extras[id] = extra;
    _attendance[id] = 'Present';
    if (photoBytes != null) _photos[id] = photoBytes;
    _scores[id] = <String, int>{
      for (final subject in NectaGrading.subjects.take(8)) subject: 70,
    };
    _announcements.insert(
      0,
      SchoolAnnouncement(
        id: 'ann-${DateTime.now().millisecondsSinceEpoch}',
        title: 'New learner enrolled',
        body: '${learner.name} ($id) joined ${learner.className} (${learner.type}).',
        audience: 'Administration',
        timeLabel: 'Just now',
        unread: true,
      ),
    );
    _logAudit('Enrolled new learner', '${learner.name} ($id · $className)');
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.enrollStudent(
        learner: learner,
        extra: extra,
        photoBytes: photoBytes,
      ),
    );
    return learner;
  }

  FeeTransaction recordPayment({
    required String studentId,
    required double amount,
    required String feeType,
    required String paymentMethod,
    String? controlNumber,
  }) {
    final idx = _learners.indexWhere((l) => l.id == studentId);
    if (idx == -1) throw ArgumentError('Student $studentId not found');
    final learner = _learners[idx];
    final currentBalance = learner.balance ?? 0;
    final nextBalance = (currentBalance - amount).clamp(0.0, double.infinity);
    _learners[idx] = Learner(
      id: learner.id,
      name: learner.name,
      className: learner.className,
      status: learner.status,
      guardianName: learner.guardianName,
      guardianPhone: learner.guardianPhone,
      guardianEmail: learner.guardianEmail,
      balance: nextBalance,
      type: learner.type,
      stream: learner.stream,
      attendanceStatus: learner.attendanceStatus,
      photoUrl: learner.photoUrl,
    );
    final prevExtra = extraFor(learner.id);
    _extras[learner.id] = prevExtra.copyWith(totalPaid: prevExtra.totalPaid + amount);

    final ref = (controlNumber != null && controlNumber.trim().isNotEmpty)
        ? controlNumber.trim()
        : 'CP-2026-${(50000000 + _transactions.length * 1371)}';
    final tx = FeeTransaction(
      id: 'tx-${(_transactions.length + 1).toString().padLeft(4, '0')}',
      studentId: learner.id,
      studentName: learner.name,
      className: learner.className,
      amount: amount,
      feeType: feeType,
      paymentMethod: paymentMethod,
      controlNumber: ref,
      status: 'Verified',
      recordedBy: _activeStaff.fullName,
      dateLabel: 'Today',
      sortOrder: -_transactions.length - 1,
    );
    _transactions.insert(0, tx);
    _logAudit('Recorded Verified payment', '${learner.name} · TZS ${amount.round()} ($ref)');
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.recordFeePayment(
        studentId: learner.id,
        amount: amount,
        feeType: feeType,
        paymentMethod: paymentMethod,
        recordedBy: _activeStaff.fullName,
        controlNumber: controlNumber,
      ),
    );
    return tx;
  }

  void setTransactionStatus(String txId, String status) {
    final idx = _transactions.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final tx = _transactions[idx];
    _transactions[idx] = tx.copyWith(status: status);
    _logAudit('Updated ledger status to $status', '${tx.controlNumber} · ${tx.studentName}');
    notifyListeners();
    _runLiveWrite((repo) => repo.updateTransactionStatus(txId: txId, status: status));
  }

  void recordCanteenSale({
    required Learner learner,
    required CanteenMenuItem menuItem,
  }) {
    _canteenSales.insert(
      0,
      CanteenSale(
        id: 'sale-${_canteenSales.length + 1}',
        studentId: learner.id,
        studentName: learner.name,
        item: menuItem.item,
        amount: menuItem.amount,
        timeLabel: 'Just now',
      ),
    );
    _logAudit('Canteen basket sale', '${learner.name} · ${menuItem.item}');
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.recordCanteenSale(
        learner: learner,
        menuItem: menuItem,
        recordedBy: _activeStaff.fullName,
      ),
    );
  }

  void updateHostel(HostelWing hostel) {
    final idx = _hostels.indexWhere((h) => h.name == hostel.name || (h.id.isNotEmpty && h.id == hostel.id));
    if (idx != -1) {
      _hostels[idx] = hostel;
    } else {
      _hostels = <HostelWing>[..._hostels, hostel];
    }
    _logAudit('Updated hostel wing', hostel.name);
    notifyListeners();
    _runLiveWrite((repo) => repo.updateHostel(hostel));
  }

  void updateRoute(TransportRoute route) {
    final idx = _routes.indexWhere((r) => r.name == route.name || (r.id.isNotEmpty && r.id == route.id));
    if (idx != -1) {
      _routes[idx] = route;
    } else {
      _routes = <TransportRoute>[..._routes, route];
    }
    _logAudit('Updated transport route', route.name);
    notifyListeners();
    _runLiveWrite((repo) => repo.updateRoute(route));
  }

  void recordExpense({
    required String category,
    required String description,
    required int amount,
    String payee = '',
    String reference = '',
  }) {
    final todayIso = DateTime.now().toIso8601String().split('T').first;
    _pettyCash.insert(
      0,
      PettyCashExpense(
        id: 'exp-${DateTime.now().millisecondsSinceEpoch}',
        department: _activeStaff.department,
        category: category,
        description: description,
        amount: amount.toDouble(),
        status: 'Approved',
        dateLabel: 'Today',
      ),
    );
    _logAudit('Recorded expense', '$category · TZS $amount ($description)');
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.recordExpense(
        date: todayIso,
        category: category,
        description: description,
        amount: amount,
        payee: payee,
        reference: reference,
        recordedByUid: _activeStaff.uid,
        recordedByEmail: _activeStaff.email,
      ),
    );
  }

  void markAllAnnouncementsRead() {
    for (var i = 0; i < _announcements.length; i++) {
      _announcements[i] = _announcements[i].copyWith(unread: false);
    }
    notifyListeners();
  }

  void addAnnouncement(String title, String body, {String audience = 'All Guardians & Staff'}) {
    _announcements.insert(
      0,
      SchoolAnnouncement(
        id: 'ann-${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        body: body,
        audience: audience,
        timeLabel: 'Just now',
        unread: true,
        createdByUid: _activeStaff.uid,
      ),
    );
    _logAudit('Sent communication broadcast', '$title ($audience)');
    notifyListeners();
    _runLiveWrite(
      (repo) => repo.publishAnnouncement(
        title: title,
        body: body,
        audience: audience,
        createdBy: _activeStaff.fullName,
        createdByUid: _activeStaff.uid,
      ),
    );
  }

  void _logAudit(String action, String target) {
    _auditTrail.insert(
      0,
      AuditEntry(
        actor: _activeStaff.label,
        action: action,
        target: target,
        timeLabel: 'Just now',
      ),
    );
  }

  /* ------------------------------------------------------------------------ */
  /*  Exact Deterministic Seed Matching `src/lib/demo/seed-data.ts`           */
  /* ------------------------------------------------------------------------ */

  void _seedFromWebsiteAlgorithm() {
    final rng = _Mulberry32(20260406);
    final usedNames = <String>{};

    String nextPhone() =>
        '+255 7${rng.between(1, 8)}${rng.between(10, 99)} ${rng.between(100, 999)} ${rng.between(100, 999)}';

    String nextStudentName(String gender) {
      for (var attempt = 0; attempt < 60; attempt++) {
        final first = gender == 'Male' ? rng.pick(_maleFirst) : rng.pick(_femaleFirst);
        final middle = rng.pick(_maleFirst);
        final last = rng.pick(_lastNames);
        if (first == middle) continue;
        final candidate = '$first $middle $last'.toUpperCase();
        if (usedNames.add(candidate)) return candidate;
      }
      final fallback =
          '${gender == 'Male' ? rng.pick(_maleFirst) : rng.pick(_femaleFirst)} ${rng.pick(_lastNames)} ${usedNames.length}'
              .toUpperCase();
      usedNames.add(fallback);
      return fallback;
    }

    final hostelNames = SchoolProfile.hostels.map((h) => h.name).toList();
    final routeNames = SchoolProfile.routes.map((r) => r.name).toList();

    const classWeights = <(String, int)>[
      ('Form 1', 36),
      ('Form 2', 38),
      ('Form 3', 38),
      ('Form 4', 38),
    ];

    var index = 0;
    for (final (className, count) in classWeights) {
      for (var i = 0; i < count; i++) {
        index++;
        final gender = rng.chance(0.5) ? 'Male' : 'Female';
        final name = nextStudentName(gender);
        final id = 'ALT-2026-${index.toString().padLeft(3, '0')}';
        final boarder = rng.chance(0.68);
        final hostel = boarder ? rng.pick(hostelNames) : '';
        final route = boarder ? '' : rng.pick(routeNames);

        final expected = SchoolProfile.annualFeeByClass[className] ?? 450000;
        final arrears = rng.chance(0.22) ? rng.between(5, 15) * 10000.0 : 0.0;
        final paidRatio = rng.chance(0.42) ? 1.0 : 0.25 + rng.next() * 0.7;
        final roundedPaid = ((expected * paidRatio) / 1000).round() * 1000.0;
        final totalPaid = roundedPaid > expected + arrears ? expected + arrears : roundedPaid;
        final balance = (expected + arrears - totalPaid) < 0 ? 0.0 : (expected + arrears - totalPaid);

        final attRoll = rng.next();
        final attStatus = attRoll > 0.96
            ? 'Absent'
            : attRoll > 0.92
                ? 'Late'
                : 'Present';

        // Match exact RNG calls for DOB, guardian, phone, contact, enrolment date, conduct, timestamps.
        rng.between(0, 1);
        rng.between(1, 12);
        rng.between(1, 28);
        final guardianName = '${rng.pick(_maleFirst)} ${rng.pick(_lastNames)}'.toUpperCase();
        final guardianPhone = nextPhone();
        nextPhone(); // secondary contact
        rng.between(6, 20);
        final conductPoints = rng.between(78, 100);
        rng.between(30, 120);
        rng.between(0, 20);

        final learner = Learner(
          id: id,
          name: name,
          className: className,
          status: 'Active',
          guardianName: guardianName,
          guardianPhone: guardianPhone,
          guardianEmail: '${id.toLowerCase()}@shulealtra.tz',
          balance: balance,
          type: boarder ? 'Boarder' : 'Day',
          stream: (i % 2 == 0) ? 'A' : 'B',
          attendanceStatus: attStatus,
        );

        _learners.add(learner);
        _attendance[id] = attStatus;
        _extras[id] = LearnerExtra(
          expectedFee: expected,
          arrears: arrears,
          totalPaid: totalPaid,
          conductPoints: conductPoints,
          hostel: hostel,
          route: route,
          lastAttendanceUpdate: '08:15',
          gender: gender,
        );
      }
    }

    // Consume exact RNG calls for staff, routes, assets to keep grade & transaction seed aligned!
    for (var i = 0; i < SchoolProfile.staffRoster.length; i++) {
      nextPhone();
      rng.between(12, 24);
      rng.between(1, 9);
      rng.between(1, 28);
      rng.between(30, 400);
    }
    for (var i = 0; i < SchoolProfile.routes.length; i++) {
      rng.between(48, 56);
      rng.between(5, 6);
      rng.pick(const ['15', '30', '45']);
    }

    // Build all 18 inventory assets from ASSET_CATALOGUE
    const assetSeed = <(String, String, String)>[
      ('HP ProBook 450 Laptop', 'ICT Equipment', 'Computer Lab A'),
      ('Epson EB-X51 Projector', 'ICT Equipment', 'Form 4 Classroom'),
      ('Laboratory Microscope (Olympus)', 'Laboratory', 'Biology Lab'),
      ('Chemistry Reagent Cabinet', 'Laboratory', 'Chemistry Lab'),
      ('Dell PowerEdge Server Cabinet', 'ICT Equipment', 'Server Room'),
      ('Wooden Dual Desk (Student)', 'Furniture', 'Form 2 Classroom'),
      ('Staff Office Desk', 'Furniture', 'Administration Block'),
      ('Water Pump Generator 5KVA', 'Machinery', 'Utility Yard'),
      ('Samsung 55" Interactive Board', 'ICT Equipment', 'Science Auditorium'),
      ('Library Steel Bookshelf', 'Furniture', 'Library'),
      ('Sewing Machine (Industrial)', 'Machinery', 'Home Economics Room'),
      ('School Bus T 442 ABC', 'Vehicle', 'Fleet Yard'),
      ('First Aid Station Kit', 'Safety', 'Sick Bay'),
      ('Solar Inverter 3KW', 'Machinery', 'Block C Roof'),
      ('Printer HP LaserJet M404', 'ICT Equipment', 'Accounts Office'),
      ('Canteen Deep Freezer', 'Kitchen', 'Canteen'),
      ('Fire Extinguisher (CO2)', 'Safety', 'Dormitory Block A'),
      ('Public Address System', 'ICT Equipment', 'Assembly Hall'),
    ];
    for (var i = 0; i < assetSeed.length; i++) {
      final (name, category, location) = assetSeed[i];
      final condition = rng.pick(const ['New', 'Good', 'Good', 'Fair', 'Needs Repair']);
      rng.between(18, 25);
      rng.between(1, 9);
      rng.between(1, 28);
      final value = rng.between(5, 350) * 10000.0;
      rng.between(20, 300);
      _assets.add(
        SchoolAsset(
          tag: 'SD-2026-${(i + 1).toString().padLeft(4, '0')}',
          name: name,
          category: category,
          location: location,
          condition: condition,
          status: i == 11 ? 'Under Maintenance' : 'Operational',
          value: value,
        ),
      );
    }

    // Build NECTA grades for all 150 students (matching `buildGrades` in seed-data.ts)
    const subjectSets = <String, List<String>>{
      'Form 1': ['Mathematics', 'English', 'Kiswahili', 'Civics', 'Physics', 'Chemistry', 'Biology', 'Geography'],
      'Form 2': ['Mathematics', 'English', 'Kiswahili', 'Civics', 'Physics', 'Chemistry', 'Biology', 'Geography'],
      'Form 3': ['Mathematics', 'English', 'Kiswahili', 'Civics', 'Physics', 'Chemistry', 'Biology', 'History'],
      'Form 4': ['Mathematics', 'English', 'Kiswahili', 'Civics', 'Physics', 'Chemistry', 'Biology', 'Geography', 'History', 'Commerce'],
    };
    for (final student in _learners) {
      final subjects = subjectSets[student.className] ?? NectaGrading.subjects.take(8).toList();
      final ability = 45 + (student.name.codeUnitAt(0) % 35);
      final latestScores = <String, int>{};
      for (var examIdx = 0; examIdx < 2; examIdx++) {
        for (final subject in subjects) {
          final raw = (ability + (rng.next() * 30 - 15)).round().clamp(18, 99);
          if (examIdx == 1) latestScores[subject] = raw;
        }
      }
      if (student.className == 'Form 4') {
        for (final subject in subjects) {
          latestScores[subject] = (ability + (rng.next() * 26 - 13)).round().clamp(20, 99);
        }
      }
      _scores[student.id] = latestScores;
    }

    // Build all 140 ClickPesa / Accounts office ledger entries (`buildTransactions`)
    const feeTypes = ['Tuition', 'Boarding', 'Transport', 'Meals', 'Exam Fee', 'Uniform'];
    const methods = ['M-Pesa', 'Tigo Pesa', 'Airtel Money', 'Bank Transfer', 'Cash', 'Control Number'];
    const prefixes = ['MPESA', 'TIGO', 'AIRTEL', 'CRDB', 'NMB'];
    final paying = _learners.where((s) => extraFor(s.id).totalPaid > 0).toList();
    final baseDate = DateTime(2026, 11, 10, 12, 0);

    for (var i = 0; i < 140; i++) {
      final student = rng.pick(paying);
      final roll = rng.next();
      final status = roll > 0.94
          ? 'Disputed'
          : roll > 0.78
              ? 'Pending'
              : 'Verified';
      final amount = rng.between(5, 60) * 10000.0;
      final minsAgo = rng.between(30, 60 * 24 * 45);
      final cp = 'CP-2026-${rng.between(10000000, 99999999)}';
      rng.pick(prefixes);
      rng.between(100000, 999999);
      final feeType = rng.pick(feeTypes);
      final method = rng.pick(methods);
      final recordedBy = rng.chance(0.5) ? 'Accounts office' : 'ClickPesa';
      final dt = baseDate.subtract(Duration(minutes: minsAgo));
      final dateLabel =
          '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

      _transactions.add(
        FeeTransaction(
          id: 'tx-${(i + 1).toString().padLeft(4, '0')}',
          studentId: student.id,
          studentName: student.name,
          className: student.className,
          amount: amount,
          feeType: feeType,
          paymentMethod: method,
          controlNumber: cp,
          status: status,
          recordedBy: recordedBy,
          dateLabel: dateLabel,
          sortOrder: minsAgo,
        ),
      );
    }
    _transactions.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    // Skip attendance history RNG (6 days * 150) to match website sequence
    for (var d = 0; d < 6 * _learners.length; d++) {
      rng.next();
    }

    // Build 18 Canteen sales
    for (var i = 0; i < 18; i++) {
      final student = rng.pick(_learners);
      final menu = rng.pick(SchoolProfile.canteenMenu);
      final mins = rng.between(5, 60 * 30);
      _canteenSales.add(
        CanteenSale(
          id: 'sale-${(i + 1).toString().padLeft(3, '0')}',
          studentId: student.id,
          studentName: student.name,
          item: menu.item,
          amount: menu.amount,
          timeLabel: mins < 60 ? '${mins}m ago' : '${(mins / 60).floor()}h ago',
        ),
      );
    }

    // Build 10 Petty Cash expenses
    const pettySeed = <(String, String, String)>[
      ('Administration', 'Stationery', 'A4 printing paper (10 reams)'),
      ('Sciences', 'Laboratory', 'Chemistry reagents restock'),
      ('Accounts', 'Transport', 'Bank deposit runs (Dar es Salaam)'),
      ('Boarding', 'Food', 'Fresh vegetables — Monday supply'),
      ('Sports', 'Equipment', 'Two footballs for inter-house games'),
      ('Administration', 'Utilities', 'LUKU token top-up — staff office'),
      ('ICT', 'Maintenance', 'Network switch replacement'),
      ('Boarding', 'Hygiene', 'Cleaning supplies for dormitories'),
      ('Sciences', 'Laboratory', 'Microscope slide covers'),
      ('Library', 'Books', 'NECTA past paper booklets'),
    ];
    for (var i = 0; i < pettySeed.length; i++) {
      final (dept, cat, desc) = pettySeed[i];
      final amt = rng.between(15, 180) * 1000.0;
      final status = i % 4 == 0
          ? 'Pending'
          : i == 7
              ? 'Rejected'
              : 'Approved';
      _pettyCash.add(
        PettyCashExpense(
          id: 'cash-${(i + 1).toString().padLeft(3, '0')}',
          department: dept,
          category: cat,
          description: desc,
          amount: amt,
          status: status,
          dateLabel: i == 0 ? 'Today' : '${i + 1}d ago',
        ),
      );
    }

    // Seed mutable institutional staff roster for Admin Staff & Access desk
    _staff.addAll(SchoolProfile.staffRoster);

    // Sort learners alphabetically A–Z just like the website Student Directory!
    _learners.sort((a, b) => a.name.compareTo(b.name));

    _announcements.addAll(const <SchoolAnnouncement>[
      SchoolAnnouncement(
        id: 'ann-1',
        title: 'Form 4 NECTA Mock Examination Timetable',
        body: 'All subject masters should verify laboratory apparatus allocations before Friday 15:00 EAT.',
        audience: 'Academic Staff',
        timeLabel: '2h ago',
        unread: true,
      ),
      SchoolAnnouncement(
        id: 'ann-2',
        title: 'ClickPesa & Accounts Reconciliation Notice',
        body: 'Review disputed and pending fee entries inside Finance before end-of-month TRA audit export.',
        audience: 'Administration & Bursar',
        timeLabel: 'Yesterday',
        unread: true,
      ),
      SchoolAnnouncement(
        id: 'ann-3',
        title: 'Daily Register Roll Call (08:15 EAT)',
        body: 'Class teachers are reminded to mark absent learners so follow-up calls go out promptly.',
        audience: 'All Teachers',
        timeLabel: '2 days ago',
        unread: false,
      ),
    ]);

    _auditTrail.addAll(<AuditEntry>[
      AuditEntry(
        actor: 'ClickPesa',
        action: 'Synced payment ledger batch',
        target: '${_transactions.length} institutional receipts',
        timeLabel: 'Today · 08:20',
      ),
      const AuditEntry(
        actor: 'Front desk',
        action: 'Completed morning presence register',
        target: '150 active O-Level learners',
        timeLabel: 'Today · 08:15',
      ),
      const AuditEntry(
        actor: 'Academic office',
        action: 'Published Term 2 & Form 4 Mock grades',
        target: 'NECTA CSEE Division calculator',
        timeLabel: 'Yesterday',
      ),
      const AuditEntry(
        actor: 'Accounts office',
        action: 'Reconciled verified receipts',
        target: 'school-001 · 2026 Registry',
        timeLabel: '2 days ago',
      ),
    ]);

    _examSessions.addAll(const <ExamSession>[
      ExamSession(
        id: '2026_term2_annual',
        academicYear: '2026',
        term: 'Term 2',
        examType: 'Annual',
        status: 'open_entry',
        title: 'Term 2 Annual Examinations 2026',
      ),
      ExamSession(
        id: '2026_term1_midterm',
        academicYear: '2026',
        term: 'Term 1',
        examType: 'Mid-Term',
        status: 'published',
        title: 'Term 1 Mid-Term Examinations 2026',
        publishedBy: 'DR. JOSEPHAT MWAKALINGA',
        publishedAtLabel: '14/04/2026',
      ),
    ]);

    _libraryItems.addAll(const <LibraryItem>[
      LibraryItem(
        id: 'lib-csee-2025-phy-1',
        title: 'CSEE 2025: Physics Paper 1 (031/1)',
        category: 'past_paper',
        examLevel: 'CSEE',
        subject: 'Physics',
        year: 2025,
        fileKey: 'shule-altra/maktaba/csee/2025/physics-paper-1.pdf',
        fileSizeBytes: 842000,
        markingSchemeId: 'lib-csee-2025-phy-1-ms',
        summaryText:
            'Section A covers Archimedes principle, Newton laws, and refraction through glass prisms. Section B covers Ohm law circuits, transformers, radioactive half-life, and wave interference. Section C tests calorimetry and electromagnetic induction.',
        uploadedBy: 'MWL. DEOGRATIUS MUSHI',
      ),
      LibraryItem(
        id: 'lib-csee-2025-phy-1-ms',
        title: 'CSEE 2025: Physics Paper 1 — Marking Scheme',
        category: 'marking_scheme',
        examLevel: 'CSEE',
        subject: 'Physics',
        year: 2025,
        fileKey: 'shule-altra/maktaba/csee/2025/physics-paper-1-ms.pdf',
        fileSizeBytes: 512000,
        summaryText:
            'Full NECTA step-by-step marking allocation: formula (1 mark), correct substitution with SI units (1 mark), final answer with units (1 mark). Includes worked solutions for transformer efficiency (92%) and half-life decay curves.',
        uploadedBy: 'MWL. DEOGRATIUS MUSHI',
      ),
      LibraryItem(
        id: 'lib-csee-2025-math-1',
        title: 'CSEE 2025: Basic Mathematics (041)',
        category: 'past_paper',
        examLevel: 'CSEE',
        subject: 'Mathematics',
        year: 2025,
        fileKey: 'shule-altra/maktaba/csee/2025/basic-mathematics.pdf',
        fileSizeBytes: 964000,
        markingSchemeId: 'lib-csee-2025-math-1-ms',
        summaryText:
            'Section A (60 marks): Logarithms, quadratic equations, vectors, probability, and circle theorems. Section B (40 marks): Linear programming, statistics (mean/median/ogive), 3D trigonometry, and Earth as a sphere.',
        uploadedBy: 'MWL. SAID NGOWI',
      ),
      LibraryItem(
        id: 'lib-csee-2025-math-1-ms',
        title: 'CSEE 2025: Basic Mathematics — Marking Scheme',
        category: 'marking_scheme',
        examLevel: 'CSEE',
        subject: 'Mathematics',
        year: 2025,
        fileKey: 'shule-altra/maktaba/csee/2025/basic-mathematics-ms.pdf',
        fileSizeBytes: 620000,
        summaryText:
            'Official marking guide showing method (M) and accuracy (A) marks for every question, including feasible region shading for linear programming and great-circle nautical mile distance calculations.',
        uploadedBy: 'MWL. SAID NGOWI',
      ),
      LibraryItem(
        id: 'lib-ftna-2025-bio-1',
        title: 'FTNA 2025: Biology Form Two National Assessment',
        category: 'past_paper',
        examLevel: 'FTNA',
        subject: 'Biology',
        year: 2025,
        fileKey: 'shule-altra/maktaba/ftna/2025/biology-033.pdf',
        fileSizeBytes: 718000,
        summaryText:
            'Covers cell structure & microscopy, nutrition in plants & mammals, gaseous exchange, transport of materials, and classification of living organisms (Kingdom Fungi & Plantae).',
        uploadedBy: 'MWL. GODFREY URIO',
      ),
      LibraryItem(
        id: 'lib-notes-f4-chem',
        title: 'Form 4 Chemistry: Volumetric Analysis & Mole Concept Notes',
        category: 'notes',
        examLevel: 'Form 1–4',
        subject: 'Chemistry',
        year: 2026,
        fileKey: 'shule-altra/maktaba/notes/2026/f4-chemistry-volumetric.pdf',
        fileSizeBytes: 438000,
        summaryText:
            'Concise titration handbook for NECTA Paper 2 practicals: molarity formulas, POP vs MO indicator color transitions, percentage purity calculations, and water of crystallization worked examples.',
        uploadedBy: 'MWL. ZAINAB ALLY',
      ),
    ]);

    _seedOperationalDemoModules();
  }

  /// Populates realistic Tanzanian school operational data across Food/Fuel/Menu,
  /// Suppliers, Physical TIE Library, Facilities/Maintenance, Clubs, TOD,
  /// Dorm Inspections, and Multi-Stream Timetables so no module ever shows `00`
  /// during sales demos (and can be wiped in 1 tap for a new live school client).
  void _seedOperationalDemoModules() {
    if (_clubs.isEmpty) {
      final form4Ids = _learners
          .where((l) => l.className == 'Form 4')
          .map((l) => l.id)
          .toList();
      final form3Ids = _learners
          .where((l) => l.className == 'Form 3')
          .map((l) => l.id)
          .toList();
      final form2Ids = _learners
          .where((l) => l.className == 'Form 2')
          .map((l) => l.id)
          .toList();

      _clubs.addAll(<SchoolClub>[
        SchoolClub(
          id: 'club-science',
          name: 'Science & Robotics Club',
          category: 'STEM',
          patron: 'MWL. NEEMA KESSY',
          meetingSlot: 'Wed · 15:30 · Physics Lab',
          memberIds: <String>[...form4Ids.take(8), ...form3Ids.take(6)],
          latestNote: 'Built solar irrigation prototype for Kinondoni Regional Science Fair.',
        ),
        SchoolClub(
          id: 'club-debate',
          name: 'Debate & Kiswahili Society',
          category: 'Languages',
          patron: 'MWL. BARAKA MSUYA',
          meetingSlot: 'Thu · 15:30 · Assembly Hall',
          memberIds: <String>[...form4Ids.skip(8).take(7), ...form2Ids.take(5)],
          latestNote: 'Inter-stream English & Kiswahili debate motion prepared on clean energy adoption.',
        ),
        SchoolClub(
          id: 'club-football',
          name: 'Football & Athletics Team',
          category: 'Sports',
          patron: 'MWL. FRANK SHAYO',
          meetingSlot: 'Tue & Fri · 16:00 · Main Pitch',
          memberIds: <String>[...form3Ids.skip(6).take(10), ...form2Ids.skip(5).take(6)],
          latestNote: 'UMISSETA district qualifier squad shortlisted (16 active players).',
        ),
        SchoolClub(
          id: 'club-redcross',
          name: 'Scout & Red Cross Society',
          category: 'Leadership',
          patron: 'MWL. UPENDO MATERU',
          meetingSlot: 'Fri · 15:00 · First Aid Courtyard',
          memberIds: <String>[...form4Ids.skip(15).take(6), ...form3Ids.skip(16).take(5)],
          latestNote: 'First-aid kit audit completed ahead of inter-house athletics day.',
        ),
      ]);
    }

    if (_todLogs.isEmpty) {
      _todLogs.addAll(const <TodLogEntry>[
        TodLogEntry(
          id: 'tod-1',
          slot: 'Morning Assembly (07:30)',
          note: 'All 4 forms assembled on time. Uniform inspection clean; Form 4A led national anthem.',
          status: 'Normal',
          recordedBy: 'MWL. NEEMA KESSY',
          timeLabel: 'Today · 07:45',
        ),
        TodLogEntry(
          id: 'tod-2',
          slot: 'Dining & Break Supervision (13:15)',
          note: 'Lunch served cleanly on schedule. Kitchen water tank checked and refilled.',
          status: 'Normal',
          recordedBy: 'MWL. NEEMA KESSY',
          timeLabel: 'Today · 13:35',
        ),
        TodLogEntry(
          id: 'tod-3',
          slot: 'Evening Prep & Dorm Handover (19:30)',
          note: 'Form 4 Physics revision group requested 20 minutes extra lab time — approved with prefect oversight.',
          status: 'Resolved',
          recordedBy: 'MWL. BARAKA MSUYA',
          timeLabel: 'Yesterday · 20:15',
        ),
      ]);
    }

    if (_foodStock.isEmpty) {
      _foodStock.addAll(const <FoodStockItem>[
        FoodStockItem(
          id: 'stk-rice',
          name: 'Mchele (Grade 1 Rice)',
          category: 'Grain',
          quantity: 420,
          unit: 'kg',
          reorderThreshold: 150,
          unitCostTzs: 2600,
          lastUpdated: 'Today · 07:30',
        ),
        FoodStockItem(
          id: 'stk-beans',
          name: 'Maharage (Yellow Beans)',
          category: 'Grain',
          quantity: 185,
          unit: 'kg',
          reorderThreshold: 100,
          unitCostTzs: 3100,
          lastUpdated: 'Today · 07:30',
        ),
        FoodStockItem(
          id: 'stk-sembe',
          name: 'Unga wa Sembe (Maize Flour)',
          category: 'Grain',
          quantity: 310,
          unit: 'kg',
          reorderThreshold: 150,
          unitCostTzs: 1650,
          lastUpdated: 'Yesterday',
        ),
        FoodStockItem(
          id: 'stk-oil',
          name: 'Mafuta ya Kupikia (Cooking Oil)',
          category: 'Oil & Spices',
          quantity: 36,
          unit: 'Litres',
          reorderThreshold: 40,
          unitCostTzs: 5400,
          lastUpdated: 'Today · 10:00',
        ),
        FoodStockItem(
          id: 'stk-gas',
          name: 'Gesi ya Kupikia (LPG 38kg)',
          category: 'Fuel',
          quantity: 2,
          unit: 'Cylinders',
          reorderThreshold: 3,
          unitCostTzs: 118000,
          lastUpdated: 'Today · 06:45',
        ),
        FoodStockItem(
          id: 'stk-mkaa',
          name: 'Mkaa / Briquettes (Kitchen Fuel)',
          category: 'Fuel',
          quantity: 14,
          unit: 'Bags',
          reorderThreshold: 6,
          unitCostTzs: 48000,
          lastUpdated: '2 days ago',
        ),
        FoodStockItem(
          id: 'stk-sugar',
          name: 'Sukari (Brown Sugar)',
          category: 'Oil & Spices',
          quantity: 65,
          unit: 'kg',
          reorderThreshold: 40,
          unitCostTzs: 3000,
          lastUpdated: 'Yesterday',
        ),
      ]);
    }

    if (_foodDeliveries.isEmpty) {
      _foodDeliveries.addAll(const <FoodSupplierDelivery>[
        FoodSupplierDelivery(
          id: 'del-1',
          supplierName: 'Kariakoo Grain & Cereals Ltd',
          supplierPhone: '+255 713 442 890',
          itemName: 'Mchele (Grade 1 Rice)',
          quantity: 500,
          unit: 'kg',
          totalCostTzs: 1300000,
          status: 'Paid',
          dateLabel: '3 days ago',
        ),
        FoodSupplierDelivery(
          id: 'del-2',
          supplierName: 'Taifa Gas Commercial Dar',
          supplierPhone: '+255 754 800 312',
          itemName: 'Gesi ya Kupikia (LPG 38kg)',
          quantity: 4,
          unit: 'Cylinders',
          totalCostTzs: 472000,
          status: 'Pending Invoice',
          dateLabel: 'Yesterday',
        ),
        FoodSupplierDelivery(
          id: 'del-3',
          supplierName: 'Morogoro Agro Beans Supply',
          supplierPhone: '+255 786 221 904',
          itemName: 'Maharage (Yellow Beans)',
          quantity: 250,
          unit: 'kg',
          totalCostTzs: 775000,
          status: 'Paid',
          dateLabel: '5 days ago',
        ),
        FoodSupplierDelivery(
          id: 'del-4',
          supplierName: 'Kibaha Clean Briquettes & Mkaa',
          supplierPhone: '+255 719 338 511',
          itemName: 'Mkaa / Briquettes (Kitchen Fuel)',
          quantity: 20,
          unit: 'Bags',
          totalCostTzs: 960000,
          status: 'Pending Invoice',
          dateLabel: '4 days ago',
        ),
      ]);
    }

    if (_mealLogs.isEmpty) {
      final bCount = boarderCount > 0 ? boarderCount : 101;
      final totalCount = _learners.isNotEmpty ? _learners.length : 150;
      _mealLogs.addAll(<MealServiceLog>[
        MealServiceLog(
          id: 'meal-1',
          meal: 'Breakfast',
          menu: 'Uji wa Lishe / Chai ya Maziwa & Mandazi',
          servedCount: bCount,
          expectedCount: bCount,
          dateLabel: 'Today · 07:10',
          recordedBy: 'MARIAM HASSAN',
        ),
        MealServiceLog(
          id: 'meal-2',
          meal: 'Lunch',
          menu: 'Wali Maharage, Mboga za Majani & Matunda',
          servedCount: (totalCount - absentCount).clamp(0, totalCount),
          expectedCount: totalCount,
          dateLabel: 'Today · 13:15',
          recordedBy: 'MARIAM HASSAN',
        ),
      ]);
    }

    if (_foodIssues.isEmpty) {
      _foodIssues.addAll(const <FoodIssueRecord>[
        FoodIssueRecord(
          id: 'iss-1',
          stockId: 'stk-rice',
          itemName: 'Mchele (Grade 1 Rice)',
          amount: 28,
          unit: 'kg',
          mealLabel: 'Lunch',
          issuedBy: 'MARIAM HASSAN',
          timeLabel: 'Today · 09:30',
        ),
        FoodIssueRecord(
          id: 'iss-2',
          stockId: 'stk-beans',
          itemName: 'Maharage (Yellow Beans)',
          amount: 16,
          unit: 'kg',
          mealLabel: 'Lunch',
          issuedBy: 'MARIAM HASSAN',
          timeLabel: 'Today · 09:30',
        ),
        FoodIssueRecord(
          id: 'iss-3',
          stockId: 'stk-gas',
          itemName: 'Gesi ya Kupikia (LPG 38kg)',
          amount: 1,
          unit: 'Cylinders',
          mealLabel: 'General',
          issuedBy: 'MARIAM HASSAN',
          timeLabel: 'Yesterday · 16:00',
        ),
      ]);
    }

    if (_weeklyMenu.isEmpty) {
      _weeklyMenu.addAll(const <WeeklyMenuDay>[
        WeeklyMenuDay(day: 'Monday', breakfast: 'Uji wa Lishe & Mandazi', lunch: 'Wali Maharage & Mboga', dinner: 'Ugali Nyama & Mchicha'),
        WeeklyMenuDay(day: 'Tuesday', breakfast: 'Chai ya Maziwa & Mkate', lunch: 'Makande & Matunda', dinner: 'Wali Maharage & Kabichi'),
        WeeklyMenuDay(day: 'Wednesday', breakfast: 'Uji wa Lishe & Chapati', lunch: 'Ugali Dagaa & Matembele', dinner: 'Wali Nyama & Kachumbari'),
        WeeklyMenuDay(day: 'Thursday', breakfast: 'Chai & Mandazi', lunch: 'Wali Maharage & Mboga', dinner: 'Ugali Maharage & Matunda'),
        WeeklyMenuDay(day: 'Friday', breakfast: 'Chai ya Maziwa & Vitumbua', lunch: 'Pilau Nyama & Ndizi', dinner: 'Ugali Samaki / Mboga'),
        WeeklyMenuDay(day: 'Saturday', breakfast: 'Uji & Mkate', lunch: 'Wali Maharage', dinner: 'Ndizi Nyama / Ugali'),
        WeeklyMenuDay(day: 'Sunday', breakfast: 'Chai ya Maziwa & Chapati', lunch: 'Wali Kuku / Nyama & Matunda', dinner: 'Ugali Maharage'),
      ]);
    }

    if (_physicalBooks.isEmpty) {
      _physicalBooks.addAll(const <PhysicalBook>[
        PhysicalBook(
          id: 'bk-tie-phy-4',
          title: 'TIE Physics for Secondary Schools — Form Four',
          subject: 'Physics',
          formLevel: 'Form 4',
          code: 'TIE-PHY-F4',
          shelf: 'SHELF A-02',
          totalCopies: 85,
          availableCopies: 82,
          replacementCostTzs: 18000,
        ),
        PhysicalBook(
          id: 'bk-tie-math-4',
          title: 'TIE Basic Mathematics — Form Four',
          subject: 'Mathematics',
          formLevel: 'Form 4',
          code: 'TIE-MTH-F4',
          shelf: 'SHELF A-01',
          totalCopies: 92,
          availableCopies: 90,
          replacementCostTzs: 16000,
        ),
        PhysicalBook(
          id: 'bk-tie-chem-3',
          title: 'TIE Chemistry for Secondary Schools — Form Three',
          subject: 'Chemistry',
          formLevel: 'Form 3',
          code: 'TIE-CHM-F3',
          shelf: 'SHELF B-04',
          totalCopies: 76,
          availableCopies: 75,
          replacementCostTzs: 17500,
        ),
        PhysicalBook(
          id: 'bk-tie-bio-2',
          title: 'TIE Biology — Form Two',
          subject: 'Biology',
          formLevel: 'Form 2',
          code: 'TIE-BIO-F2',
          shelf: 'SHELF B-01',
          totalCopies: 80,
          availableCopies: 80,
          replacementCostTzs: 15000,
        ),
        PhysicalBook(
          id: 'bk-kisw-riwaya',
          title: 'Takadini & Ngoswe (Fasihi Andishi O-Level)',
          subject: 'Kiswahili',
          formLevel: 'Form 3–4',
          code: 'FAS-KSW-01',
          shelf: 'SHELF C-03',
          totalCopies: 60,
          availableCopies: 59,
          replacementCostTzs: 12000,
        ),
      ]);
    }

    if (_facilities.isEmpty) {
      _facilities.addAll(const <CampusFacility>[
        CampusFacility(id: 'fac-phy', name: 'Physics Laboratory', type: 'Lab', capacity: 45, status: 'Ready', nextBooking: 'Form 4A Practical · Thu 10:20'),
        CampusFacility(id: 'fac-chem', name: 'Chemistry Laboratory', type: 'Lab', capacity: 45, status: 'Needs Repair', nextBooking: 'Form 4B Titration · Fri 08:40'),
        CampusFacility(id: 'fac-ict', name: 'Computer Lab A', type: 'Lab', capacity: 40, status: 'Ready', nextBooking: 'Form 2 ICT · Wed 14:20'),
        CampusFacility(id: 'fac-lib', name: 'Main School Library', type: 'Hall', capacity: 120, status: 'Ready', nextBooking: 'Evening Prep · Daily 19:30'),
        CampusFacility(id: 'fac-dorm-a', name: 'Kilimanjaro Boys Dorm (Block A)', type: 'Dormitory', capacity: 96, status: 'Needs Repair', nextBooking: 'Inspection · Sat 09:00'),
        CampusFacility(id: 'fac-dining', name: 'Dining Hall & Kitchen', type: 'Hall', capacity: 320, status: 'Ready', nextBooking: 'Lunch Service · 13:15'),
        CampusFacility(id: 'fac-solar', name: 'Solar Inverter & LUKU Utility Room', type: 'Utility', capacity: 4, status: 'Ready', nextBooking: 'Monthly check · 01 Dec'),
      ]);
    }

    if (_maintenanceTickets.isEmpty) {
      _maintenanceTickets.addAll(const <MaintenanceTicket>[
        MaintenanceTicket(
          id: 'mnt-1',
          facilityName: 'Kilimanjaro Boys Dorm (Block A)',
          issue: 'Water pipe valve leaking in washroom wing B',
          priority: 'Urgent',
          assignedFundi: 'Fundi Juma (Plumbing)',
          estimatedCostTzs: 85000,
          status: 'Open',
          reportedBy: 'MWL. ELIZABETH MUSHI',
          timeLabel: '2h ago',
        ),
        MaintenanceTicket(
          id: 'mnt-2',
          facilityName: 'Chemistry Laboratory',
          issue: '3 Bunsen burner gas taps need rubber tubing replacement before NECTA practicals',
          priority: 'Urgent',
          assignedFundi: 'Lab Tech Ramadhani',
          estimatedCostTzs: 64000,
          status: 'In Progress',
          reportedBy: 'MWL. ZAINAB ALLY',
          timeLabel: 'Yesterday',
        ),
        MaintenanceTicket(
          id: 'mnt-3',
          facilityName: 'Main School Library',
          issue: '6 wooden study chairs loose screws — carpentry tightening',
          priority: 'Normal',
          assignedFundi: 'Fundi Peter (Carpentry)',
          estimatedCostTzs: 35000,
          status: 'Open',
          reportedBy: 'MWL. NEEMA KESSY',
          timeLabel: '2 days ago',
        ),
      ]);
    }

    if (_dormInspections.isEmpty) {
      _dormInspections.addAll(const <DormInspectionEntry>[
        DormInspectionEntry(
          id: 'insp-1',
          wingName: 'Kilimanjaro Wing',
          cleanliness: 'Satisfactory',
          note: 'All beds neatly made before 06:40; washroom valve repair reported to Fundi Juma.',
          inspector: 'MWL. ELIZABETH MUSHI',
          timeLabel: 'Today · 07:05',
        ),
        DormInspectionEntry(
          id: 'insp-2',
          wingName: 'Serengeti Wing',
          cleanliness: 'Excellent',
          note: 'Top dormitory hygiene award this week; lights-out respected at 22:00.',
          inspector: 'MWL. ASHA MWANGOSI',
          timeLabel: 'Yesterday · 22:10',
        ),
      ]);
    }

    _seedStudentLinkedDemoModules();
  }

  /// Links student-specific demo entries (TIE book loans, Sick Bay, Gate Pass,
  /// Conduct notes, and Afternoon/Evening multi-session attendance with realistic
  /// truant detection) once `_learners` is loaded (both Sample & Live modes).
  void _seedStudentLinkedDemoModules() {
    if (_learners.isEmpty) return;

    // Sync morning attendance into Afternoon & Evening sessions and seed 3 realistic
    // "Mkwepa Vipindi" (Present in Morning, Absent in Afternoon) alerts!
    final morningMap = _attendanceBySession['Morning 07:30']!;
    final afternoonMap = _attendanceBySession['Afternoon 14:00']!;
    final eveningMap = _attendanceBySession['Evening Prep']!;
    for (final l in _learners) {
      final am = morningMap[l.id] ?? _attendance[l.id] ?? 'Present';
      morningMap[l.id] = am;
      afternoonMap.putIfAbsent(l.id, () => am);
      eveningMap.putIfAbsent(l.id, () => am);
    }
    if (truantCount == 0 && _learners.length >= 12) {
      var marked = 0;
      for (final l in _learners) {
        if (morningMap[l.id] == 'Present') {
          afternoonMap[l.id] = 'Absent';
          marked++;
          if (marked >= 3) break;
        }
      }
    }

    if (_conductNotes.isEmpty && _learners.length >= 2) {
      _conductNotes.addAll(<LearnerConductNote>[
        LearnerConductNote(
          id: 'cond-1',
          learnerId: _learners[0].id,
          learnerName: _learners[0].name,
          pointsDelta: 5,
          category: 'Leadership',
          note: 'Organized Form 4 Physics peer-revision group before mock exams.',
          recordedBy: 'MWL. NEEMA KESSY',
          timeLabel: 'Today',
        ),
        LearnerConductNote(
          id: 'cond-2',
          learnerId: _learners[1].id,
          learnerName: _learners[1].name,
          pointsDelta: 5,
          category: 'Academic Effort',
          note: 'Improved Basic Mathematics score by +14% over Term 1 benchmark.',
          recordedBy: 'MWL. SAID NGOWI',
          timeLabel: 'Yesterday',
        ),
      ]);
    }

    if (_bookLoans.isEmpty && _learners.length >= 4) {
      _bookLoans.addAll(<BookLoan>[
        BookLoan(
          id: 'loan-1',
          bookId: 'bk-tie-phy-4',
          bookTitle: 'TIE Physics for Secondary Schools — Form Four',
          copyCode: 'TIE-PHY-F4-014',
          learnerId: _learners[0].id,
          learnerName: _learners[0].name,
          className: _learners[0].className,
          dueDateLabel: '15 Dec 2026',
          status: 'Borrowed',
          fineTzs: 0,
          issuedBy: 'MWL. NEEMA KESSY',
        ),
        BookLoan(
          id: 'loan-2',
          bookId: 'bk-tie-math-4',
          bookTitle: 'TIE Basic Mathematics — Form Four',
          copyCode: 'TIE-MTH-F4-022',
          learnerId: _learners[1].id,
          learnerName: _learners[1].name,
          className: _learners[1].className,
          dueDateLabel: 'Overdue · 25 Nov',
          status: 'Borrowed',
          fineTzs: 0,
          issuedBy: 'MWL. SAID NGOWI',
        ),
        BookLoan(
          id: 'loan-3',
          bookId: 'bk-kisw-riwaya',
          bookTitle: 'Takadini & Ngoswe (Fasihi Andishi O-Level)',
          copyCode: 'FAS-KSW-01-007',
          learnerId: _learners[2].id,
          learnerName: _learners[2].name,
          className: _learners[2].className,
          dueDateLabel: '18 Dec 2026',
          status: 'Borrowed',
          fineTzs: 0,
          issuedBy: 'MWL. BARAKA MSUYA',
        ),
      ]);
    }

    if (_sickBayVisits.isEmpty && _learners.length >= 6) {
      _sickBayVisits.addAll(<SickBayVisit>[
        SickBayVisit(
          id: 'sick-1',
          learnerId: _learners[3].id,
          learnerName: _learners[3].name,
          className: _learners[3].className,
          symptoms: 'Mild fever & headache after morning sports',
          treatment: 'Paracetamol 500mg, ORS hydration, temperature monitoring',
          disposition: 'Resting',
          parentNotified: true,
          recordedBy: 'MATRON ASHA MWANGOSI',
          timeLabel: 'Today · 10:40',
        ),
        SickBayVisit(
          id: 'sick-2',
          learnerId: _learners[4].id,
          learnerName: _learners[4].name,
          className: _learners[4].className,
          symptoms: 'Minor ankle sprain during football practice',
          treatment: 'Ice pack & crepe bandage applied',
          disposition: 'Returned to Class',
          parentNotified: true,
          recordedBy: 'MATRON ASHA MWANGOSI',
          timeLabel: 'Yesterday · 16:45',
        ),
      ]);
    }

    if (_gatePasses.isEmpty && _learners.length >= 6) {
      _gatePasses.addAll(<GatePassRecord>[
        GatePassRecord(
          id: 'gp-1',
          learnerId: _learners[5].id,
          learnerName: _learners[5].name,
          className: _learners[5].className,
          reason: 'Dental clinic appointment (Kinondoni Hospital)',
          escortName: _learners[5].guardianName,
          escortPhone: _learners[5].guardianPhone,
          status: 'Checked Out',
          approvedBy: 'DR. JOSEPHAT MWAKALINGA',
          timeLabel: 'Today · 11:15',
        ),
      ]);
    }
  }
}
