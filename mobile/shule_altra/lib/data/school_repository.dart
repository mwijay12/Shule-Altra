/// Backend abstraction for Shule Altra's workspace.
///
/// Two implementations exist:
///  * [DemoSchoolRepository] — offline sample data for Demo Mode and widget tests
///  * [FirestoreSchoolRepository] — live two-way Cloud Firestore + Storage/Cloudinary sync
library;

import 'dart:typed_data';

import 'demo_school_store.dart';
import 'learner.dart';

class StudentRecord {
  const StudentRecord({required this.learner, required this.extra});
  final Learner learner;
  final LearnerExtra extra;
}

abstract class SchoolRepository {
  Stream<SyncStatus> get syncStatus;

  Stream<DemoRoleAccount?> watchCurrentStaff(
    String uid, {
    String? email,
    bool emailVerified = false,
  });

  Stream<Set<String>> watchTeachingAssignments(String uid);

  Stream<SchoolIdentity> watchIdentity();

  Stream<List<StudentRecord>> watchStudents();

  Stream<List<FeeTransaction>> watchTransactions();

  Stream<Map<String, String>> watchAttendanceForDate(String isoDate);

  Stream<Map<String, Map<String, int>>> watchGrades({
    String term = 'Term 2',
    String examType = 'Annual',
    String academicYear = '2026',
  });

  Stream<List<HostelWing>> watchHostels();

  Stream<List<TransportRoute>> watchRoutes();

  Stream<List<CanteenSale>> watchCanteenSales();

  Stream<List<PettyCashExpense>> watchPettyCash();

  Stream<List<SchoolAsset>> watchAssets();

  Stream<List<StaffMember>> watchStaff();

  Stream<List<AuditEntry>> watchAudit();

  Stream<List<SchoolAnnouncement>> watchAnnouncements();

  Stream<List<ExamSession>> watchExamSessions();

  Stream<List<LibraryItem>> watchLibraryItems();

  Future<void> saveExamSession(ExamSession session, {required String actorUid});

  Future<void> addLibraryItem(LibraryItem item, {required String uploadedByUid});

  Future<void> markAttendance({
    required String studentId,
    required String studentName,
    required String className,
    required String isoDate,
    required String status,
    required String recordedBy,
  });

  Future<void> markClassPresent({
    required List<Learner> targets,
    required String isoDate,
    required String recordedBy,
  });

  Future<({String transactionId, double newBalance, String controlNumber})> recordFeePayment({
    required String studentId,
    required double amount,
    required String feeType,
    required String paymentMethod,
    required String recordedBy,
    String? controlNumber,
    String? notes,
  });

  Future<void> updateTransactionStatus({
    required String txId,
    required String status,
  });

  Future<void> recordGrade({
    required String studentId,
    required String studentName,
    required String className,
    required String subject,
    required int score,
    required String term,
    required String examType,
    required String academicYear,
    required String recordedBy,
    required String recordedByUid,
  });

  Future<void> enrollStudent({
    required Learner learner,
    required LearnerExtra extra,
    Uint8List? photoBytes,
  });

  Future<void> updateStudentDetails({
    required String studentId,
    required Map<String, dynamic> patch,
  });

  Future<String> uploadStudentPhoto({
    required String studentId,
    required Uint8List bytes,
  });

  Future<void> updateHostel(HostelWing hostel);

  Future<void> updateRoute(TransportRoute route);

  Future<void> recordCanteenSale({
    required Learner learner,
    required CanteenMenuItem menuItem,
    required String recordedBy,
  });

  Future<void> recordExpense({
    required String date,
    required String category,
    required String description,
    required int amount,
    required String payee,
    required String reference,
    required String recordedByUid,
    required String recordedByEmail,
  });

  Future<void> updateStaffRole({
    required String staffId,
    required String previousRole,
    required String nextRole,
    required String department,
    required String reason,
    required String actorUid,
    String? title,
  });

  Future<void> toggleStaffStatus({
    required String staffId,
    required bool active,
  });

  Future<void> addStaffMember(StaffMember member);

  Future<void> publishAnnouncement({
    required String title,
    required String body,
    required String audience,
    required String createdBy,
    required String createdByUid,
  });

  /// Physical TIE books and their loans.
  ///
  /// Mobile used to keep these in memory only, so a book registered on a phone
  /// existed on that phone until the app closed — and the clearance desk, which
  /// is what a parent is stopped by at the gate, could not see a loan from any
  /// other device. These four writes and the two streams move the register into
  /// `physical_books` and `book_loans`, which the web library reads.
  Stream<List<PhysicalBook>> watchPhysicalBooks();

  Stream<List<BookLoan>> watchBookLoans();

  Future<void> addPhysicalBook(PhysicalBook book, {required String actorUid});

  Future<bool> issueBookLoan(BookLoan loan, {required String actorUid});

  Future<void> returnBookLoan(String loanId, {required String actorUid});

  Future<void> markBookLoanLost(String loanId, {required String actorUid});

  Future<void> registerFcmToken({
    required String uid,
    required String token,
    required String platform,
  });

  Future<void> removeFcmToken({
    required String uid,
    required String token,
  });

  void dispose();
}
