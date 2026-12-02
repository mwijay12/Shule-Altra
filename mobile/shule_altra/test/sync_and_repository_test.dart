// ignore_for_file: close_sinks
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/data/audit_hash.dart';
import 'package:shule_altra_mobile/data/demo_school_store.dart';
import 'package:shule_altra_mobile/data/learner.dart';
import 'package:shule_altra_mobile/data/school_config.dart';
import 'package:shule_altra_mobile/data/school_repository.dart';

class _RecordingRepository implements SchoolRepository {
  _RecordingRepository({this.resolvedAccount});

  DemoRoleAccount? resolvedAccount;
  bool disposed = false;

  final syncCtrl = StreamController<SyncStatus>.broadcast();
  final staffProfileCtrl = StreamController<DemoRoleAccount?>.broadcast();
  final assignmentsCtrl = StreamController<Set<String>>.broadcast();
  final identityCtrl = StreamController<SchoolIdentity>.broadcast();
  final studentsCtrl = StreamController<List<StudentRecord>>.broadcast();
  final transactionsCtrl = StreamController<List<FeeTransaction>>.broadcast();
  final attendanceCtrl = StreamController<Map<String, String>>.broadcast();
  final gradesCtrl = StreamController<Map<String, Map<String, int>>>.broadcast();
  final hostelsCtrl = StreamController<List<HostelWing>>.broadcast();
  final routesCtrl = StreamController<List<TransportRoute>>.broadcast();
  final canteenCtrl = StreamController<List<CanteenSale>>.broadcast();
  final pettyCtrl = StreamController<List<PettyCashExpense>>.broadcast();
  final assetsCtrl = StreamController<List<SchoolAsset>>.broadcast();
  final staffListCtrl = StreamController<List<StaffMember>>.broadcast();
  final auditCtrl = StreamController<List<AuditEntry>>.broadcast();
  final announcementsCtrl = StreamController<List<SchoolAnnouncement>>.broadcast();
  final examSessionsCtrl = StreamController<List<ExamSession>>.broadcast();
  final libraryCtrl = StreamController<List<LibraryItem>>.broadcast();
  final physicalBooksCtrl = StreamController<List<PhysicalBook>>.broadcast();
  final bookLoansCtrl = StreamController<List<BookLoan>>.broadcast();

  final List<String> subscribedStreams = <String>[];
  final List<Map<String, dynamic>> recordedCalls = <Map<String, dynamic>>[];

  @override
  Stream<SyncStatus> get syncStatus => syncCtrl.stream;

  @override
  Stream<DemoRoleAccount?> watchCurrentStaff(
    String uid, {
    String? email,
    bool emailVerified = false,
  }) {
    subscribedStreams.add('currentStaff');
    Future<void>.microtask(() {
      if (!staffProfileCtrl.isClosed) {
        staffProfileCtrl.add(resolvedAccount);
      }
    });
    return staffProfileCtrl.stream;
  }

  @override
  Stream<Set<String>> watchTeachingAssignments(String uid) {
    subscribedStreams.add('teachingAssignments');
    return assignmentsCtrl.stream;
  }

  @override
  Stream<SchoolIdentity> watchIdentity() {
    subscribedStreams.add('identity');
    return identityCtrl.stream;
  }

  @override
  Stream<List<StudentRecord>> watchStudents() {
    subscribedStreams.add('students');
    return studentsCtrl.stream;
  }

  @override
  Stream<List<FeeTransaction>> watchTransactions() {
    subscribedStreams.add('transactions');
    return transactionsCtrl.stream;
  }

  @override
  Stream<Map<String, String>> watchAttendanceForDate(String isoDate) {
    subscribedStreams.add('attendance');
    return attendanceCtrl.stream;
  }

  @override
  Stream<Map<String, Map<String, int>>> watchGrades({
    String term = 'Term 2',
    String examType = 'Annual',
    String academicYear = '2026',
  }) {
    subscribedStreams.add('grades');
    return gradesCtrl.stream;
  }

  @override
  Stream<List<HostelWing>> watchHostels() {
    subscribedStreams.add('hostels');
    return hostelsCtrl.stream;
  }

  @override
  Stream<List<TransportRoute>> watchRoutes() {
    subscribedStreams.add('routes');
    return routesCtrl.stream;
  }

