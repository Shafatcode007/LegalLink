import 'dart:async';

import '../../../advocate_discovery/domain/entities/advocate_request.dart';
import '../../domain/repositories/advocate_requests_repository.dart';

/// In-memory [AdvocateRequestsRepository] for demo mode and widget tests.
/// Mirrors the server's guard rules (pending-only transitions, 500-char
/// reason cap) and records reject reasons for assertions. `failWith` injects
/// machine-code failures; `serveFromCache` simulates the offline read path.
class MockAdvocateRequestsRepository implements AdvocateRequestsRepository {
  MockAdvocateRequestsRepository({
    List<AdvocateRequest>? incoming,
    this.failWith,
    this.serveFromCache = false,
    DateTime? cachedAt,
  }) : requests = List.of(incoming ?? _seed()),
       _cachedAt =
           cachedAt ??
           DateTime.now().toUtc().subtract(const Duration(hours: 2)) {
    _controller = StreamController<List<AdvocateRequest>>.broadcast();
  }

  final List<AdvocateRequest> requests;

  /// When set, accept/reject throw StateError with this machine code.
  final String? failWith;

  /// When true, listIncoming reports a cache-served result.
  final bool serveFromCache;

  final DateTime _cachedAt;

  /// Recorded per requestId: trimmed reason or null when blank.
  final rejectedReasons = <String, String?>{};

  late final StreamController<List<AdvocateRequest>> _controller;
  int _seq = 0;

  static List<AdvocateRequest> _seed() => [
    ..._seedPending(),
    ..._seedHistory(),
  ];

  static List<AdvocateRequest> _seedPending() => [
    AdvocateRequest(
      id: 'mock-in-1',
      caseId: 'mock-case-1',
      clientId: 'mock-client-1',
      advocateId: 'mock-adv',
      clientName: 'ক্লায়েন্ট ক',
      message: 'জরুরি জামিন দরকার',
      status: AdvocateRequestStatus.pending,
      createdAt: DateTime.now().toUtc().subtract(const Duration(hours: 3)),
      caseNumber: 'GR-124/2026',
      caseType: 'bail',
      caseDistrict: 'Dhaka',
      caseCourt: 'Dhaka CMM Court 1',
      caseDescription: 'আত্মীয়ের বিরুদ্ধে অভিযোগ',
    ),
    AdvocateRequest(
      id: 'mock-in-2',
      caseId: 'mock-case-2',
      clientId: 'mock-client-2',
      advocateId: 'mock-adv',
      clientName: 'রহিম বিবি',
      status: AdvocateRequestStatus.pending,
      createdAt: DateTime.now().toUtc().subtract(const Duration(days: 1)),
      caseType: 'family',
      caseDistrict: 'Chattogram',
      caseCourt: 'Chattogram Family Court',
    ),
  ];

  static List<AdvocateRequest> _seedHistory() => [
    AdvocateRequest(
      id: 'mock-in-3',
      caseId: 'mock-case-3',
      clientId: 'mock-client-3',
      advocateId: 'mock-adv',
      clientName: 'সলিমা খাতুন',
      status: AdvocateRequestStatus.accepted,
      createdAt: DateTime.now().toUtc().subtract(const Duration(days: 4)),
      respondedAt: DateTime.now().toUtc().subtract(const Duration(days: 3)),
      caseNumber: 'GR-88/2026',
      caseType: 'criminal',
      caseDistrict: 'Dhaka',
      caseCourt: 'Dhaka CMM Court 2',
    ),
    AdvocateRequest(
      id: 'mock-in-4',
      caseId: 'mock-case-4',
      clientId: 'mock-client-4',
      advocateId: 'mock-adv',
      status: AdvocateRequestStatus.rejected,
      rejectionReason: 'এই সপ্তাহে অবসর',
      createdAt: DateTime.now().toUtc().subtract(const Duration(days: 6)),
      respondedAt: DateTime.now().toUtc().subtract(const Duration(days: 5)),
      caseType: 'labor',
      caseDistrict: 'Dhaka',
    ),
  ];

  @override
  Future<IncomingListResult> listIncoming({
    AdvocateRequestStatus? status,
  }) async {
    await Future<void>.delayed(Duration.zero);
    final filtered = status == null
        ? List.of(requests)
        : requests.where((r) => r.status == status).toList();
    return IncomingListResult(
      requests: filtered,
      fromCache: serveFromCache,
      cachedAt: serveFromCache ? _cachedAt : null,
    );
  }

  @override
  Stream<List<AdvocateRequest>> watchIncoming() async* {
    yield List.of(requests);
    yield* _controller.stream;
  }

  @override
  Future<AdvocateRequest> acceptIncoming(String requestId) async {
    await Future<void>.delayed(Duration.zero);
    final failure = failWith;
    if (failure != null) throw StateError(failure);
    final index = _indexOrThrow(requestId);
    final current = requests[index];
    if (!current.isPending) throw StateError('request_not_pending');
    final accepted = current.copyWith(
      status: AdvocateRequestStatus.accepted,
      respondedAt: DateTime.now().toUtc(),
    );
    requests[index] = accepted;
    _emit();
    return accepted;
  }

  @override
  Future<AdvocateRequest> rejectIncoming(
    String requestId, {
    String? reason,
  }) async {
    await Future<void>.delayed(Duration.zero);
    final failure = failWith;
    if (failure != null) throw StateError(failure);
    final trimmed = (reason ?? '').trim();
    if (trimmed.length > 500) throw StateError('reason_too_long');
    final index = _indexOrThrow(requestId);
    final current = requests[index];
    if (!current.isPending) throw StateError('request_not_pending');
    final rejected = current.copyWith(
      status: AdvocateRequestStatus.rejected,
      rejectionReason: trimmed.isEmpty ? null : trimmed,
      respondedAt: DateTime.now().toUtc(),
    );
    requests[index] = rejected;
    rejectedReasons[requestId] = trimmed.isEmpty ? null : trimmed;
    _emit();
    return rejected;
  }

  int _indexOrThrow(String requestId) {
    final index = requests.indexWhere((r) => r.id == requestId);
    if (index == -1) throw StateError('request_not_found');
    return index;
  }

  void _emit() => _controller.add(List.of(requests));

  /// Adds a request (test seeding helper).
  AdvocateRequest addIncoming({
    required String caseId,
    required AdvocateRequestStatus status,
    String? caseNumber,
    String caseType = 'bail',
    String? clientName,
    String? message,
  }) {
    final request = AdvocateRequest(
      id: 'mock-in-${++_seq}x',
      caseId: caseId,
      clientId: 'mock-client-x',
      advocateId: 'mock-adv',
      clientName: clientName,
      message: message,
      status: status,
      createdAt: DateTime.now().toUtc(),
      caseNumber: caseNumber,
      caseType: caseType,
    );
    requests.add(request);
    _emit();
    return request;
  }

  Future<void> dispose() => _controller.close();
}
