/// Client service connecting Shule Altra mobile to the hardened EC2 n8n AI &
/// school automation hub.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/school_config.dart';
import 'ai_guardrails.dart';

class AiChatTurn {
  const AiChatTurn({required this.role, required this.content});

  final String role;
  final String content;

  Map<String, dynamic> toJson() => {'role': role, 'content': content};
}

class AiChatReply {
  const AiChatReply({
    required this.success,
    this.blocked = false,
    this.content = '',
    this.model = '',
    this.provider = 'n8n-ec2',
    this.category = '',
    this.error = '',
  });

  final bool success;
  final bool blocked;
  final String content;
  final String model;
  final String provider;
  final String category;
  final String error;
}

class N8nAiService {
  N8nAiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Uri? get _endpoint {
    final raw = SchoolFirebaseConfig.n8nAiWebhookUrl.trim();
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.isAbsolute) return null;
    return uri;
  }

  /// Sends a guarded AI prompt to the hardened EC2 n8n hub.
  /// If local guardrails block an attack, sends a fire-and-forget security alert
  /// to n8n so the owner receives an instant Telegram notification.
  Future<AiChatReply> sendChat({
    required String message,
    required String role,
    required String actor,
    String schoolId = 'school-001',
    List<AiChatTurn> history = const [],
    String? studyLevel,
    String? paperContext,
    String? schoolContext,
  }) async {
    final inspection = inspectMobilePromptSecurity(message);
    final endpoint = _endpoint;

    if (!inspection.safe) {
      if (endpoint != null && inspection.category != 'empty_input') {
        unawaited(
          _sendSecurityAlert(
            endpoint: endpoint,
            schoolId: schoolId,
            role: role,
            actor: actor,
            category: inspection.category,
            reason: inspection.reason,
            normalized: inspection.normalized,
          ),
        );
      }
      return AiChatReply(
        success: false,
        blocked: true,
        category: inspection.category,
        error: inspection.reason,
      );
    }

    if (endpoint == null) {
      return const AiChatReply(
        success: false,
        error: 'n8n AI endpoint is not configured for this build.',
      );
    }

    final cleanLevel = (studyLevel ?? '').trim();
    final cleanPaper = (paperContext ?? '').trim();
    final cleanSchool = (schoolContext ?? '').trim();
    final composedMessage = StringBuffer();
    if (cleanSchool.isNotEmpty) {
      composedMessage.writeln('[Live School Snapshot:\n$cleanSchool]');
    }
    if (cleanLevel.isNotEmpty) {
      composedMessage.writeln('[Study Level: $cleanLevel]');
    }
    if (cleanPaper.isNotEmpty) {
      composedMessage.writeln('[Active Maktaba Paper: $cleanPaper]');
    }
    composedMessage.write(inspection.normalized);

    try {
      final response = await _postJson(
        endpoint,
        headers: {
          'Content-Type': 'application/json',
          'X-Shule-Event': 'mobile-ai-chat',
        },
        body: {
          'mode': 'chat',
          'schoolId': schoolId,
          'role': role,
          'actor': actor,
          if (cleanLevel.isNotEmpty) 'studyLevel': cleanLevel,
          if (cleanPaper.isNotEmpty) 'paperContext': cleanPaper,
          if (cleanSchool.isNotEmpty) 'schoolContext': cleanSchool,
          'message': composedMessage.toString(),
          'history': history
              .take(8)
              .map((turn) => turn.toJson())
              .toList(growable: false),
        },
        timeout: const Duration(seconds: 18),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return AiChatReply(
          success: false,
          error: 'AI hub returned HTTP ${response.statusCode}. Try again.',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const AiChatReply(
          success: false,
          error: 'Unexpected response from n8n AI hub.',
        );
      }

      if (decoded['blocked'] == true) {
        return AiChatReply(
          success: false,
          blocked: true,
          category: (decoded['category'] ?? 'n8n_guard').toString(),
          provider: (decoded['provider'] ?? 'n8n-ec2').toString(),
          error: (decoded['reason'] ?? 'Blocked by Shule Altra AI policy.')
              .toString(),
        );
      }

      final rawReply = (decoded['reply'] ?? '').toString();
      final cleaned = sanitizeMobileAiOutput(rawReply);
      if (decoded['success'] != true || cleaned.isEmpty) {
        return const AiChatReply(
          success: false,
          error: 'AI returned an empty answer. Please try again.',
        );
      }

      return AiChatReply(
        success: true,
        content: cleaned,
        model: (decoded['model'] ?? 'openai/gpt-oss-120b').toString(),
        provider: (decoded['provider'] ?? 'n8n-ec2').toString(),
      );
    } on TimeoutException {
      return const AiChatReply(
        success: false,
        error: 'Connection timed out reaching Shule Altra AI. Check network and retry.',
      );
    } catch (_) {
      return const AiChatReply(
        success: false,
        error: 'Could not reach Shule Altra AI right now. Tap Retry.',
      );
    }
  }

  /// Dispatches a school automation event (e.g. attendance or fee alert) to EC2 n8n.
  Future<bool> dispatchSchoolEvent({
    required String eventType,
    required String role,
    required String actor,
    required Map<String, dynamic> data,
    String schoolId = 'school-001',
    bool notifyOwner = false,
  }) async {
    final endpoint = _endpoint;
    if (endpoint == null) return false;
    try {
      final response = await _postJson(
        endpoint,
        headers: {
          'Content-Type': 'application/json',
          'X-Shule-Event': eventType,
        },
        body: {
          'mode': 'event',
          'schoolId': schoolId,
          'role': role,
          'actor': actor,
          'eventType': eventType,
          'notifyOwner': notifyOwner,
          'timestamp': DateTime.now().toIso8601String(),
          'data': data,
        },
        timeout: const Duration(seconds: 8),
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Future<void> _sendSecurityAlert({
    required Uri endpoint,
    required String schoolId,
    required String role,
    required String actor,
    required String category,
    required String reason,
    required String normalized,
  }) async {
    try {
      await _postJson(
        endpoint,
        headers: {
          'Content-Type': 'application/json',
          'X-Shule-Event': 'mobile_prompt_injection_blocked',
        },
        body: {
          'mode': 'security_alert',
          'schoolId': schoolId,
          'role': role,
          'actor': actor,
          'eventType': 'mobile_prompt_injection_blocked',
          'category': category,
          'reason': reason,
          'notifyOwner': true,
          'data': {
            'platform': 'android',
            'snippet': normalized.length > 220
                ? normalized.substring(0, 220)
                : normalized,
          },
        },
        timeout: const Duration(seconds: 4),
      );
    } catch (_) {
      // Best-effort alert; never block returning the security policy message.
    }
  }

  Future<http.Response> _postJson(
    Uri endpoint, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
    required Duration timeout,
  }) {
    return _client
        .post(endpoint, headers: headers, body: jsonEncode(body))
        .timeout(timeout);
  }
}