  @override
  Stream<List<CanteenSale>> watchCanteenSales() {
    subscribedStreams.add('canteen_sales');
    return canteenCtrl.stream;
  }

  @override
  Stream<List<PettyCashExpense>> watchPettyCash() {
    subscribedStreams.add('petty_cash');
    return pettyCtrl.stream;
  }

  @override
  Stream<List<SchoolAsset>> watchAssets() {
    subscribedStreams.add('assets');
    return assetsCtrl.stream;
  }

  @override
  Stream<List<StaffMember>> watchStaff() {
    subscribedStreams.add('staff');
    return staffListCtrl.stream;
  }

  @override
  Stream<List<AuditEntry>> watchAudit() {
    subscribedStreams.add('audit');
    return auditCtrl.stream;
  }

  @override
  Stream<List<SchoolAnnouncement>> watchAnnouncements() {
    subscribedStreams.add('announcements');
    return announcementsCtrl.stream;
  }

  @override
  Stream<List<ExamSession>> watchExamSessions() {
    subscribedStreams.add('exam_sessions');
    return examSessionsCtrl.stream;
  }

  @override
  Stream<List<LibraryItem>> watchLibraryItems() {
    subscribedStreams.add('library_items');
    return libraryCtrl.stream;
  }

  @override
  Stream<List<PhysicalBook>> watchPhysicalBooks() {
    subscribedStreams.add('physical_books');
    return physicalBooksCtrl.stream;
  }

  @override
  Stream<List<BookLoan>> watchBookLoans() {
    subscribedStreams.add('book_loans');
    return bookLoansCtrl.stream;
  }

  @override
  Future<void> addPhysicalBook(PhysicalBook book, {required String actorUid}) async {
    recordedCalls.add({
      'op': 'addPhysicalBook',
      'id': book.id,
      'totalCopies': book.totalCopies,
      'actorUid': actorUid,
    });
  }

  @override
  Future<bool> issueBookLoan(BookLoan loan, {required String actorUid}) async {
    recordedCalls.add({
      'op': 'issueBookLoan',
      'id': loan.id,
      'copyCode': loan.copyCode,
      'learnerId': loan.learnerId,
      'actorUid': actorUid,
    });
    return true;
  }

  @override
  Future<void> returnBookLoan(String loanId, {required String actorUid}) async {
    recordedCalls.add({'op': 'returnBookLoan', 'id': loanId, 'actorUid': actorUid});
  }

  @override
  Future<void> markBookLoanLost(String loanId, {required String actorUid}) async {
    recordedCalls.add({'op': 'markBookLoanLost', 'id': loanId, 'actorUid': actorUid});
  }

  @override
  Future<void> saveExamSession(ExamSession session, {required String actorUid}) async {
    recordedCalls.add({
      'op': 'saveExamSession',
      'id': session.id,
      'status': session.status,
      'actorUid': actorUid,
    });
  }

  @override
  Future<void> addLibraryItem(LibraryItem item, {required String uploadedByUid}) async {
    recordedCalls.add({
      'op': 'addLibraryItem',
      'id': item.id,
      'title': item.title,
      'uploadedByUid': uploadedByUid,
    });
  }

  @override
  Future<void> markAttendance({
    required String studentId,
    required String studentName,
    required String className,
    required String isoDate,
    required String status,
    required String recordedBy,
  }) async {
    recordedCalls.add({
      'op': 'markAttendance',
      'studentId': studentId,
      'isoDate': isoDate,
      'status': status,
    });
  }

  @override
  Future<void> markClassPresent({
    required List<Learner> targets,
    required String isoDate,
    required String recordedBy,
  }) async {
    recordedCalls.add({
      'op': 'markClassPresent',
      'count': targets.length,
      'isoDate': isoDate,
    });
  }

  @override
  Future<({String transactionId, double newBalance, String controlNumber})>
      recordFeePayment({
    required String studentId,
    required double amount,
    required String feeType,
    required String paymentMethod,
    required String recordedBy,
    String? controlNumber,
    String? notes,
  }) async {
    recordedCalls.add({
      'op': 'recordFeePayment',
      'studentId': studentId,
      'amount': amount,
      'paymentMethod': paymentMethod,
    });
    return (
      transactionId: 'tx-live-1',
      newBalance: 150000.0,
      controlNumber: controlNumber ?? 'REC-tx-live-1',
    );
  }

