/// Canonical SHA-256 audit hash computation matching `src/lib/audit/chain.ts`.
///
/// Every entry commits to the digest of the entry before it using the exact
/// JSON array field ordering from the web audit recorder so mobile and web
/// writes produce one tamper-evident hash chain in `schools/{schoolId}/audit`.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

const String kAuditGenesisHash = 'GENESIS';

/// Canonical JSON representation matching `canonical()` in `src/lib/audit/chain.ts`.
String canonicalAuditPayload({
  required int seq,
  required String at,
  required String actorUid,
  required String actorRole,
  required String action,
  required String collection,
  required String documentId,
  required List<Map<String, dynamic>> changes,
  required String severity,
  required String prevHash,
}) {
  final orderedChanges = changes
      .map(
        (c) => <String, dynamic>{
          'field': c['field'],
          'before': c['before'],
          'after': c['after'],
        },
      )
      .toList();

  return jsonEncode(<dynamic>[
    seq,
    at,
    actorUid,
    actorRole,
    action,
    collection,
    documentId,
    orderedChanges,
    severity,
    prevHash,
  ]);
}

/// Computes the lowercase 64-char hex SHA-256 digest matching `hashEntry()`.
String computeAuditHash({
  required int seq,
  required String at,
  required String actorUid,
  required String actorRole,
  required String action,
  required String collection,
  required String documentId,
  required List<Map<String, dynamic>> changes,
  required String severity,
  required String prevHash,
}) {
  final payload = canonicalAuditPayload(
    seq: seq,
    at: at,
    actorUid: actorUid,
    actorRole: actorRole,
    action: action,
    collection: collection,
    documentId: documentId,
    changes: changes,
    severity: severity,
    prevHash: prevHash,
  );
  return sha256.convert(utf8.encode(payload)).toString();
}
