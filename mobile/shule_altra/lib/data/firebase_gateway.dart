/// The Firebase implementation of [SchoolGateway] and live two-way sync factory.
///
/// Supports:
///  * Email/Password authentication AND Google Sign-In
///  * Offline Firestore persistence (`persistenceEnabled: true`)
///  * Two-way real-time [FirestoreSchoolRepository] creation
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'demo_credentials.dart';
import 'firestore_school_repository.dart';
import 'learner.dart';
import 'saved_timetable.dart';
import 'school_config.dart';
import 'school_gateway.dart';

/// How a page of the register is read.
const int kRegisterPageSize = 40;

class FirebaseSchoolGateway implements SchoolGateway, TimetableReader {
  FirebaseSchoolGateway({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required SchoolScope scope,
    required GoogleSignIn googleSignIn,
    required bool googleReady,
    SchoolFirebaseConfig? config,
  })  : _auth = auth,
        _firestore = firestore,
        _scope = scope,
        _google = googleSignIn,
        _googleReady = googleReady,
        _config = config;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final SchoolScope _scope;
  final GoogleSignIn _google;
  final bool _googleReady;
  final SchoolFirebaseConfig? _config;

  FirebaseFirestore get firestore => _firestore;
  FirebaseAuth get auth => _auth;
  SchoolScope get scope => _scope;

  FirestoreSchoolRepository createRepository() => FirestoreSchoolRepository(
        firestore: _firestore,
        schoolId: _scope.schoolId,
        config: _config,
      );

  @override
  String get sourceLabel => 'Live · ${_scope.schoolId}';

  @override
  Stream<String?> get sessionUid =>
      _auth.authStateChanges().map((user) => user?.uid).distinct();

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  bool get currentEmailVerified => _auth.currentUser?.emailVerified ?? false;