  @override
  Future<void> updateTransactionStatus({
    required String txId,
    required String status,
  }) async {
    recordedCalls.add({'op': 'updateTransactionStatus', 'txId': txId, 'status': status});
  }

  @override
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
  }) async {
    recordedCalls.add({
      'op': 'recordGrade',
      'gradeId': 'entry|$studentId|$term|$examType|$subject|$academicYear',
      'score': score,
      'recordedByUid': recordedByUid,
    });
  }

  @override
  Future<void> enrollStudent({
    required Learner learner,
    required LearnerExtra extra,
    Uint8List? photoBytes,
  }) async {
    recordedCalls.add({'op': 'enrollStudent', 'id': learner.id});
  }

  @override
  Future<void> updateStudentDetails({
    required String studentId,
    required Map<String, dynamic> patch,
  }) async {
    recordedCalls.add({'op': 'updateStudentDetails', 'studentId': studentId});
  }

  @override
  Future<String> uploadStudentPhoto({
    required String studentId,
    required Uint8List bytes,
  }) async {
    recordedCalls.add({'op': 'uploadStudentPhoto', 'studentId': studentId});
    return 'https://res.cloudinary.com/vrghalev/image/upload/v1/schools/school-001/students/$studentId.jpg';
  }

  @override
  Future<void> updateHostel(HostelWing hostel) async {
    recordedCalls.add({'op': 'updateHostel', 'name': hostel.name});
  }

  @override
  Future<void> updateRoute(TransportRoute route) async {
    recordedCalls.add({'op': 'updateRoute', 'name': route.name});
  }

  @override
  Future<void> recordCanteenSale({
    required Learner learner,
    required CanteenMenuItem menuItem,
    required String recordedBy,
  }) async {
    recordedCalls.add({
      'op': 'recordCanteenSale',
      'studentId': learner.id,
      'item': menuItem.item,
    });
  }

  @override
  Future<void> recordExpense({
    required String date,
    required String category,
    required String description,
    required int amount,
    required String payee,
    required String reference,
    required String recordedByUid,
    required String recordedByEmail,
  }) async {
    recordedCalls.add({'op': 'recordExpense', 'amount': amount, 'category': category});
  }

  @override
  Future<void> updateStaffRole({
    required String staffId,
    required String previousRole,
    required String nextRole,
    required String department,
    required String reason,
    required String actorUid,
    String? title,
  }) async {
    recordedCalls.add({
      'op': 'updateStaffRole',
      'staffId': staffId,
      'from': previousRole,
      'to': nextRole,
    });
  }

  @override
  Future<void> toggleStaffStatus({required String staffId, required bool active}) async {
    recordedCalls.add({'op': 'toggleStaffStatus', 'staffId': staffId, 'active': active});
  }

  @override
  Future<void> addStaffMember(StaffMember member) async {
    recordedCalls.add({'op': 'addStaffMember', 'id': member.id});
  }

  @override
  Future<void> publishAnnouncement({
    required String title,
    required String body,
    required String audience,
    required String createdBy,
    required String createdByUid,
  }) async {
    recordedCalls.add({
      'op': 'publishAnnouncement',
      'title': title,
      'audience': audience,
      'createdByUid': createdByUid,
    });
  }

  @override
  Future<void> registerFcmToken({
    required String uid,
    required String token,
    required String platform,
  }) async {
    recordedCalls.add({'op': 'registerFcmToken', 'uid': uid, 'token': token});
  }

  @override
  Future<void> removeFcmToken({required String uid, required String token}) async {
    recordedCalls.add({'op': 'removeFcmToken', 'uid': uid});
  }

  @override
  void dispose() {
    disposed = true;
    for (final c in <StreamController<dynamic>>[
      syncCtrl,
      staffProfileCtrl,
      assignmentsCtrl,
      identityCtrl,
      studentsCtrl,
      transactionsCtrl,
      attendanceCtrl,
      gradesCtrl,
      hostelsCtrl,
      routesCtrl,
      canteenCtrl,
      pettyCtrl,
      assetsCtrl,
      staffListCtrl,
      auditCtrl,
      announcementsCtrl,
    ]) {
      unawaited(c.close());
    }
  }
}

