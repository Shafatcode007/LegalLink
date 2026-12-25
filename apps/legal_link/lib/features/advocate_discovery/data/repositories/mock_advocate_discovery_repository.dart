import 'dart:async';

import '../../domain/entities/advocate_request.dart';
import '../../domain/entities/advocate_search_filter.dart';
import '../../domain/entities/client_case.dart';
import '../../domain/entities/public_advocate.dart';
import '../../domain/repositories/advocate_discovery_repository.dart';

/// In-memory repository for demo mode (`USE_SUPABASE_AUTH=false`) and
/// widget tests. Mirrors the seeded directory shape (verified advocates
/// with districts/courts/specializations/fees) so the UI renders real
/// content without a network. Mutations are reflected in
/// [watchClientRequests] immediately.
class MockAdvocateDiscoveryRepository implements AdvocateDiscoveryRepository {
  MockAdvocateDiscoveryRepository({
    List<PublicAdvocate>? advocates,
    List<ClientCaseBrief>? cases,
    List<AdvocateRequest>? requests,
  }) : advocates = List.of(advocates ?? _seedAdvocates),
       cases = List.of(cases ?? _seedCases),
       requests = List.of(requests ?? const []) {
    _controller = StreamController<List<AdvocateRequest>>.broadcast();
  }

  final List<PublicAdvocate> advocates;
  final List<ClientCaseBrief> cases;
  final List<AdvocateRequest> requests;
  late final StreamController<List<AdvocateRequest>> _controller;

  int _requestSeq = 0;
  int _caseSeq = 0;

  static final _seedAdvocates = [
    PublicAdvocate(
      id: 'mock-adv-1',
      fullName: 'Karim Rahman',
      specializations: ['bail', 'criminal'],
      courts: ['Dhaka CMM Court 1'],
      districts: ['Dhaka'],
      languages: ['bn'],
      yearsPractice: 12,
      feeMinBdt: 5000,
      feeMaxBdt: 15000,
    ),
    PublicAdvocate(
      id: 'mock-adv-2',
      fullName: 'Nasrin Akter',
      specializations: ['criminal', 'women_child'],
      courts: ['Dhaka CMM Court 2'],
      districts: ['Dhaka'],
      languages: ['bn', 'en'],
      yearsPractice: 7,
      feeMinBdt: 4000,
      feeMaxBdt: 12000,
    ),
    PublicAdvocate(
      id: 'mock-adv-3',
      fullName: 'Rafiq Uddin',
      specializations: ['family'],
      courts: ['Chattogram Family Court'],
      districts: ['Chattogram'],
      languages: ['bn'],
      yearsPractice: 3,
    ),
  ];

  static final _seedCases = [
    ClientCaseBrief(
      id: 'mock-case-1',
      caseType: 'bail',
      caseNumber: 'GR-124/2026',
      district: 'Dhaka',
      court: 'Dhaka CMM Court 1',
    ),
    ClientCaseBrief(
      id: 'mock-case-2',
      caseType: 'family',
      district: 'Chattogram',
      court: 'Chattogram Family Court',
    ),
  ];

  @override
  Future<List<PublicAdvocate>> searchAdvocates(
    AdvocateSearchFilter filter,
  ) async {
    if (filter.validationError() != null) {
      throw StateError('invalid_filter');
    }
    await Future<void>.delayed(Duration.zero);
    return advocates.where((a) => _matches(a, filter)).toList();
  }

  bool _matches(PublicAdvocate a, AdvocateSearchFilter f) {
    if (f.type != null && !a.specializations.contains(f.type)) return false;
    if (f.district != null && !a.districts.contains(f.district)) return false;
    if (f.court != null && !a.courts.contains(f.court)) return false;
    if (f.lang != null && !a.languages.contains(f.lang)) return false;
    if (f.minYears != null && (a.yearsPractice ?? 0) < f.minYears!) {
      return false;
    }
    if (f.minFee != null && a.feeMaxBdt != null && a.feeMaxBdt! < f.minFee!) {
      return false;
    }
    if (f.maxFee != null && a.feeMinBdt != null && a.feeMinBdt! > f.maxFee!) {
      return false;
    }
    final query = (f.query ?? '').trim().toLowerCase();
    if (query.isNotEmpty && !a.fullName.toLowerCase().contains(query)) {
      return false;
    }
    return true;
  }