  @override
  Future<void> signInWithEmailPassword(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      throw GatewayFailure(_emailAuthMessage(error), kind: GatewayFailureKind.denied);
    }
  }

  /// Sends a Firebase password setup / reset email so an Admin-authorized
  /// teacher or staff member can set or change their initial password.
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on FirebaseAuthException catch (error) {
      throw GatewayFailure(_emailAuthMessage(error), kind: GatewayFailureKind.denied);
    }
  }

  /// Lets a signed-in staff member update their password directly from More.
  Future<void> changePassword(String newPassword) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const GatewayFailure('Sign in again to change your password.', kind: GatewayFailureKind.signedOut);
    }
    try {
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (error) {
      final msg = error.code == 'requires-recent-login'
          ? 'For security, sign out and sign back in (or use Send Reset Email) before changing your password.'
          : _emailAuthMessage(error);
      throw GatewayFailure(msg, kind: GatewayFailureKind.denied);
    }
  }

  @override
  Future<void> signIn() async {
    if (!_googleReady) {
      throw const GatewayFailure(
        'Google sign-in is not initialised in this build. The web OAuth client id '
        'for your Firebase project is missing, so Android cannot start the '
        'sign-in flow.',
        kind: GatewayFailureKind.notConfigured,
      );
    }
    try {
      final account = await _google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const GatewayFailure(
          'Google returned an account but no identity token. The Android OAuth '
          'client for this package name and signing key is probably not '
          'registered yet.',
          kind: GatewayFailureKind.notConfigured,
        );
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      await _auth.signInWithCredential(credential);
    } on GatewayFailure {
      rethrow;
    } on GoogleSignInException catch (error) {
      throw GatewayFailure(_googleMessage(error), kind: _googleKind(error));
    } on PlatformException catch (error) {
      throw GatewayFailure(
        'Google sign-in could not start (${error.code}). Check the Android OAuth '
        'configuration for this build.',
        kind: GatewayFailureKind.notConfigured,
      );
    } on FirebaseAuthException catch (error) {
      throw GatewayFailure(_authMessage(error), kind: GatewayFailureKind.denied);
    }
  }

  /// Releases the auth and Firestore handles this build created.
  Future<void> dispose() async {
    if (_googleReady) {
      try {
        await _google.signOut();
      } on GoogleSignInException {
        // Ignored: this gateway is being thrown away unused.
      }
    }
    await _auth.signOut();
    await _firestore.terminate();
  }

  @override
  bool get acceptsDemoCredential => false;

  @override
  DemoIdentity? get demoIdentity => null;

  @override
  Future<void> signInWithDemo(String email, String password) async {
    throw const GatewayFailure(
      'This build reads a real school, so it only accepts your school account.',
      kind: GatewayFailureKind.signedOut,
    );
  }

  @override
  Future<void> signOut() async {
    if (_googleReady) {
      try {
        await _google.signOut();
      } catch (_) {
        // Firebase sign-out below runs regardless.
      }
    }
    try {
      await _auth.signOut();
    } catch (_) {
      // Never block returning to the sign-in screen.
    }
  }

  @override
  Future<SavedTimetable?> loadTimetable(String className, String stream) async {
    final id = timetableId(className, stream);
    final user = _auth.currentUser;
    if (user == null) {
      throw const GatewayFailure('Sign in again to read the timetable.', kind: GatewayFailureKind.signedOut);
    }
    try {
      await user.reload();
      if (_auth.currentUser?.uid != user.uid) {
        throw const GatewayFailure('The signed-in account changed. Sign in again.', kind: GatewayFailureKind.signedOut);
      }
      await user.getIdToken(true);
      final doc = await _firestore
          .collection('schools')
          .doc(_scope.schoolId)
          .collection('timetable')
          .doc(id)
          .get(const GetOptions(source: Source.serverAndCache));
      if (_auth.currentUser?.uid != user.uid) {
        throw const GatewayFailure('The signed-in account changed during the read.', kind: GatewayFailureKind.signedOut);
      }
      final data = doc.data();
      if (!doc.exists) return null;
      if (data == null) throw const FormatException('Missing schedule data');
      return SavedTimetable.parse(data, className, stream);
    } on GatewayFailure {
      rethrow;
    } on FormatException {
      throw const GatewayFailure('The saved schedule has an unsupported format. Ask your school administrator to check it.');
    } on FirebaseException catch (error) {
      final message = switch (error.code) {
        'permission-denied' => 'Your school permissions do not allow this timetable read.',
        'unauthenticated' => 'The session expired. Sign in again.',
        'unavailable' || 'deadline-exceeded' => 'The timetable could not be reached. Check the connection and try again.',
        _ => 'The timetable could not be read. Try again or contact your school administrator.',
      };
      throw GatewayFailure(message);
    }
  }

  @override
  Future<LearnerPage> loadLearners({int limit = kRegisterPageSize, Object? after}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const GatewayFailure(
        'Your session ended. Sign in again to read the register.',
        kind: GatewayFailureKind.signedOut,
      );
    }

    try {
      await user.reload();
      if (_auth.currentUser?.uid != user.uid) {
        throw const GatewayFailure(
          'The signed-in account changed. Sign in again.',
          kind: GatewayFailureKind.signedOut,
        );
      }
      await user.getIdToken(true);

      Query<Map<String, dynamic>> query = _firestore
          .collection('schools')
          .doc(_scope.schoolId)
          .collection('students')
          .orderBy('name');

      if (after != null) {
        if (after is! DocumentSnapshot<Map<String, dynamic>>) {
          throw const GatewayFailure(
            'That page link is no longer valid. Start again from the first page.',
          );
        }
        query = query.startAfterDocument(after);
      }

      final snapshot = await query
          .limit(limit + 1)
          .get(const GetOptions(source: Source.serverAndCache));

      if (_auth.currentUser?.uid != user.uid) {
        throw const GatewayFailure(
          'The signed-in account changed while the register was loading. Sign in again.',
          kind: GatewayFailureKind.signedOut,
        );
      }

      final visible = snapshot.docs.take(limit).toList();
      return LearnerPage(
        rows: [
          for (final doc in visible) Learner.fromDocument(doc.id, doc.data()),
        ],
        nextCursor: snapshot.docs.length > limit ? visible.last : null,
      );
    } on GatewayFailure {
      rethrow;
    } on FirebaseException catch (error) {
      throw GatewayFailure(_readMessage(error, _scope.schoolId));
    }
  }
}

GatewayFailureKind _googleKind(GoogleSignInException error) {
  return switch (error.code) {
    GoogleSignInExceptionCode.canceled => GatewayFailureKind.signedOut,
    GoogleSignInExceptionCode.clientConfigurationError ||
    GoogleSignInExceptionCode.providerConfigurationError ||
    GoogleSignInExceptionCode.uiUnavailable =>
      GatewayFailureKind.notConfigured,
    _ => GatewayFailureKind.other,
  };
}

String _googleMessage(GoogleSignInException error) {
  return switch (error.code) {
    GoogleSignInExceptionCode.canceled => 'Sign-in was cancelled before an account was chosen.',
    GoogleSignInExceptionCode.clientConfigurationError =>
      'This build is not registered as an Android app for the school\'s Firebase '
          'project. The package name and the signing key both have to be added in '
          'the Firebase console.',
    GoogleSignInExceptionCode.providerConfigurationError =>
      'Google sign-in is not enabled for the school\'s Firebase project, or the '
          'web OAuth client id is missing from this build.',
    GoogleSignInExceptionCode.uiUnavailable =>
      'Google needs a browser or Play Services to show the account picker, and '
          'neither is available on this phone.',
    _ => 'Google sign-in failed (${error.code.name}). Nothing was loaded.',
  };
}

