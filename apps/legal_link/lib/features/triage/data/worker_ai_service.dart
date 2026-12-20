import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/ai_service.dart';
import '../domain/entities/summary.dart';
import '../domain/entities/triage.dart';
import 'summary_draft_mapper.dart';
import 'template_ai_service.dart';
import 'triage_result_mapper.dart';

/// HTTP [AIService] wired to the Cloudflare Worker `/v1/ai/*` routes (TRD §6.4,
/// Sprint 4 S4-6) with automatic [TemplateAIService] fallback on error/timeout.
class WorkerAIService implements AIService {
  WorkerAIService({
    required String baseUrl,
    http.Client? client,
    this.getAccessToken,
    TemplateAIService? fallback,
    this.timeout = const Duration(seconds: 30),
  }) : _baseUrl = baseUrl.endsWith('/')
           ? baseUrl.substring(0, baseUrl.length - 1)
           : baseUrl,
       _client = client ?? http.Client(),
       _fallback = fallback ?? TemplateAIService();

  final String _baseUrl;
  final http.Client _client;
  final Future<String?> Function()? getAccessToken;
  final TemplateAIService _fallback;
  final Duration timeout;

  @override
  Future<TriageResult> triage(TriageInput input) async {
    try {
      final response = await _postJson('/v1/ai/triage', {
        'case_type': input.caseType,
        'answers': input.answers,
      });
      if (response.statusCode == 200) {
        final decoded =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return triageResultFromJson(decoded);
      }
      _throwIfClientError(response);
    } on StateError {
      rethrow;
    } catch (_) {
      // Fall back to deterministic template checklist on error/timeout.
    }
    return _fallback.triage(input);
  }

  @override
  Future<SummaryDraft> summarize(SummaryInput input) async {
    try {
      final response = await _postJson('/v1/ai/summarize', {
        'raw_notes': input.rawNotes,
        'case_type': input.caseType,
        'language': input.language,
      });
      if (response.statusCode == 200) {
        final decoded =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        return summaryDraftFromJson(decoded);
      }
    } catch (_) {
      // Fall back to raw advocate notes on error/timeout.
    }
    return _fallback.summarize(input);
  }

  void _throwIfClientError(http.Response response) {
    if (response.statusCode == 429) {
      Object? reset;
      try {
        final body = jsonDecode(utf8.decode(response.bodyBytes));
        if (body is Map) {
          final error = body['error'];
          reset = error is Map ? error['reset_at'] : null;
        }
      } on FormatException {
        // Proxies may return plain text for a rate limit.
      }
      throw StateError('rate_limited ${reset ?? ""}');
    }
    if (response.statusCode == 403) throw StateError('Account not verified');
    if (response.statusCode < 500) {
      throw StateError('অনুরোধ গ্রহণ করা হয়নি।');
    }
  }

  Future<http.Response> _postJson(
    String path,
    Map<String, Object?> payload,
  ) async {
    final token = await getAccessToken?.call();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    return _client
        .post(
          Uri.parse('$_baseUrl$path'),
          headers: headers,
          body: jsonEncode(payload),
        )
        .timeout(timeout);
  }
}
