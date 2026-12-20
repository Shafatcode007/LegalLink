import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/ai_service.dart';
import '../domain/entities/summary.dart';
import '../domain/entities/triage.dart';
import 'summary_draft_mapper.dart';
import 'template_ai_service.dart';
import 'triage_result_mapper.dart';

/// HTTP [AIService] wired to the Cloudflare Worker `/v1/ai/*` routes (TRD §6.4,
/// AI Gateway Integration Guide) with automatic [TemplateAIService] fallback.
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
  Future<AiHealthStatus> checkHealth() async {
    final watch = Stopwatch()..start();
    try {
      final response = await _client
          .get(Uri.parse('$_baseUrl/v1/ai/health'))
          .timeout(timeout);
      watch.stop();
      if (response.statusCode != 200) {
        return const AiHealthStatus(reachable: false, provider: 'worker');
      }
      final body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return AiHealthStatus(
        reachable: body['reachable'] as bool? ?? true,
        provider: body['provider'] as String? ?? 'worker',
        hasApiKey:
            body['hasApiKey'] as bool? ?? body['has_api_key'] as bool? ?? false,
        latencyMs:
            (body['latency_ms'] as num?)?.toInt() ?? watch.elapsedMilliseconds,
      );
    } catch (_) {
      return const AiHealthStatus(reachable: false, provider: 'worker');
    }
  }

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
      // Fall back to deterministic template checklist on 5xx / timeout / network error.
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
    if (response.statusCode >= 500) return;
    final envelope = _parseErrorEnvelope(response);
    if (response.statusCode == 401) {
      throw StateError(
        envelope.messageBn ?? 'লগইন করা প্রয়োজন (Authentication required)',
      );
    }
    if (response.statusCode == 429) {
      throw StateError('rate_limited ${envelope.resetAt ?? ""}');
    }
    if (response.statusCode == 403) {
      throw StateError(envelope.messageBn ?? 'Account not verified');
    }
    throw StateError(envelope.messageBn ?? 'অনুরোধ গ্রহণ করা হয়নি।');
  }

  _WorkerError _parseErrorEnvelope(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) return const _WorkerError();
      final error = decoded['error'];
      if (error is Map) {
        return _WorkerError(
          messageBn: error['message_bn'] as String?,
          resetAt: error['reset_at'] ?? decoded['reset_at'],
        );
      }
      return _WorkerError(resetAt: decoded['reset_at']);
    } on FormatException {
      return const _WorkerError();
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

class _WorkerError {
  const _WorkerError({this.messageBn, this.resetAt});

  final String? messageBn;
  final Object? resetAt;
}
