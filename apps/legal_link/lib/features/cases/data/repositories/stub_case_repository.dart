import 'dart:async';

import '../../domain/entities/case_advocate_management.dart';
import '../../domain/entities/case_detail.dart';
import '../../domain/entities/case_export.dart';
import '../../domain/repositories/case_repository.dart';
import '../sources/hive_case_cache.dart';

/// In-memory + Hive-cached [CaseRepository] for demo & deterministic Sprint 4 tests.
class StubCaseRepository implements CaseRepository {
  StubCaseRepository({
    HiveCaseCache? cache,
    Map<String, CaseDetail>? initialCases,
    Map<String, CaseAdvocateFeeStatus>? feeStatuses,
    Map<String, List<CaseAdvocateHistoryEntry>>? histories,
  }) : _cache = cache ?? HiveCaseCache(),
       _feeStatuses = feeStatuses ?? <String, CaseAdvocateFeeStatus>{},
       _histories = histories ?? <String, List<CaseAdvocateHistoryEntry>>{},
       _store = {
         for (final entry in (initialCases ?? _defaultCases()).entries)
           entry.key: entry.value,
       };

  final HiveCaseCache _cache;
  final Map<String, CaseDetail> _store;
  final Map<String, CaseAdvocateFeeStatus> _feeStatuses;
  final Map<String, List<CaseAdvocateHistoryEntry>> _histories;

  static Map<String, CaseDetail> _defaultCases() {
    final seeded = _buildSeededBailCase('CASE-2026-DHAKA-001');
    final uuidCase = _buildSeededBailCase(
      '33333333-3333-3333-3333-333333333301',
    );
    return {seeded.id: seeded, uuidCase.id: uuidCase};
  }

  static CaseDetail _buildSeededBailCase(String id) {
    final now = DateTime.now().toUtc();
    return CaseDetail(
      id: id,
      caseNumber: 'GR-2026-0412',
      clientId: '11111111-1111-1111-1111-111111111101',
      advocateId: '11111111-1111-1111-1111-111111111201',
      advocateName: 'এডভোকেট রহমান',
      advocateVerified: true,
      caseType: 'bail',
      court: 'Dhaka CMM Court 1',
      district: 'Dhaka',
      state: CaseLifecycleState.active,
      updatedAt: now,
      hearings: _buildSeededHearings(id, now),
    );
  }

  static List<HearingEntry> _buildSeededHearings(String id, DateTime now) {
    return [
      HearingEntry(
        id: '$id-h1',
        caseId: id,
        hearingDate: now.subtract(const Duration(days: 14)),
        court: 'Dhaka CMM Court 1',
        outcomeNotes: 'প্রাথমিক জামিন আবেদন আদালতে দাখিল করা হয়েছে।',
        enteredBy: '11111111-1111-1111-1111-111111111201',
        publishedAt: now.subtract(const Duration(days: 14)),
      ),
      HearingEntry(
        id: '$id-h2',
        caseId: id,
        hearingDate: now.subtract(const Duration(days: 7)),
        court: 'Dhaka CMM Court 1',
        outcomeNotes: 'জামিন আবেদন দাখিল; বিপক্ষ সময় চেয়েছে।',
        nextHearingDate: now.add(const Duration(days: 14)),
        enteredBy: '11111111-1111-1111-1111-111111111201',
        publishedAt: now.subtract(const Duration(days: 7)),
      ),
      HearingEntry(
        id: '$id-h3',
        caseId: id,
        hearingDate: now.add(const Duration(days: 14)),
        court: 'Dhaka CMM Court 1',
        outcomeNotes: 'পরবর্তী জামিন শুনানির নির্ধারিত তারিখ।',
        enteredBy: '11111111-1111-1111-1111-111111111201',
        publishedAt: now.subtract(const Duration(days: 1)),
      ),
      HearingEntry(
        id: '$id-h4-draft',
        caseId: id,
        hearingDate: now,
        court: 'Dhaka CMM Court 1',
        outcomeNotes:
            'আইনজীবীর অভ্যন্তরীণ খসড়া নোট (ক্লায়েন্ট দেখতে পাবেন না)।',
        enteredBy: '11111111-1111-1111-1111-111111111201',
        publishedAt: null,
      ),
    ];
  }