  @override
  Future<PublicAdvocate?> getVerifiedAdvocate(String advocateId) async {
    await Future<void>.delayed(Duration.zero);
    for (final a in advocates) {
      if (a.id == advocateId) return a;
    }
    return null;
  }

  @override
  Future<List<ClientCaseBrief>> listUnassignedClientCases() async {
    await Future<void>.delayed(Duration.zero);
    return List.of(cases);
  }

  @override
  Future<List<AdvocateRequest>> listClientRequests() async {
    await Future<void>.delayed(Duration.zero);
    return List.of(requests.reversed);
  }

  @override
  Stream<List<AdvocateRequest>> watchClientRequests() async* {
    yield List.of(requests.reversed);
    yield* _controller.stream;
  }

  @override
  Future<ClientCaseBrief> createClientCase(ClientCaseDraft draft) async {
    final error = draft.validationError();
    if (error != null) throw StateError(error);
    await Future<void>.delayed(Duration.zero);
    final brief = ClientCaseBrief(
      id: 'mock-case-new-${++_caseSeq}',
      caseType: draft.caseType,
      caseNumber: (draft.caseNumber ?? '').trim().isEmpty
          ? null
          : draft.caseNumber!.trim(),
      district: draft.district,
      court: draft.court,
    );
    cases.insert(0, brief);
    return brief;
  }

  @override
  Future<AdvocateRequest> requestAdvocate({
    required String caseId,
    required String advocateId,
    String? message,
  }) async {
    await Future<void>.delayed(Duration.zero);
    final exists = requests.any(
      (r) => r.caseId == caseId && r.advocateId == advocateId && r.isPending,
    );
    if (exists) throw StateError('request_already_pending');
    ClientCaseBrief? caseBrief;
    for (final c in cases) {
      if (c.id == caseId) {
        caseBrief = c;
        break;
      }
    }
    final request = AdvocateRequest(
      id: 'mock-req-${++_requestSeq}',
      caseId: caseId,
      clientId: 'mock-client',
      advocateId: advocateId,
      advocateName: _nameOf(advocateId),
      message: message,
      createdAt: DateTime.now().toUtc(),
      caseNumber: caseBrief?.caseNumber,
      caseType: caseBrief?.caseType,
      caseDistrict: caseBrief?.district,
      caseCourt: caseBrief?.court,
    );
    requests.add(request);
    _emit();
    return request;
  }

  @override
  Future<AdvocateRequest> requestAdvocateWithNewCase({
    required ClientCaseDraft draft,
    required String advocateId,
    String? message,
  }) async {
    final brief = await createClientCase(draft);
    return requestAdvocate(
      caseId: brief.id,
      advocateId: advocateId,
      message: message,
    );
  }

  @override
  Future<AdvocateRequest> cancelRequest(String requestId) async {
    await Future<void>.delayed(Duration.zero);
    final index = requests.indexWhere((r) => r.id == requestId);
    if (index == -1) throw StateError('request_not_found');
    final current = requests[index];
    if (!current.isPending) throw StateError('request_not_pending');
    final cancelled = current.copyWith(
      status: AdvocateRequestStatus.cancelled,
      respondedAt: DateTime.now().toUtc(),
    );
    requests[index] = cancelled;
    _emit();
    return cancelled;
  }

  String? _nameOf(String advocateId) {
    for (final a in advocates) {
      if (a.id == advocateId) return a.fullName;
    }
    return null;
  }

  void _emit() => _controller.add(List.of(requests.reversed));

  Future<void> dispose() => _controller.close();
}
