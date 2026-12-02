/// Live Cloud Firestore + Cloudinary implementation of [SchoolRepository].
///
/// Shares the exact schema, deterministic IDs, atomic fee transaction math, and
/// SHA-256 hash-chained audit trail with the Next.js web dashboard under
/// `schools/{schoolId}/...`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import 'audit_hash.dart';
import 'demo_school_store.dart';
import 'learner.dart';
import 'school_config.dart';
import 'school_repository.dart';

const String kSuperAdminEmail = 'davidbyanmwijage@gmail.com';

class FirestoreSchoolRepository implements SchoolRepository {
  FirestoreSchoolRepository({
    required FirebaseFirestore firestore,
    this.schoolId = 'school-001',
    this.config,
    http.Client? httpClient,
    DemoRoleAccount? initialActor,
  })  : _db = firestore,
        _http = httpClient ?? http.Client(),
        _ownsHttpClient = httpClient == null,
        _actor = initialActor;

  final FirebaseFirestore _db;
  final String schoolId;
  final SchoolFirebaseConfig? config;
  final http.Client _http;
  final bool _ownsHttpClient;

  final StreamController<SyncStatus> _syncController =
      StreamController<SyncStatus>.broadcast();
  SyncStatus _lastStatus = SyncStatus.syncing;
  DemoRoleAccount? _actor;
  Future<void> _auditQueue = Future<void>.value();
  bool _disposed = false;

  void setActor(DemoRoleAccount? actor) {
    _actor = actor;
  }

  DocumentReference<Map<String, dynamic>> get _schoolRef =>
      _db.collection('schools').doc(schoolId);

  @override
  Stream<SyncStatus> get syncStatus => _syncController.stream;

  void _emitStatus(SnapshotMetadata meta) {
    if (_disposed) return;
    final next = meta.hasPendingWrites
        ? SyncStatus.syncing
        : meta.isFromCache
            ? SyncStatus.offline
            : SyncStatus.synced;
    if (next != _lastStatus) {
      _lastStatus = next;
      _syncController.add(next);
    }
  }

  void reportSyncError() {
    if (_disposed) return;
    if (_lastStatus != SyncStatus.error) {
      _lastStatus = SyncStatus.error;
      _syncController.add(SyncStatus.error);
    }
  }

  @override
  Stream<DemoRoleAccount?> watchCurrentStaff(
    String uid, {
    String? email,
    bool emailVerified = false,
  }) {
    final normalizedEmail = (email ?? '').trim().toLowerCase();
    final isOwner = emailVerified && normalizedEmail == kSuperAdminEmail;

    return _schoolRef
        .collection('staff')
        .doc(uid)
        .snapshots(includeMetadataChanges: true)
        .asyncMap((snap) async {
      _emitStatus(snap.metadata);
      final data = snap.data();
      if (isOwner) {
        final account = DemoRoleAccount(
          uid: uid,
          email: normalizedEmail,
          fullName: _str(data?['fullName'], fallback: 'DAVID ERICK MWIJAGE'),
          role: 'ADMIN',
          label: 'Super Admin',
          title: _str(data?['title'], fallback: 'Install Owner'),
          department: _str(data?['department'], fallback: 'Administration'),
          scope: 'Full school governance',
          subjectSpecialty: _str(data?['subjectSpecialty'], fallback: 'Administration'),
        );
        _actor = account;
        return account;
      }

      if (!snap.exists || data == null) {
        // Check if Admin pre-authorized this verified email via `staff_invites/{email}`
        // so teachers/staff can sign in effortlessly via Google Sign-In or Email!
        if (emailVerified && normalizedEmail.isNotEmpty) {
          final claimed = await _tryClaimStaffInvite(uid: uid, normalizedEmail: normalizedEmail);
          if (claimed != null) {
            _actor = claimed;
            return claimed;
          }
        }
        _actor = null;
        return null;
      }
      final active = data['active'] is bool ? data['active'] as bool : true;
      if (!active) {
        _actor = null;
        return null;
      }

      final role = _str(data['role'], fallback: 'TEACHER').toUpperCase();
      final account = DemoRoleAccount(
        uid: uid,
        email: _str(data['email'], fallback: normalizedEmail),
        fullName: _str(data['fullName'], fallback: normalizedEmail),
        role: role,
        label: _labelForRole(role),
        title: _str(data['title'], fallback: _labelForRole(role)),
        department: _str(data['department'], fallback: 'General'),
        scope: RoleAccess.forRole(role).summary,
        subjectSpecialty: _str(data['subjectSpecialty'], fallback: _str(data['notes'])),
      );
      _actor = account;
      return account;
    });
  }

  /// Claims a pre-authorized `staff_invites/{normalizedEmail}` document into
  /// `staff/{uid}` strictly adhering to `validStaffInviteClaim` in `firestore.rules`.
  Future<DemoRoleAccount?> _tryClaimStaffInvite({
    required String uid,
    required String normalizedEmail,
  }) async {
    try {
      final inviteSnap = await _schoolRef
          .collection('staff_invites')
          .doc(normalizedEmail)
          .get();
      final invite = inviteSnap.data();
      if (!inviteSnap.exists || invite == null) return null;
      final active = invite['active'] is bool ? invite['active'] as bool : false;
      if (!active) return null;

      final role = _str(invite['role'], fallback: 'TEACHER').toUpperCase();
      if (role == 'SUPER_ADMIN') return null;
      final fullName = _str(invite['fullName'], fallback: normalizedEmail.toUpperCase());
      final department = _str(invite['department'], fallback: 'General');
      final title = _str(invite['title'], fallback: _labelForRole(role));
      final staffNo = _str(invite['staffNo']);
      final phone = _str(invite['phone']);
      final todayIso = DateTime.now().toIso8601String().split('T').first;

      await _schoolRef.collection('staff').doc(uid).set(<String, dynamic>{
        'id': uid,
        'role': role,
        'email': normalizedEmail,
        'active': true,
        'department': department,
        'title': title,
        'fullName': fullName,
        'claimedFromInvite': true,
        if (staffNo.isNotEmpty) 'staffNo': staffNo,
        if (phone.isNotEmpty) 'phone': phone,
        'joinedDate': todayIso,
        'createdAt': FieldValue.serverTimestamp(),
        'claimedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      return DemoRoleAccount(
        uid: uid,
        email: normalizedEmail,
        fullName: fullName,
        role: role,
        label: _labelForRole(role),
        title: title,
        department: department,
        scope: RoleAccess.forRole(role).summary,
        subjectSpecialty: _str(invite['notes']),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<Set<String>> watchTeachingAssignments(String uid) {
    return _schoolRef
        .collection('staff')
        .doc(uid)
        .collection('teachingAssignments')
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.id).toSet());
  }

  @override
  Stream<SchoolIdentity> watchIdentity() {
    return _schoolRef
        .collection('config')
        .doc('identity')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      final data = snap.data();
      if (!snap.exists || data == null) return SchoolIdentity.fallback;
      return SchoolIdentity.fromDocument(data);
    });
  }

