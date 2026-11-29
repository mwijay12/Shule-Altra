/// Firebase client values for the Android app, supplied at build time.
///
/// These are public client identifiers, not secrets. They are passed as
/// `--dart-define` values because this pilot must not guess a project: an
/// accidental connection to the wrong Firebase project would show another
/// school's register to a signed-in teacher.
///
/// Two values must agree. `FIREBASE_PROJECT_ID` is what the app initialises;
/// `FIREBASE_EXPECTED_PROJECT_ID` is what the person building the app expected.
/// If they differ the app refuses to connect and says so, rather than connecting
/// to whatever is written in the build.
library;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

@immutable
class SchoolFirebaseConfig {
  const SchoolFirebaseConfig({
    required this.projectId,
    required this.expectedProjectId,
    required this.apiKey,
    required this.appId,
    required this.senderId,
    required this.googleServerClientId,
    this.storageBucket = '',
    this.cloudinaryCloudName = '',
    this.cloudinaryUploadPreset = '',
  });

  /// `--dart-define=FIREBASE_PROJECT_ID=...`
  final String projectId;

  /// `--dart-define=FIREBASE_EXPECTED_PROJECT_ID=...`
  final String expectedProjectId;

  /// `--dart-define=FIREBASE_API_KEY=...`
  final String apiKey;

  /// `--dart-define=FIREBASE_ANDROID_APP_ID=...`
  final String appId;

  /// `--dart-define=FIREBASE_MESSAGING_SENDER_ID=...`
  final String senderId;

  /// Optional. The OAuth *web* client id of the same project, needed by
  /// Google Sign-In on Android when the app is configured by hand instead of
  /// with a `google-services.json` file.
  final String googleServerClientId;

  /// Optional. `--dart-define=FIREBASE_STORAGE_BUCKET=...`
  final String storageBucket;

  /// Optional. `--dart-define=CLOUDINARY_CLOUD_NAME=...`
  final String cloudinaryCloudName;

  /// Optional. `--dart-define=CLOUDINARY_UPLOAD_PRESET=...`
  final String cloudinaryUploadPreset;

  /// Optional. `--dart-define=N8N_AI_WEBHOOK_URL=...`
  static const String n8nAiWebhookUrl = String.fromEnvironment(
    'N8N_AI_WEBHOOK_URL',
    defaultValue: 'https://mwijay.duckdns.org/webhook/shule-altra-ai',
  );

  static const String _googleServerClientIdEnv =
      String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
  static const String _firebaseWebClientIdEnv =
      String.fromEnvironment('FIREBASE_GOOGLE_WEB_CLIENT_ID');

  static const fromEnvironment = SchoolFirebaseConfig(
    projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
    expectedProjectId: String.fromEnvironment('FIREBASE_EXPECTED_PROJECT_ID'),
    apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_ANDROID_APP_ID'),
    senderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    googleServerClientId: _googleServerClientIdEnv != ''
        ? _googleServerClientIdEnv
        : _firebaseWebClientIdEnv,
    storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
    cloudinaryCloudName: String.fromEnvironment('CLOUDINARY_CLOUD_NAME'),
    cloudinaryUploadPreset: String.fromEnvironment('CLOUDINARY_UPLOAD_PRESET'),
  );

  bool get isComplete =>
      projectId.trim().isNotEmpty &&
      expectedProjectId.trim().isNotEmpty &&
      apiKey.trim().isNotEmpty &&
      appId.trim().isNotEmpty &&
      senderId.trim().isNotEmpty;

  bool get projectMatches => isComplete && projectId == expectedProjectId;

  bool get hasCloudinary =>
      cloudinaryCloudName.trim().isNotEmpty &&
      cloudinaryUploadPreset.trim().isNotEmpty;

  /// Returns a face-aware square Cloudinary thumbnail URL when hosted on
  /// `res.cloudinary.com`, or leaves non-Cloudinary URLs unchanged.
  static String cloudinaryThumb(String url, {int size = 200}) {
    final trimmed = url.trim();
    if (!trimmed.startsWith('https://res.cloudinary.com/') &&
        !trimmed.startsWith('http://res.cloudinary.com/')) {
      return trimmed;
    }
    return trimmed.replaceFirst(
      '/upload/',
      '/upload/c_fill,g_face,w_$size,h_$size,q_auto,f_auto/',
    );
  }

  String get resolvedStorageBucket => storageBucket.trim().isNotEmpty
      ? storageBucket.trim()
      : '$projectId.firebasestorage.app';

  FirebaseOptions get options => FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: senderId,
        projectId: projectId,
        storageBucket: resolvedStorageBucket,
      );
}
