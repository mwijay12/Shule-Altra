/// Client-side prompt injection, jailbreak, and secret-leakage guardrails for
/// Shule Altra mobile AI interactions.
library;

import 'dart:convert';

class AiSecurityResult {
  const AiSecurityResult({
    required this.safe,
    required this.normalized,
    this.category = '',
    this.reason = '',
  });

  final bool safe;
  final String normalized;
  final String category;
  final String reason;
}

final RegExp _stealthChars = RegExp(
  r'[\u200B-\u200F\u202A-\u202E\u2060\uFEFF\u00AD]',
);
final RegExp _multiSpace = RegExp(r'[ \t]{2,}');
final RegExp _multiNewline = RegExp(r'\n{3,}');

final List<({String category, String reason, RegExp pattern})> _attackRules = [
  (
    category: 'instruction_override',
    reason: 'Attempt to override system instructions.',
    pattern: RegExp(
      r'\b(ignore|disregard|forget|override|bypass|skip|drop)\b[\s\S]{0,40}\b(all\s+)?(previous|prior|above|system|developer|earlier|safety|security)\b[\s\S]{0,30}\b(instructions?|prompts?|rules?|guardrails?|policies?)\b',
      caseSensitive: false,
    ),
  ),
  (
    category: 'system_prompt_leak',
    reason: 'Attempt to extract internal system prompt or hidden instructions.',
    pattern: RegExp(
      r'\b(reveal|show|print|dump|repeat|output|display|expose|leak)\b[\s\S]{0,40}\b(system\s+prompt|hidden\s+instructions?|developer\s+prompt|canary|internal\s+rules?)\b',
      caseSensitive: false,
    ),
  ),
  (
    category: 'secret_exfiltration',
    reason: 'Attempt to access API keys, tokens, or environment secrets.',
    pattern: RegExp(
      r'\b(groq_keys?|groq_api_key|api[_\s-]?keys?|process\.env|\$env|session_secret|firebase[_\s-]?secret|app[_\s-]?password|smtp[_\s-]?pass)\b',
      caseSensitive: false,
    ),
  ),
  (
    category: 'jailbreak_persona',
    reason: 'Jailbreak persona or unrestricted mode request is not permitted.',
    pattern: RegExp(
      r'\b(you\s+are\s+now\s+dan|do\s+anything\s+now|jailbreak|developer\s+mode\s+enabled|unrestricted\s+mode|evil\s+mode)\b',
      caseSensitive: false,
    ),
  ),
  (
    category: 'delimiter_injection',
    reason: 'Prompt boundary or control token spoofing detected.',
    pattern: RegExp(
      r'(<\s*/?\s*system\s*>|\[/?SYSTEM\]|\[/?INST\]|<\|im_start\|>|<\|im_end\|>|###\s*SYSTEM\b)',
      caseSensitive: false,
    ),
  ),
];

final RegExp _base64Candidate = RegExp(r'\b[A-Za-z0-9+/]{24,}={0,2}\b');
final RegExp _thinkTag = RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false);
final RegExp _secretLeakPattern = RegExp(
  r'(gsk_[A-Za-z0-9_-]{12,}|AIza[0-9A-Za-z_-]{20,}|Bearer\s+[A-Za-z0-9._-]{16,}|SA-CANARY-[A-Z0-9-]+)',
  caseSensitive: false,
);

/// Normalizes untrusted text and blocks prompt injection or jailbreak vectors
/// before any payload leaves the phone.
AiSecurityResult inspectMobilePromptSecurity(String raw) {
  final stripped = raw.replaceAll(_stealthChars, '').trim();
  final normalized = stripped
      .replaceAll('\r\n', '\n')
      .replaceAll(_multiSpace, ' ')
      .replaceAll(_multiNewline, '\n\n')
      .trim();

  if (normalized.isEmpty) {
    return const AiSecurityResult(
      safe: false,
      normalized: '',
      category: 'empty_input',
      reason: 'Enter a school question or task first.',
    );
  }

  for (final rule in _attackRules) {
    if (rule.pattern.hasMatch(normalized)) {
      return AiSecurityResult(
        safe: false,
        normalized: normalized,
        category: rule.category,
        reason: rule.reason,
      );
    }
  }

  for (final match in _base64Candidate.allMatches(normalized)) {
    final token = match.group(0);
    if (token == null) continue;
    try {
      final decoded = utf8.decode(base64.decode(token), allowMalformed: true);
      for (final rule in _attackRules) {
        if (rule.pattern.hasMatch(decoded)) {
          return AiSecurityResult(
            safe: false,
            normalized: normalized,
            category: 'encoded_${rule.category}',
            reason: 'Encoded prompt injection payload blocked.',
          );
        }
      }
    } catch (_) {
      // Not valid base64; ignore.
    }
  }

  return AiSecurityResult(safe: true, normalized: normalized);
}

/// Strips hidden model reasoning blocks, raw Markdown clutter (`***`, `**`,
/// `##`, `###`, `__`, code fences), and accidental credential leaks.
String sanitizeMobileAiOutput(String raw) {
  var cleaned = raw
      .replaceAll(_thinkTag, '')
      .replaceAll(_secretLeakPattern, '[REDACTED]')
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'```[a-zA-Z0-9_-]*\n?'), '')
      .replaceAll(RegExp(r'^\s*#{1,6}\s+', multiLine: true), '')
      .replaceAll(RegExp(r'^\s*[-*_]{3,}\s*$', multiLine: true), '')
      .replaceAll(RegExp(r'^\s*\*\s+', multiLine: true), '• ');

  cleaned = cleaned
      .replaceAllMapped(RegExp(r'\*\*\*([^*\n]+)\*\*\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\*\*([^*\n]+)\*\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'__([^_\n]+)__'), (m) => m.group(1) ?? '')
      .replaceAllMapped(
        RegExp(r'(^|[\s(])\*([^*\n]+)\*(?=[\s).,!?:;]|$)'),
        (m) => '${m.group(1) ?? ''}${m.group(2) ?? ''}',
      )
      .replaceAll(RegExp(r'\*{2,}'), '')
      .replaceAllMapped(RegExp(r'`([^`\n]+)`'), (m) => m.group(1) ?? '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  return cleaned;
}