void main() {
  group('Schema parity & config', () {
    test('Learner.fromDocument handles both full live docs and partial enrolled docs', () {
      final full = Learner.fromDocument('ALT-2026-001', {
        'name': 'EDWARD CASTRO KILONZO',
        'class': 'Form 1',
        'type': 'Day',
        'status': 'Active',
        'guardianName': 'GODFREY SHAYO',
        'guardianPhone': '+255 7834 830 493',
        'balance': 201000,
        'attendanceStatus': 'Present',
        'photoUrl': 'https://res.cloudinary.com/vrghalev/image/upload/v1/schools/school-001/students/ALT-2026-001.jpg',
      });
      expect(full.photoUrl, contains('res.cloudinary.com/vrghalev'));
      expect(full.balance, 201000);
      expect(full.attendanceStatus, 'Present');

      final partial = Learner.fromDocument('ALT 2004', {
        'name': 'DAVID BYAN MWIJAGE',
        'class': 'Form 1',
        'type': 'Day',
        'guardianName': 'Mwijay ',
        'guardianPhone': '0764845478',
        'guardianEmail': 'mwijaydavie@gmail.com',
        'status': 'Active',
        'balance': 0,
        'photoUrl': '',
      });
      expect(partial.id, 'ALT 2004');
      expect(partial.balance, 0);
      expect(partial.photoUrl, isEmpty);
      expect(partial.attendanceStatus, isEmpty);
    });

    test('SchoolIdentity.fromDocument maps live config/identity fields cleanly', () {
      final id = SchoolIdentity.fromDocument({
        'name': 'ALTRA SECONDARY SCHOOL',
        'shortName': 'SHule Altra',
        'motto': 'Elimu Kwanza',
        'address': 'Plot 45, Ali Hassan Mwinyi Road, Kinondoni',
        'district': 'Kinondoni',
        'region': 'Dar es Salaam',
        'contactEmail': 'altrawaretechnology@gmail.com',
        'contactPhone': '+255 790942616',
        'centerId': 'SD-2026-0421',
        'logo': '',
      });
      expect(id.name, 'ALTRA SECONDARY SCHOOL');
      expect(id.centerId, 'SD-2026-0421');
      expect(id.locationLabel, 'Kinondoni, Dar es Salaam · TZ');
    });

    test('SchoolFirebaseConfig detects Cloudinary preset and storage bucket', () {
      const cfg = SchoolFirebaseConfig(
        projectId: 'studio-2181801796-1fa72',
        expectedProjectId: 'studio-2181801796-1fa72',
        apiKey: 'AIzaTest',
        appId: '1:771091382425:android:abc',
        senderId: '771091382425',
        googleServerClientId: '',
        cloudinaryCloudName: 'vrghalev',
        cloudinaryUploadPreset: 'shule_students',
      );
      expect(cfg.hasCloudinary, isTrue);
      expect(cfg.resolvedStorageBucket, 'studio-2181801796-1fa72.firebasestorage.app');
      expect(cfg.options.storageBucket, 'studio-2181801796-1fa72.firebasestorage.app');
      expect(
        SchoolFirebaseConfig.cloudinaryThumb(
          'https://res.cloudinary.com/vrghalev/image/upload/v17123/schools/school-001/students/s1.jpg',
          size: 200,
        ),
        'https://res.cloudinary.com/vrghalev/image/upload/c_fill,g_face,w_200,h_200,q_auto,f_auto/v17123/schools/school-001/students/s1.jpg',
      );
      expect(
        SchoolFirebaseConfig.cloudinaryThumb('https://example.com/photo.jpg'),
        'https://example.com/photo.jpg',
      );
    });
  });

  group('Audit SHA-256 hash chain parity', () {
    test('matches live Firestore audit entry #1 byte-for-byte', () {
      final hash = computeAuditHash(
        seq: 1,
        at: '2026-11-29T06:46:29.853Z',
        actorUid: '3XdDWxAbWecb0Pev0K9uEaatqQm2',
        actorRole: 'SUPER_ADMIN',
        action: 'update',
        collection: 'assets',
        documentId: 'asset-001',
        changes: const <Map<String, dynamic>>[
          {'field': 'condition', 'before': 'Good', 'after': 'Broken'},
          {'field': 'status', 'before': 'Operational', 'after': 'Faulty'},
        ],
        severity: 'info',
        prevHash: 'GENESIS',
      );
      expect(hash, '7d19cefa99f5fb4065ef8931c4279a1f7c3de2b663515454a297a1752400338a');
    });
  });

  group('Two-way workspace sync & role isolation', () {
    test('HOSTEL role subscribes only to students, hostels, identity — never transactions or grades', () async {
      final workspace = SchoolWorkspace();
      addTearDown(workspace.dispose);
      final repo = _RecordingRepository(
        resolvedAccount: const DemoRoleAccount(
          uid: 'u-hostel',
          email: 'warden@shule.pro',
          fullName: 'MWL. ELIZABETH MUSHI',
          role: 'HOSTEL',
          label: 'Warden',
          title: 'Boarding Master',
          department: 'Boarding & Hostels',
          scope: 'Hostels only',
        ),
      );

      final resolved = await workspace.attachLiveRepository(repo, uid: 'u-hostel');
      expect(resolved?.role, 'HOSTEL');
      expect(workspace.isLive, isTrue);
      expect(repo.subscribedStreams, containsAll(['currentStaff', 'identity', 'students', 'hostels']));
      expect(repo.subscribedStreams, isNot(contains('transactions')));
      expect(repo.subscribedStreams, isNot(contains('grades')));
      expect(repo.subscribedStreams, isNot(contains('routes')));
      expect(repo.subscribedStreams, isNot(contains('canteen_sales')));
    });

    test('rejects unauthorized or inactive staff cleanly without leaving live state open', () async {
      final workspace = SchoolWorkspace();
      addTearDown(workspace.dispose);
      final repo = _RecordingRepository(resolvedAccount: null);

      final resolved = await workspace.attachLiveRepository(
        repo,
        uid: 'unknown-uid',
        email: 'outsider@example.com',
      );
      await pumpEventQueue();

      expect(resolved, isNull);
      expect(workspace.isLive, isFalse);
      expect(workspace.lastSyncError, contains('outsider@example.com'));
      expect(repo.disposed, isTrue);
    });

    test('forwards two-way mutations and cleans up streams on detachLiveRepository', () async {
      final workspace = SchoolWorkspace();
      addTearDown(workspace.dispose);
      final repo = _RecordingRepository(
        resolvedAccount: const DemoRoleAccount(
          uid: 'u-admin',
          email: 'davidbyanmwijage@gmail.com',
          fullName: 'DAVID ERICK MWIJAGE',
          role: 'ADMIN',
          label: 'Super Admin',
          title: 'Install Owner',
          department: 'Administration',
          scope: 'Full governance',
        ),
      );

      final resolved = await workspace.attachLiveRepository(
        repo,
        uid: 'u-admin',
        email: 'davidbyanmwijage@gmail.com',
        emailVerified: true,
      );
      expect(resolved?.role, 'ADMIN');

      const learner = Learner(
        id: 'ALT-2026-001',
        name: 'EDWARD CASTRO KILONZO',
        className: 'Form 1',
        status: 'Active',
        guardianName: 'GODFREY SHAYO',
        guardianPhone: '+255 7834 830 493',
        guardianEmail: '',
        balance: 201000,
        type: 'Day',
      );
      repo.studentsCtrl.add(const [
        StudentRecord(
          learner: learner,
          extra: LearnerExtra(
            expectedFee: 450000,
            arrears: 0,
            totalPaid: 249000,
            conductPoints: 82,
            hostel: '',
            route: 'Mbezi Beach - Kawe',
            lastAttendanceUpdate: '08:15',
            gender: 'Male',
          ),
        ),
      ]);
      await pumpEventQueue();
      expect(workspace.learners.length, 1);

      workspace.setAttendance('ALT-2026-001', 'Late');
      workspace.recordPayment(
        studentId: 'ALT-2026-001',
        amount: 51000,
        feeType: 'Tuition',
        paymentMethod: 'M-Pesa',
      );
      workspace.updateScore('ALT-2026-001', 'Mathematics', 88);
      await pumpEventQueue();

      expect(workspace.learners.single.balance, 150000);
      expect(workspace.paidFor(workspace.learners.single), 300000);
      expect(repo.recordedCalls.any((c) => c['op'] == 'markAttendance' && c['status'] == 'Late'), isTrue);
      expect(repo.recordedCalls.any((c) => c['op'] == 'recordFeePayment' && c['amount'] == 51000), isTrue);
      expect(
        repo.recordedCalls.any(
          (c) =>
              c['op'] == 'recordGrade' &&
              c['gradeId'] == 'entry|ALT-2026-001|Term 2|Annual|Mathematics|2026' &&
              c['score'] == 88,
        ),
        isTrue,
      );

      await workspace.detachLiveRepository(reseedDemo: true);
      expect(repo.disposed, isTrue);
      expect(workspace.isLive, isFalse);
      expect(workspace.syncStatus, SyncStatus.demo);
      expect(workspace.learners.length, 150);
    });

    test('issues, returns and writes off TIE books through the school register', () async {
      final workspace = SchoolWorkspace();
      addTearDown(workspace.dispose);
      final repo = _RecordingRepository(
        resolvedAccount: const DemoRoleAccount(
          uid: 'u-teacher',
          email: 'teacher@shule.pro',
          fullName: 'TEACHER ONE',
          role: 'TEACHER',
          label: 'Teacher',
          title: 'Academic Master',
          department: 'Academics',
          scope: 'Library keeping',
        ),
      );
      await workspace.attachLiveRepository(repo, uid: 'u-teacher');
      await pumpEventQueue();
      expect(repo.subscribedStreams, contains('physical_books'));
      expect(repo.subscribedStreams, contains('book_loans'));

      // Live mode shows the school's register, never the seeded demo shelf, so
      // the first snapshots replace whatever the demo had on it.
      const learner = Learner(
        id: 'ALT-2026-001',
        name: 'EDWARD CASTRO KILONZO',
        className: 'Form 1',
        status: 'Active',
        guardianName: 'GODFREY SHAYO',
        guardianPhone: '+255 7834 830 493',
        guardianEmail: '',
        balance: 0,
        type: 'Day',
      );
      repo.physicalBooksCtrl.add(const []);
      repo.bookLoansCtrl.add(const []);
      repo.studentsCtrl.add(const [
        StudentRecord(
          learner: learner,
          extra: LearnerExtra(
            expectedFee: 450000,
            arrears: 0,
            totalPaid: 450000,
            conductPoints: 80,
            hostel: '',
            route: '',
            lastAttendanceUpdate: '',
            gender: 'Male',
          ),
        ),
      ]);
      await pumpEventQueue();
      expect(workspace.bookLoans, isEmpty, reason: 'the demo shelf is replaced, not merged');

      // A book registered on the phone must reach the shared register, or the
      // web library has nothing to show and the clearance page cannot see it.
      final book = workspace.registerPhysicalBook(
        title: 'TIE Biology Form 4',
        subject: 'Biology',
        formLevel: 'Form 4',
        code: 'tie-bio-f4',
        shelf: 'b2',
        totalCopies: 3,
        replacementCostTzs: 20000,
      );
      await pumpEventQueue();
      expect(
        repo.recordedCalls.any(
          (c) => c['op'] == 'addPhysicalBook' && c['id'] == book.id && c['actorUid'] == 'u-teacher',
        ),
        isTrue,
      );
      expect(book.code, 'TIE-BIO-F4', reason: 'codes are compared upper-case everywhere');
      expect(book.availableCopies, 3);

      expect(workspace.learners.single.id, learner.id);
      expect(
        workspace.borrowPhysicalBook(
          bookId: book.id,
          learner: learner,
          copyCode: 'TIE-BIO-F4-01',
          dueDateLabel: 'End of Term',
        ),
        isTrue,
      );
      await pumpEventQueue();
      final loan = workspace.bookLoans.single;
      expect(loan.id, '${book.id}__TIE-BIO-F4-01', reason: 'one copy, one document');
      expect(
        repo.recordedCalls.any(
          (c) => c['op'] == 'issueBookLoan' && c['id'] == loan.id && c['actorUid'] == 'u-teacher',
        ),
        isTrue,
      );
      expect(workspace.physicalBooks.single.availableCopies, 2);

      // The same copy cannot be handed to a second learner while it is out.
      expect(
        workspace.borrowPhysicalBook(
          bookId: book.id,
          learner: const Learner(
            id: 'ALT-2026-002',
            name: 'AMINA HASSAN MWINYI',
            className: 'Form 1',
            status: 'Active',
            guardianName: 'HASSAN MWINYI',
            guardianPhone: '+255 712 000 000',
            guardianEmail: '',
            balance: 0,
            type: 'Day',
          ),
          copyCode: 'TIE-BIO-F4-01',
          dueDateLabel: 'End of Term',
        ),
        isFalse,
      );

      workspace.returnPhysicalBook(loan.id);
      await pumpEventQueue();
      expect(
        repo.recordedCalls.any((c) => c['op'] == 'returnBookLoan' && c['id'] == loan.id),
        isTrue,
      );
      expect(workspace.physicalBooks.single.availableCopies, 3);
      expect(workspace.unreturnedBooksFor(learner.id), isEmpty);

      // A write-off costs the replacement price and shows up as an unpaid fine.
      expect(
        workspace.borrowPhysicalBook(
          bookId: book.id,
          learner: learner,
          copyCode: 'TIE-BIO-F4-01',
          dueDateLabel: 'End of Term',
        ),
        isTrue,
      );
      await pumpEventQueue();
      final live = workspace.bookLoans.firstWhere((l) => l.status == 'Borrowed');
      workspace.markBookLost(live.id);
      await pumpEventQueue();
      expect(
        repo.recordedCalls.any((c) => c['op'] == 'markBookLoanLost' && c['id'] == live.id),
        isTrue,
      );
      expect(workspace.unpaidBookFinesFor(learner.id), 20000);
      // The lost copy left the school for good, so the shelf is short one book
      // and the school still owes itself the replacement price.
      expect(workspace.physicalBooks.single.availableCopies, 2);
      expect(workspace.physicalBooks.single.borrowedCopies, 1);
      expect(workspace.unreturnedBooksFor(learner.id).single.status, 'Lost');
    });

    test('triggers live alerts only for new remote announcements and syncs outbound broadcasts', () async {
      final workspace = SchoolWorkspace();
      addTearDown(workspace.dispose);
      final alerts = <(String, String)>[];
      workspace.onLiveNotification = (title, body) => alerts.add((title, body));

      final repo = _RecordingRepository(
        resolvedAccount: const DemoRoleAccount(
          uid: 'u-teacher',
          email: 'teacher@shule.pro',
          fullName: 'TEACHER ONE',
          role: 'TEACHER',
          label: 'Teacher',
          title: 'Academic Master',
          department: 'Academics',
          scope: 'Grades & Attendance',
        ),
      );

      await workspace.attachLiveRepository(repo, uid: 'u-teacher');
      await pumpEventQueue();

      // First snapshot populates backlog silently without notification spam.
      repo.announcementsCtrl.add(const [
        SchoolAnnouncement(
          id: 'ann-old',
          title: 'Existing circular',
          body: 'Already sent yesterday',
          audience: 'Staff Only',
          timeLabel: '1d ago',
          unread: true,
          createdByUid: 'u-admin',
        ),
      ]);
      await pumpEventQueue();
      expect(alerts, isEmpty);
      expect(workspace.announcements.length, 1);

      // Remote announcement from another device triggers local notification alert.
      repo.announcementsCtrl.add(const [
        SchoolAnnouncement(
          id: 'ann-new',
          title: 'Parade at 07:30',
          body: 'All teachers report to Assembly Hall.',
          audience: 'Staff Only',
          timeLabel: 'Just now',
          unread: true,
          createdByUid: 'u-admin',
        ),
        SchoolAnnouncement(
          id: 'ann-old',
          title: 'Existing circular',
          body: 'Already sent yesterday',
          audience: 'Staff Only',
          timeLabel: '1d ago',
          unread: true,
          createdByUid: 'u-admin',
        ),
      ]);
      await pumpEventQueue();
      expect(alerts.length, 1);
      expect(alerts.single.$1, contains('Parade at 07:30'));

      // Sending announcement from mobile writes to Firestore.
      workspace.addAnnouncement('Form 4 Mock', 'Results published.', audience: 'All Guardians & Staff');
      await pumpEventQueue();
      expect(
        repo.recordedCalls.any(
          (c) =>
              c['op'] == 'publishAnnouncement' &&
              c['title'] == 'Form 4 Mock' &&
              c['createdByUid'] == 'u-teacher',
        ),
        isTrue,
      );
    });
  });
}