String _emailAuthMessage(FirebaseAuthException error) {
  return switch (error.code) {
    'user-not-found' || 'wrong-password' || 'invalid-credential' =>
      'Incorrect school email or password. Check your details or contact an administrator.',
    'invalid-email' => 'Enter a valid email address.',
    'user-disabled' => 'This staff account has been disabled.',
    'too-many-requests' => 'Too many sign-in attempts. Wait a minute and try again.',
    'network-request-failed' => 'Firebase could not be reached. Check the connection.',
    _ => 'Sign-in failed (${error.code}). Nothing was loaded.',
  };
}

String _authMessage(FirebaseAuthException error) {
  return switch (error.code) {
    'network-request-failed' => 'Firebase could not be reached. Check the connection.',
    'user-disabled' => 'This account has been disabled for the school project.',
    'invalid-credential' || 'account-exists-with-different-credential' =>
      'Google accepted the account but Firebase refused the credential. Check the '
          'OAuth client configuration.',
    _ => 'Sign-in failed (${error.code}). Nothing was loaded.',
  };
}

String _readMessage(FirebaseException error, String schoolId) {
  return switch (error.code) {
    'permission-denied' =>
      'The school rules refused this read. Your account may not be on the staff '
          'list, or the session expired.',
    'unavailable' || 'deadline-exceeded' =>
      'The register could not be reached. Check the connection and try again.',
    'unauthenticated' =>
      'Firebase no longer accepts this session. Sign in again.',
    'failed-precondition' =>
      'The register query needs an index that this project does not have yet '
          '(collection schools/$schoolId/students, ordered by name).',
    'not-found' =>
      'No school document with this id exists in the project this build connects '
          'to. Check FIREBASE_PROJECT_ID.',
    _ => 'The register could not be read (${error.code}). Nothing was loaded.',
  };
}

/// Builds the live gateway, or explains why this build cannot.
class LiveSchool {
  LiveSchool._(this.gateway);

  final FirebaseSchoolGateway gateway;

  /// Throws [GatewayFailure] with `notConfigured` when the build has no usable
  /// Firebase values.
  static Future<LiveSchool> boot({
    SchoolFirebaseConfig config = SchoolFirebaseConfig.fromEnvironment,
    SchoolScope scope = SchoolScope.fallback,
  }) async {
    if (!config.isComplete) {
      throw const GatewayFailure(
        'This build has no Firebase values. Rebuild with the FIREBASE_* '
        '--dart-define values for your school, or use the sample preview.',
        kind: GatewayFailureKind.notConfigured,
      );
    }
    if (!config.projectMatches) {
      throw const GatewayFailure(
        'FIREBASE_PROJECT_ID and FIREBASE_EXPECTED_PROJECT_ID disagree, so this '
        'build would connect to a project nobody intended. Refusing to connect.',
        kind: GatewayFailureKind.notConfigured,
      );
    }

    FirebaseApp app;
    try {
      // Ensure the default Firebase app exists so FirebaseMessaging.instance
      // works natively on Android without throwing [core/no-app].
      if (Firebase.apps.every((candidate) => candidate.name != defaultFirebaseAppName)) {
        try {
          await Firebase.initializeApp(options: config.options);
        } on FirebaseException {
          // Ignore if already initialized natively via google-services.json.
        }
      }
      final existing = Firebase.apps.where((candidate) => candidate.name == 'shule-school').toList();
      app = existing.isEmpty
          ? await Firebase.initializeApp(name: 'shule-school', options: config.options)
          : existing.single;
    } on FirebaseException catch (error) {
      throw GatewayFailure(
        'Firebase could not start (${error.code}). Check the FIREBASE_* values.',
        kind: GatewayFailureKind.notConfigured,
      );
    }

    if (app.options.projectId != config.projectId || app.options.appId != config.appId) {
      throw const GatewayFailure(
        'The running Firebase app does not match the configured project. Restart the app.',
        kind: GatewayFailureKind.notConfigured,
      );
    }

    final firestore = FirebaseFirestore.instanceFor(app: app);
    // Offline-first persistence for Tanzanian school networks. Ignored if
    // settings were already locked on an earlier warm boot of this instance.
    try {
      firestore.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
    } catch (_) {}

    var googleReady = false;
    try {
      await GoogleSignIn.instance.initialize(
        serverClientId:
            config.googleServerClientId.isEmpty ? null : config.googleServerClientId,
      );
      googleReady = true;
    } catch (_) {
      googleReady = false;
    }

    return LiveSchool._(
      FirebaseSchoolGateway(
        auth: FirebaseAuth.instanceFor(app: app),
        firestore: firestore,
        scope: scope,
        googleSignIn: GoogleSignIn.instance,
        googleReady: googleReady,
        config: config,
      ),
    );
  }
}