  @override
  Future<CaseDetailResult> getCaseDetail(
    String caseId, {
    required bool clientReadOnly,
    bool forceOffline = false,
  }) async {
    if (forceOffline) {
      final cached = _cache.read(caseId);
      if (cached == null) {
        throw StateError('কোনো অফলাইন ক্যাশ পাওয়া যায়নি।');
      }
      return CaseDetailResult(
        caseDetail: _filterHearings(cached.caseDetail, clientReadOnly),
        fromCache: true,
        cachedAt: cached.cachedAt,
      );
    }
    final detail = _store.putIfAbsent(
      caseId,
      () => _buildSeededBailCase(caseId),
    );
    await _cache.save(detail);
    return CaseDetailResult(
      caseDetail: _filterHearings(detail, clientReadOnly),
      fromCache: false,
      cachedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<HearingEntry> logHearing({
    required String caseId,
    required DateTime hearingDate,
    required String court,
    required String outcomeNotes,
    DateTime? nextHearingDate,
    required bool publishImmediately,
    required String advocateId,
  }) async {
    final now = DateTime.now().toUtc();
    final current = _store.putIfAbsent(
      caseId,
      () => _buildSeededBailCase(caseId),
    );
    final entry = HearingEntry(
      id: '$caseId-h-${current.hearings.length + 1}',
      caseId: caseId,
      hearingDate: hearingDate,
      court: court,
      outcomeNotes: outcomeNotes,
      nextHearingDate: nextHearingDate,
      enteredBy: advocateId,
      publishedAt: publishImmediately ? now : null,
      createdAt: now,
      updatedAt: now,
    );
    final updated = current.copyWith(
      hearings: [...current.hearings, entry],
      updatedAt: now,
    );
    _store[caseId] = updated;
    await _cache.save(updated);
    return entry;
  }

  @override
  Future<void> requestUpdate(String caseId) async {}

  @override
  Future<CaseAdvocateFeeStatus> getCaseAdvocateFeeStatus(String caseId) async {
    final override = _feeStatuses[caseId];
    if (override != null) return override;
    final detail = _store[caseId];
    if (detail?.advocateId == null) {
      return CaseAdvocateFeeStatus(caseId: caseId, hasAdvocate: false);
    }
    return CaseAdvocateFeeStatus(
      caseId: caseId,
      hasAdvocate: true,
      advocateId: detail!.advocateId,
      advocateDisplayName: detail.advocateName,
      paidInvoiceCount: 1,
      paidTotal: 1150,
      feeStatus: CaseFeeStatus.allPaid,
      canRemove: true,
    );
  }

  @override
  Future<CaseAdvocateRemovalResult> removeCaseAdvocate(
    String caseId, {
    String? reason,
    String intent = 'removed',
  }) async {
    final fee = await getCaseAdvocateFeeStatus(caseId);
    if (!fee.hasAdvocate) {
      throw StateError('no_advocate_assigned');
    }
    if (fee.feeStatus == CaseFeeStatus.unpaidFees) {
      throw StateError('unpaid_advocate_fees');
    }
    _applyStubRemoval(caseId, fee, intent);
    return CaseAdvocateRemovalResult(
      caseId: caseId,
      previousAdvocateId: fee.advocateId!,
      newState: 'created',
      feeStatus: fee.feeStatus,
      paidInvoiceCount: fee.paidInvoiceCount,
      paidTotal: fee.paidTotal,
      removedAt: DateTime.now().toUtc(),
    );
  }

  void _applyStubRemoval(
    String caseId,
    CaseAdvocateFeeStatus fee,
    String intent,
  ) {
    final detail = _store[caseId];
    if (detail != null) {
      _store[caseId] = detail.copyWith(
        clearAdvocate: true,
        state: detail.state == CaseLifecycleState.active
            ? CaseLifecycleState.created
            : detail.state,
        updatedAt: DateTime.now().toUtc(),
      );
    }
    _histories[caseId] = [
      ...?_histories[caseId],
      CaseAdvocateHistoryEntry(
        caseId: caseId,
        action: CaseAdvocateAction.fromWire(intent),
        feeStatus: fee.feeStatus,
        paidInvoiceCount: fee.paidInvoiceCount,
        paidTotal: fee.paidTotal,
        createdAt: DateTime.now().toUtc(),
      ),
    ];
    _feeStatuses[caseId] = CaseAdvocateFeeStatus(
      caseId: caseId,
      hasAdvocate: false,
      feeStatus: CaseFeeStatus.noAdvocate,
    );
  }

  @override
  Future<List<CaseAdvocateHistoryEntry>> listCaseAdvocateHistory(
    String caseId,
  ) async => _histories[caseId] ?? const [];

  @override
  Future<CaseExportBundle> getCaseExportBundle(String caseId) async {
    final detail = _store[caseId];
    final fee = await getCaseAdvocateFeeStatus(caseId);
    return CaseExportBundle(
      caseId: caseId,
      caseNumber: detail?.caseNumber,
      caseNumberNormalized: detail?.caseNumber?.toUpperCase(),
      caseType: detail?.caseType ?? '',
      state: detail?.state.wireValue ?? '',
      district: detail?.district,
      court: detail?.court,
      advocateName: detail?.advocateName,
      hearings: [
        for (final h in detail?.hearings ?? const <HearingEntry>[])
          if (h.isPublished)
            CaseExportHearing(
              hearingDate: h.hearingDate,
              court: h.court,
              outcomeNotes: h.outcomeNotes,
              nextHearingDate: h.nextHearingDate,
            ),
      ],
      invoicesSummary: CaseExportInvoicesSummary(
        paidCount: fee.paidInvoiceCount,
        paidTotal: fee.paidTotal,
        unpaidCount: fee.unpaidInvoiceCount,
        unpaidTotal: fee.unpaidTotal,
        feeClearanceStatus: fee.feeStatus.wireValue,
      ),
      advocateHistory: [
        for (final h
            in _histories[caseId] ?? const <CaseAdvocateHistoryEntry>[])
          CaseExportHistoryEntry(
            createdAt: h.createdAt,
            action: h.action.wireValue,
            feeStatus: h.feeStatus.wireValue,
            paidInvoiceCount: h.paidInvoiceCount,
            paidTotal: h.paidTotal,
          ),
      ],
      generatedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<String> recordCaseExport(
    String caseId, {
    required String format,
    List<String> sections = const [],
  }) async => 'stub-export-$caseId-$format';

  @override
  Stream<CaseDetail> watchCaseDetail(
    String caseId, {
    required bool clientReadOnly,
    required String owner,
  }) async* {
    // Stub has no realtime; emit the current detail once then stay silent.
    yield* Stream.value(
      _filterHearings(
        _store.putIfAbsent(caseId, () => _buildSeededBailCase(caseId)),
        clientReadOnly,
      ),
    );
  }

  CaseDetail _filterHearings(CaseDetail detail, bool clientReadOnly) {
    final filtered = clientReadOnly
        ? detail.hearings.where((h) => h.isPublished).toList()
        : List<HearingEntry>.from(detail.hearings);
    filtered.sort((a, b) => a.hearingDate.compareTo(b.hearingDate));
    return detail.copyWith(hearings: filtered);
  }
}