  @override
  Stream<List<StudentRecord>> watchStudents() {
    return _schoolRef
        .collection('students')
        .orderBy('name')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        final learner = Learner.fromDocument(doc.id, data);
        final extra = LearnerExtra(
          expectedFee:
              _num(data['totalFeesExpected']) ?? (SchoolProfile.annualFeeByClass[learner.className] ?? 450000),
          arrears: _num(data['arrears']) ?? 0,
          totalPaid: _num(data['totalPaid']) ?? 0,
          conductPoints: _int(data['conductPoints']) ?? 100,
          hostel: _str(data['hostel']),
          hostelRoom: _str(data['hostelRoom']),
          route: _str(data['route']),
          lastAttendanceUpdate: _str(data['lastAttendanceUpdate'], fallback: '08:15'),
          gender: _str(data['gender'], fallback: 'Female'),
        );
        return StudentRecord(learner: learner, extra: extra);
      }).toList();
    });
  }

  @override
  Stream<List<FeeTransaction>> watchTransactions() {
    return _schoolRef
        .collection('transactions')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      final list = snap.docs.map((doc) {
        final data = doc.data();
        final meta = data['metadata'];
        final metaClass = meta is Map ? _str(meta['class']) : '';
        final className = _str(data['class']).isNotEmpty ? _str(data['class']) : metaClass;
        final createdAt = _parseTimestamp(data['createdAt'] ?? data['reconciledAt']);
        final sortOrder = createdAt != null ? -createdAt.millisecondsSinceEpoch ~/ 1000 : 0;
        final dateLabel = _formatDateLabel(createdAt);

        return FeeTransaction(
          id: doc.id,
          studentId: _str(data['studentId']),
          studentName: _str(data['studentName']),
          className: className,
          amount: _num(data['amount']) ?? 0,
          feeType: _str(data['feeType'], fallback: 'Tuition'),
          paymentMethod: _str(data['paymentMethod'], fallback: 'ClickPesa'),
          controlNumber: _str(data['controlNumber'], fallback: doc.id),
          status: _str(data['status'], fallback: 'Pending'),
          recordedBy: _str(data['recordedBy'], fallback: 'Accounts office'),
          dateLabel: dateLabel,
          sortOrder: sortOrder,
        );
      }).toList();
      list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return list;
    });
  }

  @override
  Stream<Map<String, String>> watchAttendanceForDate(String isoDate) {
    return _schoolRef
        .collection('attendance')
        .where('date', isEqualTo: isoDate)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      final map = <String, String>{};
      for (final doc in snap.docs) {
        final data = doc.data();
        final studentId = _str(data['studentId']);
        final status = _str(data['status']);
        if (studentId.isNotEmpty && status.isNotEmpty) {
          map[studentId] = status;
        }
      }
      return map;
    });
  }

  @override
  Stream<Map<String, Map<String, int>>> watchGrades({
    String term = 'Term 2',
    String examType = 'Annual',
    String academicYear = '2026',
  }) {
    return _schoolRef
        .collection('grades')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      final scores = <String, Map<String, int>>{};
      final matchedScores = <String, Map<String, int>>{};

      for (final doc in snap.docs) {
        final data = doc.data();
        final studentId = _str(data['studentId']);
        final subject = _str(data['subject']);
        final score = _int(data['score']);
        if (studentId.isEmpty || subject.isEmpty || score == null) continue;

        final docTerm = _str(data['term']);
        final docExam = _str(data['examType']);
        final docYear = _str(data['academicYear']);

        (scores[studentId] ??= <String, int>{})[subject] = score.clamp(0, 100);

        if ((docTerm.isEmpty || docTerm == term) &&
            (docExam.isEmpty || docExam == examType) &&
            (docYear.isEmpty || docYear == academicYear)) {
          (matchedScores[studentId] ??= <String, int>{})[subject] = score.clamp(0, 100);
        }
      }

      // Prefer exact term/exam/year match, falling back to overall scores per student
      // when a student only has marks recorded in another term.
      if (matchedScores.isNotEmpty) {
        for (final entry in scores.entries) {
          matchedScores.putIfAbsent(entry.key, () => entry.value);
        }
        return matchedScores;
      }
      return scores;
    });
  }

  @override
  Stream<List<HostelWing>> watchHostels() {
    return _schoolRef
        .collection('hostels')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        return HostelWing(
          id: doc.id,
          name: _str(data['name'], fallback: doc.id),
          type: _str(data['type'], fallback: 'Boys'),
          warden: _str(data['warden']),
          block: _str(data['block']),
          rooms: _int(data['rooms']) ?? 0,
          capacity: _int(data['capacity']) ?? 0,
          status: _str(data['status'], fallback: 'Operational'),
        );
      }).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
    });
  }

  @override
  Stream<List<TransportRoute>> watchRoutes() {
    return _schoolRef
        .collection('routes')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        return TransportRoute(
          id: doc.id,
          name: _str(data['name'], fallback: doc.id),
          driver: _str(data['driver']),
          phone: _str(data['phone']),
          vehicle: _str(data['vehicle']),
          status: _str(data['status'], fallback: 'Active'),
          departureTime: _str(data['departureTime'], fallback: '06:00 AM'),
          capacity: _int(data['capacity']) ?? 49,
        );
      }).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
    });
  }

  @override
  Stream<List<CanteenSale>> watchCanteenSales() {
    return _schoolRef
        .collection('canteen_sales')
        .orderBy('createdAt', descending: true)
        .limit(60)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        final createdAt = _parseTimestamp(data['createdAt']);
        return CanteenSale(
          id: doc.id,
          studentId: _str(data['studentId']),
          studentName: _str(data['studentName']),
          item: _str(data['item']),
          amount: _num(data['amount']) ?? 0,
          timeLabel: _formatTimeAgo(createdAt),
        );
      }).toList();
    });
  }

  @override
  Stream<List<PettyCashExpense>> watchPettyCash() {
    return _schoolRef
        .collection('petty_cash')
        .orderBy('createdAt', descending: true)
        .limit(60)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        final createdAt = _parseTimestamp(data['createdAt'] ?? data['date']);
        return PettyCashExpense(
          id: doc.id,
          department: _str(data['department'], fallback: 'Administration'),
          category: _str(data['category'], fallback: 'General'),
          description: _str(data['description']),
          amount: _num(data['amount']) ?? 0,
          status: _str(data['status'], fallback: 'Pending'),
          dateLabel: _formatDateLabel(createdAt),
        );
      }).toList();
    });
  }

  @override
  Stream<List<SchoolAsset>> watchAssets() {
    return _schoolRef
        .collection('assets')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        final tag = _str(data['assetTag']).isNotEmpty
            ? _str(data['assetTag'])
            : _str(data['tag'], fallback: doc.id);
        return SchoolAsset(
          id: doc.id,
          tag: tag,
          name: _str(data['name']),
          category: _str(data['category']),
          location: _str(data['location']),
          condition: _str(data['condition'], fallback: 'Good'),
          status: _str(data['status'], fallback: 'Operational'),
          value: _num(data['value']) ?? 0,
        );
      }).toList()
        ..sort((a, b) => a.tag.compareTo(b.tag));
    });
  }

  @override
  Stream<List<StaffMember>> watchStaff() {
    return _schoolRef
        .collection('staff')
        .orderBy('fullName')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        return StaffMember(
          id: doc.id,
          staffNo: _str(data['staffNo'], fallback: doc.id),
          fullName: _str(data['fullName'], fallback: 'Staff member'),
          role: _str(data['role'], fallback: 'TEACHER').toUpperCase(),
          department: _str(data['department'], fallback: 'General'),
          title: _str(data['title']),
          email: _str(data['email']),
          phone: _str(data['phone']),
          active: data['active'] is bool ? data['active'] as bool : true,
        );
      }).toList();
    });
  }

  @override
  Stream<List<AuditEntry>> watchAudit() {
    return _schoolRef
        .collection('audit')
        .orderBy('seq', descending: true)
        .limit(40)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        final actorMap = data['actor'] is Map ? data['actor'] as Map : const {};
        final targetMap = data['target'] is Map ? data['target'] as Map : const {};
        final actorName = _str(actorMap['name']).isNotEmpty
            ? _str(actorMap['name'])
            : _str(actorMap['email'], fallback: 'Staff');
        final action = _str(data['summary']).isNotEmpty
            ? _str(data['summary'])
            : _str(data['action'], fallback: 'update');
        final target = _str(targetMap['label']).isNotEmpty
            ? _str(targetMap['label'])
            : '${_str(targetMap['collection'])}/${_str(targetMap['documentId'])}';
        final at = _parseTimestamp(data['recordedAt'] ?? data['at']);
        return AuditEntry(
          actor: actorName,
          action: action,
          target: target,
          timeLabel: _formatTimeAgo(at),
        );
      }).toList();
    });
  }

  @override
  Stream<List<SchoolAnnouncement>> watchAnnouncements() {
    return _schoolRef
        .collection('announcements')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        final at = _parseTimestamp(data['createdAt']);
        return SchoolAnnouncement(
          id: doc.id,
          title: _str(data['title'], fallback: 'School notice'),
          body: _str(data['body']),
          audience: _str(data['audience'], fallback: 'All Guardians & Staff'),
          timeLabel: _formatTimeAgo(at),
          unread: true,
          createdByUid: _str(data['createdByUid']),
        );
      }).toList();
    });
  }

  @override
  Stream<List<ExamSession>> watchExamSessions() {
    return _schoolRef
        .collection('exam_sessions')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        final pub = _parseTimestamp(data['publishedAt']);
        return ExamSession(
          id: doc.id,
          academicYear: _str(data['academicYear'], fallback: '2026'),
          term: _str(data['term'], fallback: 'Term 2'),
          examType: _str(data['examType'], fallback: 'Annual'),
          status: _str(data['status'], fallback: 'open_entry'),
          title: _str(data['title'], fallback: doc.id),
          publishedBy: _str(data['publishedBy']),
          publishedAtLabel: pub != null ? _formatDateLabel(pub) : '',
        );
      }).toList()
        ..sort((a, b) => b.id.compareTo(a.id));
    });
  }

  @override
  Stream<List<LibraryItem>> watchLibraryItems() {
    return _schoolRef
        .collection('library_items')
        .orderBy('createdAt', descending: true)
        .limit(80)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) {
        final data = doc.data();
        return LibraryItem(
          id: doc.id,
          title: _str(data['title'], fallback: 'Study resource'),
          category: _str(data['category'], fallback: 'past_paper'),
          examLevel: _str(data['examLevel'], fallback: 'CSEE'),
          subject: _str(data['subject'], fallback: 'General'),
          year: _int(data['year']) ?? DateTime.now().year,
          fileKey: _str(data['fileKey']),
          fileUrl: _str(data['fileUrl']),
          fileSizeBytes: _int(data['fileSizeBytes']) ?? 0,
          markingSchemeId: _str(data['markingSchemeId']),
          summaryText: _str(data['summaryText']),
          uploadedBy: _str(data['uploadedBy'], fallback: 'School Staff'),
        );
      }).toList();
    });
  }

  @override
  Future<void> saveExamSession(ExamSession session, {required String actorUid}) async {
    final payload = <String, dynamic>{
      'academicYear': session.academicYear,
      'term': session.term,
      'examType': session.examType,
      'status': session.status,
      'title': session.title,
      'updatedByUid': actorUid,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (session.status == 'published' || session.status == 'locked') {
      payload['publishedBy'] = session.publishedBy.isNotEmpty
          ? session.publishedBy
          : (_actor?.fullName ?? 'Administrator');
      payload['publishedAt'] = FieldValue.serverTimestamp();
    }
    await _schoolRef.collection('exam_sessions').doc(session.id).set(
          payload,
          SetOptions(merge: true),
        );
    _enqueueAudit(
      action: session.status == 'published' ? 'publish' : 'update',
      collection: 'exam_sessions',
      documentId: session.id,
      label: session.title,
      changes: <Map<String, dynamic>>[
        {'field': 'status', 'before': null, 'after': session.status},
      ],
      severity: 'info',
      summary: 'Updated exam session ${session.title} to ${session.status}.',
    );
  }

  @override
  Future<void> addLibraryItem(LibraryItem item, {required String uploadedByUid}) async {
    final docRef = _schoolRef.collection('library_items').doc(item.id);
    await docRef.set(<String, dynamic>{
      'title': item.title,
      'category': item.category,
      'examLevel': item.examLevel,
      'subject': item.subject,
      'year': item.year,
      'fileKey': item.fileKey,
      'fileUrl': item.fileUrl,
      'fileSizeBytes': item.fileSizeBytes,
      'markingSchemeId': item.markingSchemeId,
      'summaryText': item.summaryText,
      'uploadedBy': item.uploadedBy,
      'uploadedByUid': uploadedByUid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _enqueueAudit(
      action: 'create',
      collection: 'library_items',
      documentId: item.id,
      label: item.title,
      changes: <Map<String, dynamic>>[
        {'field': 'category', 'before': null, 'after': item.category},
      ],
      severity: 'info',
      summary: 'Published ${item.title} (${item.examLevel} · ${item.subject}) to Maktaba.',
    );
  }

  /* ------------------------------------------------------------------------ */
  /*  Two-Way Atomic Writes (Website Schema Parity)                           */
  /* ------------------------------------------------------------------------ */

  @override
  Future<void> markAttendance({
    required String studentId,
    required String studentName,
    required String className,
    required String isoDate,
    required String status,
    required String recordedBy,
  }) async {
    final now = DateTime.now();
    final timeLabel = _formatClock(now);
    final batch = _db.batch();
    final attDocId = '${isoDate}_$studentId';

    batch.set(
      _schoolRef.collection('attendance').doc(attDocId),
      <String, dynamic>{
        'date': isoDate,
        'studentId': studentId,
        'studentName': studentName,
        'class': className,
        'status': status,
        'recordedBy': recordedBy,
        'createdAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    batch.update(_schoolRef.collection('students').doc(studentId), <String, dynamic>{
      'attendanceStatus': status,
      'lastAttendanceUpdate': timeLabel,
    });

    await batch.commit();
    _enqueueAudit(
      action: 'update',
      collection: 'students',
      documentId: studentId,
      label: studentName,
      changes: <Map<String, dynamic>>[
        {'field': 'attendanceStatus', 'before': null, 'after': status},
      ],
      severity: status == 'Absent' ? 'critical' : 'info',
      summary: 'Marked $studentName $status ($isoDate).',
    );
  }

  @override
  Future<void> markClassPresent({
    required List<Learner> targets,
    required String isoDate,
    required String recordedBy,
  }) async {
    if (targets.isEmpty) return;
    final timeLabel = _formatClock(DateTime.now());
    const chunkLimit = 200; // 2 writes per student = 400 < 500 batch cap.
    for (var i = 0; i < targets.length; i += chunkLimit) {
      final chunk = targets.sublist(
        i,
        i + chunkLimit > targets.length ? targets.length : i + chunkLimit,
      );
      final batch = _db.batch();
      for (final student in chunk) {
        batch.set(
          _schoolRef.collection('attendance').doc('${isoDate}_${student.id}'),
          <String, dynamic>{
            'date': isoDate,
            'studentId': student.id,
            'studentName': student.name,
            'class': student.className,
            'status': 'Present',
            'recordedBy': recordedBy,
            'createdAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        batch.update(
          _schoolRef.collection('students').doc(student.id),
          <String, dynamic>{
            'attendanceStatus': 'Present',
            'lastAttendanceUpdate': timeLabel,
          },
        );
      }
      await batch.commit();
    }
    _enqueueAudit(
      action: 'update',
      collection: 'attendance',
      documentId: isoDate,
      label: 'Daily Roll Call',
      changes: const <Map<String, dynamic>>[],
      severity: 'info',
      summary: 'Marked ${targets.length} learners present for $isoDate.',
    );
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
    if (amount <= 0) {
      throw ArgumentError('Payment amount must be greater than zero.');
    }
    final studentRef = _schoolRef.collection('students').doc(studentId);
    final txRef = _schoolRef.collection('transactions').doc();
    final txId = txRef.id;
    final cleanRef = (controlNumber ?? '').trim();
    final effectiveRef = cleanRef.isNotEmpty ? cleanRef : 'REC-$txId';

    final result = await _db.runTransaction<({double newBalance, String studentName})>(
      (transaction) async {
        final studentSnap = await transaction.get(studentRef);
        if (!studentSnap.exists || studentSnap.data() == null) {
          throw StateError('Student $studentId was not found.');
        }
        final data = studentSnap.data()!;
        final currentPaid = (_num(data['totalPaid']) ?? 0);
        final expected = _num(data['totalFeesExpected']);
        final arrears = (_num(data['arrears']) ?? 0);
        final currentBalance = expected != null
            ? expected + arrears - currentPaid
            : (_num(data['balance']) ?? 0);
        final newBalance = currentBalance - amount;
        final studentName = _str(data['name'], fallback: studentId);

        transaction.set(txRef, <String, dynamic>{
          'id': txId,
          'studentId': studentId,
          'studentName': studentName,
          'class': _str(data['class']),
          'amount': amount,
          'feeType': feeType,
          'paymentMethod': paymentMethod,
          'controlNumber': effectiveRef,
          'referenceType': cleanRef.isNotEmpty ? 'provider' : 'internal',
          'status': 'Verified',
          'recordedBy': recordedBy,
          'academicYear': DateTime.now().year,
          'currency': 'TZS',
          'reconciled': false,
          'disputed': false,
          'notes': (notes ?? '').trim(),
          'createdAt': FieldValue.serverTimestamp(),
        });

        // Mirrors firestore.rules: finance roles may update ONLY these 4 keys.
        transaction.update(studentRef, <String, dynamic>{
          'totalPaid': FieldValue.increment(amount),
          'balance': newBalance,
          'lastPaymentDate': FieldValue.serverTimestamp(),
          'paymentStatus': newBalance <= 0 ? 'CLEARED' : 'PARTIAL',
        });

        return (newBalance: newBalance, studentName: studentName);
      },
    );

    _enqueueAudit(
      action: 'create',
      collection: 'transactions',
      documentId: txId,
      label: result.studentName,
      changes: <Map<String, dynamic>>[
        {'field': 'amount', 'before': null, 'after': amount},
        {'field': 'balance', 'before': null, 'after': result.newBalance},
      ],
      severity: 'info',
      summary: 'Recorded TZS ${amount.round()} payment for ${result.studentName} ($effectiveRef).',
    );

    return (
      transactionId: txId,
      newBalance: result.newBalance,
      controlNumber: effectiveRef,
    );
  }

  @override
  Future<void> updateTransactionStatus({
    required String txId,
    required String status,
  }) async {
    await _schoolRef.collection('transactions').doc(txId).update(<String, dynamic>{
      'status': status,
      'disputed': status == 'Disputed',
      'reconciled': status == 'Verified',
      'reconciledAt': status == 'Verified' ? FieldValue.serverTimestamp() : null,
    });
    _enqueueAudit(
      action: 'update',
      collection: 'transactions',
      documentId: txId,
      label: txId,
      changes: <Map<String, dynamic>>[
        {'field': 'status', 'before': null, 'after': status},
      ],
      severity: status == 'Disputed' ? 'critical' : 'info',
      summary: 'Updated receipt $txId status to $status.',
    );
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
    final clamped = score.clamp(0, 100);
    final gradeId = 'entry|$studentId|$term|$examType|$subject|$academicYear';
    await _schoolRef.collection('grades').doc(gradeId).set(<String, dynamic>{
      'studentId': studentId,
      'studentName': studentName,
      'class': className,
      'subject': subject,
      'score': clamped,
      'term': term,
      'examType': examType,
      'academicYear': academicYear,
      'recordedBy': recordedBy,
      'recordedByUid': recordedByUid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _enqueueAudit(
      action: 'create',
      collection: 'grades',
      documentId: gradeId,
      label: '$studentName · $subject',
      changes: <Map<String, dynamic>>[
        {'field': 'score', 'before': null, 'after': clamped},
      ],
      severity: 'info',
      summary: 'Recorded $subject score ($clamped%) for $studentName.',
    );
  }

  @override
  Future<void> enrollStudent({
    required Learner learner,
    required LearnerExtra extra,
    Uint8List? photoBytes,
  }) async {
    var photoUrl = learner.photoUrl;
    if (photoBytes != null && photoBytes.isNotEmpty) {
      photoUrl = await _uploadPhotoBytes(studentId: learner.id, bytes: photoBytes);
    }

    final todayIso = DateTime.now().toIso8601String().split('T').first;
    await _schoolRef.collection('students').doc(learner.id).set(<String, dynamic>{
      'id': learner.id,
      'name': learner.name,
      'searchName': learner.name.toUpperCase(),
      'class': learner.className,
      'stream': learner.stream,
      'type': learner.type,
      'gender': extra.gender,
      'status': learner.status.isEmpty ? 'Active' : learner.status,
      'guardianName': learner.guardianName,
      'guardianPhone': learner.guardianPhone,
      'guardianEmail': learner.guardianEmail,
      'contact': learner.guardianPhone,
      'hostel': extra.hostel,
      'route': extra.route,
      'totalFeesExpected': extra.expectedFee,
      'arrears': extra.arrears,
      'totalPaid': extra.totalPaid,
      'balance': learner.balance ?? extra.expectedFee,
      'paymentStatus': (learner.balance ?? extra.expectedFee) <= 0 ? 'CLEARED' : 'UNPAID',
      'conductPoints': extra.conductPoints,
      'attendanceStatus': learner.attendanceStatus.isEmpty ? 'Present' : learner.attendanceStatus,
      'lastAttendanceUpdate': extra.lastAttendanceUpdate,
      'photoUrl': photoUrl,
      'academicYear': '${DateTime.now().year}',
      'enrollmentDate': todayIso,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    _enqueueAudit(
      action: 'create',
      collection: 'students',
      documentId: learner.id,
      label: learner.name,
      changes: const <Map<String, dynamic>>[],
      severity: 'info',
      summary: 'Enrolled ${learner.name} (${learner.id}) in ${learner.className}.',
    );
  }

  @override
  Future<void> updateStudentDetails({
    required String studentId,
    required Map<String, dynamic> patch,
  }) async {
    await _schoolRef.collection('students').doc(studentId).update(<String, dynamic>{
      ...patch,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<String> uploadStudentPhoto({
    required String studentId,
    required Uint8List bytes,
  }) async {
    final url = await _uploadPhotoBytes(studentId: studentId, bytes: bytes);
    await _schoolRef.collection('students').doc(studentId).update(<String, dynamic>{
      'photoUrl': url,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _enqueueAudit(
      action: 'update',
      collection: 'students',
      documentId: studentId,
      label: studentId,
      changes: <Map<String, dynamic>>[
        {'field': 'photoUrl', 'before': null, 'after': url},
      ],
      severity: 'info',
      summary: 'Updated passport photo for $studentId.',
    );
    return url;
  }

  Future<String> _uploadPhotoBytes({
    required String studentId,
    required Uint8List bytes,
  }) async {
    final cfg = config;
    if (cfg == null || !cfg.hasCloudinary) {
      throw StateError(
        'Cloudinary photo upload is not configured (CLOUDINARY_CLOUD_NAME / CLOUDINARY_UPLOAD_PRESET).',
      );
    }
    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/${Uri.encodeComponent(cfg.cloudinaryCloudName.trim())}/image/upload',
    );
    final req = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = cfg.cloudinaryUploadPreset.trim()
      ..fields['folder'] = 'schools/$schoolId/students'
      ..fields['public_id'] = '${studentId}_${DateTime.now().millisecondsSinceEpoch}'
      ..fields['tags'] = 'student-photo,shule-altra'
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: '$studentId.jpg'));
    final streamed = await _http.send(req);
    final res = await http.Response.fromStream(streamed);
    Map<String, dynamic> body = const <String, dynamic>{};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        body = decoded;
      }
    } catch (_) {}
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final errObj = body['error'];
      final reason = errObj is Map && errObj['message'] is String
          ? errObj['message'] as String
          : 'Cloudinary photo upload failed (${res.statusCode}).';
      throw StateError(reason);
    }
    final url = body['secure_url'] as String?;
    if (url == null || url.isEmpty) {
      throw StateError('Cloudinary returned no secure_url.');
    }
    return url;
  }

  @override
  Future<void> updateHostel(HostelWing hostel) async {
    final docId = hostel.id.isNotEmpty
        ? hostel.id
        : hostel.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    await _schoolRef.collection('hostels').doc(docId).set(<String, dynamic>{
      'name': hostel.name,
      'type': hostel.type,
      'warden': hostel.warden,
      'block': hostel.block,
      'rooms': hostel.rooms,
      'capacity': hostel.capacity,
      'status': hostel.status,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> updateRoute(TransportRoute route) async {
    final docId = route.id.isNotEmpty
        ? route.id
        : route.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    await _schoolRef.collection('routes').doc(docId).set(<String, dynamic>{
      'name': route.name,
      'driver': route.driver,
      'phone': route.phone,
      'vehicle': route.vehicle,
      'status': route.status,
      'departureTime': route.departureTime,
      'capacity': route.capacity,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> recordCanteenSale({
    required Learner learner,
    required CanteenMenuItem menuItem,
    required String recordedBy,
  }) async {
    final ref = _schoolRef.collection('canteen_sales').doc();
    await ref.set(<String, dynamic>{
      'studentId': learner.id,
      'studentName': learner.name,
      'item': menuItem.item,
      'amount': menuItem.amount,
      'recordedBy': recordedBy,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _enqueueAudit(
      action: 'create',
      collection: 'canteen_sales',
      documentId: ref.id,
      label: learner.name,
      changes: <Map<String, dynamic>>[
        {'field': 'amount', 'before': null, 'after': menuItem.amount},
      ],
      severity: 'info',
      summary: 'Canteen POS sale: ${menuItem.item} for ${learner.name}.',
    );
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
    final ref = _schoolRef.collection('expense_entries').doc();
    // Exact 9 keys enforced by firestore.rules `expense_entries`.
    await ref.set(<String, dynamic>{
      'date': date,
      'category': category,
      'description': description.trim(),
      'amount': amount,
      'payee': payee.trim(),
      'reference': reference.trim(),
      'recordedByUid': recordedByUid,
      'recordedByEmail': recordedByEmail,
      'createdAt': FieldValue.serverTimestamp(),
    });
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
    final staffRef = _schoolRef.collection('staff').doc(staffId);
    final historyRef = _schoolRef.collection('staffRoleChanges').doc();
    final normalizedPrev = previousRole.trim().toUpperCase();
    final normalizedNext = nextRole.trim().toUpperCase();
    final why = reason.trim().length >= 5
        ? reason.trim()
        : 'Role updated via Shule Altra mobile governance desk';

    await _db.runTransaction((tx) async {
      final snap = await tx.get(staffRef);
      if (!snap.exists) {
        throw StateError('Staff record $staffId no longer exists.');
      }
      tx.update(staffRef, <String, dynamic>{
        'role': normalizedNext,
        'department': department.trim(),
        if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
        'roleUpdatedAt': FieldValue.serverTimestamp(),
      });
      tx.set(historyRef, <String, dynamic>{
        'staffId': staffId,
        'from': normalizedPrev,
        'to': normalizedNext,
        'reason': why,
        'actorUid': actorUid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });

    _enqueueAudit(
      action: 'update',
      collection: 'staff',
      documentId: staffId,
      label: staffId,
      changes: <Map<String, dynamic>>[
        {'field': 'role', 'before': normalizedPrev, 'after': normalizedNext},
      ],
      severity: 'critical',
      summary: 'Updated staff $staffId role from $normalizedPrev to $normalizedNext.',
    );
  }

  @override
  Future<void> toggleStaffStatus({
    required String staffId,
    required bool active,
  }) async {
    await _schoolRef.collection('staff').doc(staffId).update(<String, dynamic>{
      'active': active,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _enqueueAudit(
      action: 'update',
      collection: 'staff',
      documentId: staffId,
      label: staffId,
      changes: <Map<String, dynamic>>[
        {'field': 'active', 'before': !active, 'after': active},
      ],
      severity: 'critical',
      summary: '${active ? 'Reactivated' : 'Suspended'} staff account $staffId.',
    );
  }

  @override
  Future<void> addStaffMember(StaffMember member) async {
    final normalizedEmail = member.email.trim().toLowerCase();
    final batch = _db.batch();
    batch.set(_schoolRef.collection('staff').doc(member.id), <String, dynamic>{
      'id': member.id,
      'staffNo': member.staffNo,
      'fullName': member.fullName,
      'role': member.role,
      'department': member.department,
      'title': member.title,
      'email': normalizedEmail,
      'phone': member.phone,
      'subjectSpecialty': member.subjectSpecialty,
      'active': member.active,
      'joinedDate': DateTime.now().toIso8601String().split('T').first,
      'createdAt': FieldValue.serverTimestamp(),
    });
    // Also write a verified-email pre-authorization invite doc matching
    // `validStaffInvite` in `firestore.rules` so Google Sign-In auto-assigns role!
    if (normalizedEmail.contains('@') && (_actor?.uid.isNotEmpty ?? false)) {
      batch.set(_schoolRef.collection('staff_invites').doc(normalizedEmail), <String, dynamic>{
        'email': normalizedEmail,
        'fullName': member.fullName,
        'role': member.role,
        'department': member.department,
        'title': member.title,
        'active': member.active,
        'invitedByUid': _actor!.uid,
        'invitedBy': _actor!.fullName,
        if (member.phone.isNotEmpty) 'phone': member.phone,
        if (member.staffNo.isNotEmpty) 'staffNo': member.staffNo,
        if (member.subjectSpecialty.isNotEmpty) 'notes': member.subjectSpecialty,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    _enqueueAudit(
      action: 'create',
      collection: 'staff',
      documentId: member.id,
      label: member.fullName,
      changes: const <Map<String, dynamic>>[],
      severity: 'critical',
      summary: 'Authorized staff member ${member.fullName} (${member.role} · $normalizedEmail).',
    );
  }

  @override
  Future<void> publishAnnouncement({
    required String title,
    required String body,
    required String audience,
    required String createdBy,
    required String createdByUid,
  }) async {
    final safeTitle = title.trim().length > 140 ? title.trim().substring(0, 140) : title.trim();
    final safeBody = body.trim().length > 1000 ? body.trim().substring(0, 1000) : body.trim();
    final safeAudience =
        audience.trim().length > 60 ? audience.trim().substring(0, 60) : audience.trim();
    final safeActor =
        createdBy.trim().length > 120 ? createdBy.trim().substring(0, 120) : createdBy.trim();

    final ref = _schoolRef.collection('announcements').doc();
    await ref.set(<String, dynamic>{
      'title': safeTitle.isEmpty ? 'School notice' : safeTitle,
      'body': safeBody.isEmpty ? '-' : safeBody,
      'audience': safeAudience.isEmpty ? 'All Guardians & Staff' : safeAudience,
      'createdBy': safeActor.isEmpty ? 'Staff' : safeActor,
      'createdByUid': createdByUid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _enqueueAudit(
      action: 'create',
      collection: 'announcements',
      documentId: ref.id,
      label: safeTitle,
      changes: const <Map<String, dynamic>>[],
      severity: 'info',
      summary: 'Broadcast "$safeTitle" to $safeAudience.',
    );
  }

  // ── physical TIE books & loans ──────────────────────────────────────────
  //
  // The shapes below are the contract with web (`src/lib/library/loans.ts`):
  // `physical_books/{bookId}` holds the copies and their replacement cost;
  // `book_loans/{loanId}` holds one row per copy handed to one learner, and
  // availableCopies is derived from the loans that are still out rather than
  // stored twice, so the two cannot disagree. A loan id is
  // `<bookId>__<copyCode>` so issuing the same copy twice cannot create two
  // live loans for it.

  @override
  Stream<List<PhysicalBook>> watchPhysicalBooks() {
    return _schoolRef
        .collection('physical_books')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      _emitStatus(snap.metadata);
      return snap.docs.map((doc) => PhysicalBook.fromDocument(doc.id, doc.data())).toList();
    });
  }

  @override
  Stream<List<BookLoan>> watchBookLoans() {
    return _schoolRef.collection('book_loans').snapshots(includeMetadataChanges: true).map((snap) {
      _emitStatus(snap.metadata);
      final loans = snap.docs.map((doc) => BookLoan.fromDocument(doc.id, doc.data())).toList();
      loans.sort((a, b) => b.issuedAtMillis.compareTo(a.issuedAtMillis));
      return loans;
    });
  }

  @override
  Future<void> addPhysicalBook(PhysicalBook book, {required String actorUid}) async {
    await _schoolRef.collection('physical_books').doc(book.id).set(<String, dynamic>{
      ...book.toDocument(),
      'registeredByUid': actorUid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _enqueueAudit(
      action: 'create',
      collection: 'physical_books',
      documentId: book.id,
      label: book.title,
      changes: <Map<String, dynamic>>[
        {'field': 'totalCopies', 'before': null, 'after': book.totalCopies},
      ],
      severity: 'info',
    summary: 'Registered ${book.totalCopies} copies of ${book.title} on shelf ${book.shelf}.',
    );
  }

  @override
  Future<bool> issueBookLoan(BookLoan loan, {required String actorUid}) async {
    final loanRef = _schoolRef.collection('book_loans').doc(loan.id);
    final bookRef = _schoolRef.collection('physical_books').doc(loan.bookId);
    var issued = false;
    await _db.runTransaction((tx) async {
      final bookSnap = await tx.get(bookRef);
      if (!bookSnap.exists) return;
      final existing = await tx.get(loanRef);
      if (existing.exists && (existing.data()?['status'] as String? ?? '') != 'Returned') return;
      tx.set(loanRef, <String, dynamic>{
        ...loan.toDocument(),
        'issuedByUid': actorUid,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      issued = true;
    });
    if (issued) {
      _enqueueAudit(
        action: 'create',
        collection: 'book_loans',
        documentId: loan.id,
        label: '${loan.bookTitle} -> ${loan.learnerName}',
        changes: <Map<String, dynamic>>[
          {'field': 'copyCode', 'before': null, 'after': loan.copyCode},
        ],
        severity: 'info',
      summary: 'Issued copy ${loan.copyCode} of ${loan.bookTitle} to ${loan.learnerName}.',
      );
    }
    return issued;
  }

  @override
  Future<void> returnBookLoan(String loanId, {required String actorUid}) async {
    await _schoolRef.collection('book_loans').doc(loanId).set(<String, dynamic>{
      'status': 'Returned',
      'fineTzs': 0,
      'returnedByUid': actorUid,
      'returnedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    _enqueueAudit(
      action: 'update',
      collection: 'book_loans',
      documentId: loanId,
      label: 'Book returned',
      changes: <Map<String, dynamic>>[
        {'field': 'status', 'before': 'Borrowed', 'after': 'Returned'},
      ],
      severity: 'info',
    summary: 'Returned a book loan; the copy is back on the shelf.',
    );
  }

  @override
  Future<void> markBookLoanLost(String loanId, {required String actorUid}) async {
    final loanRef = _schoolRef.collection('book_loans').doc(loanId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(loanRef);
      final data = snap.data();
      if (data == null) return;
      final bookId = _str(data['bookId']);
      var fine = 0.0;
      if (bookId.isNotEmpty) {
        final bookSnap = await tx.get(_schoolRef.collection('physical_books').doc(bookId));
        fine = _num(bookSnap.data()?['replacementCostTzs']) ?? 0;
      }
      tx.set(loanRef, <String, dynamic>{
        'status': 'Lost',
        'fineTzs': fine,
        'lostReportedByUid': actorUid,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
    _enqueueAudit(
      action: 'update',
      collection: 'book_loans',
      documentId: loanId,
      label: 'Book marked lost',
      changes: <Map<String, dynamic>>[
        {'field': 'status', 'before': 'Borrowed', 'after': 'Lost'},
      ],
      severity: 'warning',
    summary: 'Wrote off a loan as lost; the replacement cost is charged as a fine.',
    );
  }

  @override
  Future<void> registerFcmToken({
    required String uid,
    required String token,
    required String platform,
  }) async {
    if (uid.isEmpty || token.isEmpty) return;
    final tokenId = token.length > 64 ? token.substring(0, 64) : token;
    await _schoolRef
        .collection('staff')
        .doc(uid)
        .collection('devices')
        .doc(tokenId)
        .set(<String, dynamic>{
      'token': token,
      'platform': platform,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> removeFcmToken({
    required String uid,
    required String token,
  }) async {
    if (uid.isEmpty || token.isEmpty) return;
    final tokenId = token.length > 64 ? token.substring(0, 64) : token;
    await _schoolRef
        .collection('staff')
        .doc(uid)
        .collection('devices')
        .doc(tokenId)
        .delete();
  }

  /* ------------------------------------------------------------------------ */
  /*  Hash-Chained Audit Append (Non-Blocking Serialized Queue)               */
  /* ------------------------------------------------------------------------ */

  void _enqueueAudit({
    required String action,
    required String collection,
    required String documentId,
    required String label,
    required List<Map<String, dynamic>> changes,
    required String severity,
    required String summary,
  }) {
    final actor = _actor;
    if (actor == null || _disposed) return;

    _auditQueue = _auditQueue.then((_) async {
      if (_disposed) return;
      try {
        final auditRef = _schoolRef.collection('audit');
        final headSnap =
            await auditRef.orderBy('seq', descending: true).limit(1).get();
        final prevDoc = headSnap.docs.isNotEmpty ? headSnap.docs.first.data() : null;
        final prevSeq = _int(prevDoc?['seq']) ?? 0;
        final prevHash = _str(prevDoc?['hash'], fallback: kAuditGenesisHash);
        final seq = prevSeq + 1;
        final at = DateTime.now().toUtc().toIso8601String();
        final hash = computeAuditHash(
          seq: seq,
          at: at,
          actorUid: actor.uid,
          actorRole: actor.role,
          action: action,
          collection: collection,
          documentId: documentId,
          changes: changes,
          severity: severity,
          prevHash: prevHash,
        );

        await auditRef.add(<String, dynamic>{
          'seq': seq,
          'at': at,
          'actor': <String, dynamic>{
            'uid': actor.uid,
            'name': actor.fullName,
            'email': actor.email,
            'role': actor.role,
          },
          'action': action,
          'target': <String, dynamic>{
            'collection': collection,
            'documentId': documentId,
            'label': label,
          },
          'changes': changes,
          'severity': severity,
          'summary': summary,
          'prevHash': prevHash,
          'hash': hash,
          'recordedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        // An audit append failure must never break the primary school mutation.
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _syncController.close();
    if (_ownsHttpClient) _http.close();
  }

  /* ------------------------------------------------------------------------ */
  /*  Helpers                                                                 */
  /* ------------------------------------------------------------------------ */

  static String _labelForRole(String role) => switch (role.toUpperCase()) {
        'ADMIN' => 'Admin',
        'TEACHER' => 'Teacher',
        'BURSAR' => 'Bursar',
        'ACCOUNTANT' => 'Accountant',
        'HOSTEL' => 'Warden',
        'TRANSPORT' => 'Transport',
        'CANTEEN' => 'Canteen',
        _ => role,
      };

  static String _str(Object? v, {String fallback = ''}) {
    if (v is String) {
      final t = v.trim();
      return t.isEmpty ? fallback : t;
    }
    if (v is num) return v.toString();
    return fallback;
  }

  static double? _num(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim());
    return null;
  }

  static int? _int(Object? v) {
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  static DateTime? _parseTimestamp(Object? v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    if (v is String) return DateTime.tryParse(v);
    return null;
  }

  static String _formatDateLabel(DateTime? dt) {
    if (dt == null) return 'Today';
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return 'Today';
    }
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  static String _formatTimeAgo(DateTime? dt) {
    if (dt == null) return 'Just now';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return _formatDateLabel(dt);
  }

  static String _formatClock(DateTime dt) {
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${hour12.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} $period';
  }
}
