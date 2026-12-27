import 'dart:async';

import '../../domain/case_number_normalizer.dart';
import '../../domain/entities/advocate_request.dart';
import '../../domain/entities/advocate_search_filter.dart';
import '../../domain/entities/case_lookup.dart';
import '../../domain/entities/client_case.dart';
import '../../domain/entities/legal_statute.dart';
import '../../domain/entities/offence.dart';
import '../../domain/entities/public_advocate.dart';
import '../../domain/repositories/advocate_discovery_repository.dart';
import 'mock_offences.dart';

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
    List<PublicCaseRecord>? publicRecords,
    List<Object>? lookupFailures,
  }) : advocates = List.of(advocates ?? _seedAdvocates),
       cases = List.of(cases ?? _seedCases),
       requests = List.of(requests ?? const []),
       publicRecords = List.of(publicRecords ?? _seedPublicRecords),
       lookupFailures = List.of(lookupFailures ?? const []) {
    _controller = StreamController<List<AdvocateRequest>>.broadcast();
  }

  final List<PublicAdvocate> advocates;
  final List<ClientCaseBrief> cases;
  final List<AdvocateRequest> requests;

  /// Non-PII cause-list snapshots served by the demo lookup (mirrors the
  /// six `is_demo_seed` rows in db/seed.sql).
  final List<PublicCaseRecord> publicRecords;

  /// Queued failures thrown (and consumed) by [lookupCaseByNumber] before
  /// serving real data — lets widget tests prove the error/retry path
  /// never masquerades as `not_found`.
  final List<Object> lookupFailures;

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

  /// Mirrors the six synthetic `is_demo_seed` rows in db/seed.sql — zero
  /// real PII; every card renders with the demo badge.
  static final _seedPublicRecords = [
    PublicCaseRecord(
      id: 'mock-rec-bail',
      caseNumber: 'BB-2201/2026',
      caseType: 'bail',
      court: 'Dhaka CMM Court 1',
      district: 'Dhaka',
      filingYear: 2026,
      statusLabelBn: 'শুনানি চলছে',
      statusLabelEn: 'Hearing ongoing',
      lastHearingDate: DateTime.utc(2026, 1, 12),
      nextHearingDate: DateTime.utc(2026, 2, 2),
      sourceName: 'Demo Public Cause-List Snapshot',
      syncedAt: DateTime.utc(2026, 1, 15, 9),
      isDemoSeed: true,
    ),
    PublicCaseRecord(
      id: 'mock-rec-criminal',
      caseNumber: 'CR-455/2026',
      caseType: 'criminal',
      court: 'Dhaka CMM Court 2',
      district: 'Dhaka',
      filingYear: 2026,
      statusLabelBn: 'জামিন শুনানির অপেক্ষায়',
      statusLabelEn: 'Awaiting bail hearing',
      lastHearingDate: DateTime.utc(2026, 1, 5),
      nextHearingDate: DateTime.utc(2026, 1, 26),
      sourceName: 'Demo Public Cause-List Snapshot',
      syncedAt: DateTime.utc(2026, 1, 14, 9),
      isDemoSeed: true,
    ),
    PublicCaseRecord(
      id: 'mock-rec-family',
      caseNumber: 'FC-77/2025',
      caseType: 'family',
      court: 'Chattogram Family Court',
      district: 'Chattogram',
      filingYear: 2025,
      statusLabelBn: 'মধ্যস্থতার ধাপে',
      statusLabelEn: 'Mediation stage',
      lastHearingDate: DateTime.utc(2025, 11, 20),
      nextHearingDate: DateTime.utc(2026, 1, 15),
      sourceName: 'Demo Public Cause-List Snapshot',
      syncedAt: DateTime.utc(2026, 1, 13, 9),
      isDemoSeed: true,
    ),
    PublicCaseRecord(
      id: 'mock-rec-property',
      caseNumber: 'TS-88/2025',
      caseType: 'property',
      court: 'Dhaka District Court',
      district: 'Dhaka',
      filingYear: 2025,
      statusLabelBn: 'দলিল যাচাই চলছে',
      statusLabelEn: 'Document verification ongoing',
      lastHearingDate: DateTime.utc(2025, 12, 1),
      sourceName: 'Demo Public Cause-List Snapshot',
      syncedAt: DateTime.utc(2026, 1, 12, 9),
      isDemoSeed: true,
    ),
    PublicCaseRecord(
      id: 'mock-rec-labor',
      caseNumber: 'LC-12/2026',
      caseType: 'labor',
      court: 'Dhaka Labour Court',
      district: 'Dhaka',
      filingYear: 2026,
      statusLabelBn: 'মজুরি নোটিসের উত্তর প্রত্যাশিত',
      statusLabelEn: 'Reply to wage notice expected',
      lastHearingDate: DateTime.utc(2026, 1, 8),
      nextHearingDate: DateTime.utc(2026, 1, 29),
      sourceName: 'Demo Public Cause-List Snapshot',
      syncedAt: DateTime.utc(2026, 1, 11, 9),
      isDemoSeed: true,
    ),
    PublicCaseRecord(
      id: 'mock-rec-women-child',
      caseNumber: 'NARI-5/2026',
      caseType: 'women_child',
      court: 'Dhaka CMM Court 2',
      district: 'Dhaka',
      filingYear: 2026,
      statusLabelBn: 'অভিযোগ অনুসন্ধানাধীন',
      statusLabelEn: 'Complaint under inquiry',
      lastHearingDate: DateTime.utc(2026, 1, 10),
      nextHearingDate: DateTime.utc(2026, 2, 5),
      sourceName: 'Demo Public Cause-List Snapshot',
      syncedAt: DateTime.utc(2026, 1, 10, 9),
      isDemoSeed: true,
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

  @override
  Future<CaseLookupResult> lookupCaseByNumber({
    required String caseNumber,
    String? district,
    String? court,
  }) async {
    if (lookupFailures.isNotEmpty) throw lookupFailures.removeAt(0);
    final trimmed = caseNumber.trim();
    if (trimmed.length < 2 || trimmed.length > 80) {
      throw StateError('invalid_case_number');
    }
    await Future<void>.delayed(Duration.zero);
    final norm = CaseNumberNormalizer.normalize(trimmed)!;
    final districtFilter = _blankToNull(district)?.toLowerCase();
    final courtFilter = _blankToNull(court)?.toLowerCase();

    // Tier 1 — own cases only (single implicit demo client).
    final own = _findOwnCase(norm, districtFilter, courtFilter);
    if (own != null) return own;

    // Tier 2 — public snapshots, newest sync first, capped at 10.
    final matches = _findSnapshots(norm, districtFilter, courtFilter);
    if (matches.isNotEmpty) {
      return CaseLookupResult(
        source: CaseLookupSource.publicRecord,
        normalizedCaseNumber: norm,
        publicRecords: matches.take(10).toList(),
      );
    }

    // Tier 3 — not found with the documented prefix hint.
    return CaseLookupResult(
      source: CaseLookupSource.notFound,
      normalizedCaseNumber: norm,
      suggestedCaseType: _suggestedType(norm),
    );
  }

  CaseLookupResult? _findOwnCase(
    String norm,
    String? dFilter,
    String? cFilter,
  ) {
    for (final c in cases) {
      if (CaseNumberNormalizer.normalize(c.caseNumber ?? '') == norm &&
          _matchesOptional(c.district, dFilter) &&
          _matchesOptional(c.court, cFilter)) {
        return CaseLookupResult(
          source: CaseLookupSource.ownCase,
          normalizedCaseNumber: norm,
          ownCaseId: c.id,
          ownCaseType: c.caseType,
          ownCaseDistrict: c.district,
          ownCaseCourt: c.court,
          ownCaseState: c.state,
        );
      }
    }
    return null;
  }

  List<PublicCaseRecord> _findSnapshots(
    String norm,
    String? dFilter,
    String? cFilter,
  ) =>
      publicRecords
          .where(
            (r) =>
                CaseNumberNormalizer.normalize(r.caseNumber) == norm &&
                _matchesOptional(r.district, dFilter) &&
                _matchesOptional(r.court, cFilter),
          )
          .toList()
        ..sort((a, b) => b.syncedAt.compareTo(a.syncedAt));

  @override
  Future<ClientCaseBrief> createClientCaseFromRecord({
    required String publicRecordId,
    String? description,
  }) async {
    await Future<void>.delayed(Duration.zero);
    PublicCaseRecord? record;
    for (final r in publicRecords) {
      if (r.id == publicRecordId) {
        record = r;
        break;
      }
    }
    if (record == null) throw StateError('public_record_not_found');
    final brief = ClientCaseBrief(
      id: 'mock-case-from-record-${++_caseSeq}',
      caseType: record.caseType,
      caseNumber: record.caseNumber,
      district: record.district,
      court: record.court,
    );
    cases.insert(0, brief);
    return brief;
  }

  /// Offline parity fixture mirroring the seeded catalog's top ranks per
  /// case type (PR #83 allowlist subset). Metadata only — no body text.
  static LegalStatuteRef _law(
    int id,
    String title,
    int year,
    String language, {
    bool review = false,
    String? noteEn,
    String? noteBn,
    String? amendmentEn,
    String? amendmentBn,
  }) => LegalStatuteRef(
    actId: id,
    title: title,
    year: year,
    language: language,
    needs2026Review: review,
    amendmentNoteEn: amendmentEn,
    amendmentNoteBn: amendmentBn,
    noteEn: noteEn,
    noteBn: noteBn,
    sourceUrl: 'https://bdlaws.minlaw.gov.bd/act-print-$id.html',
    sourceAttribution: 'Mock catalog (demo parity)',
  );

  static final Map<String, List<LegalStatuteRef>> _statuteCatalog = {
    'bail': [
      _law(
        75,
        'The Code of Criminal Procedure, 1898',
        1898,
        'en',
        review: true,
        noteEn: 'Governs bail applications, bonds and remand procedure.',
        noteBn: 'জামিন আবেদন, জামিননামা ও রিমান্ড প্রক্রিয়া পরিচালনা করে।',
        amendmentEn: 'Amended by Ordinance 2025 (act id 1549).',
        amendmentBn: 'অধ্যাদেশ, ২০২৫ (act id 1549) দ্বারা সংশোধিত।',
      ),
      _law(
        11,
        'The Penal Code, 1860',
        1860,
        'en',
        noteEn: 'Determines which offences are bailable.',
        noteBn: 'কোন অপরাধ জামিনযোগ্য তা নির্ধারণ করে।',
      ),
      _law(
        302,
        'The Probation of Offenders Ordinance, 1960',
        1960,
        'en',
        review: true,
        noteEn: 'Relevant to bail and release decisions.',
        noteBn: 'জামিন ও মুক্তির সিদ্ধান্তে প্রাসঙ্গিক।',
      ),
    ],
    'criminal': [
      _law(
        11,
        'The Penal Code, 1860',
        1860,
        'en',
        noteEn: 'Defines the substantive criminal offences and penalties.',
        noteBn: 'মূল ফৌজদারি অপরাধ ও দণ্ড সম্পর্কিত আইন।',
      ),
      _law(
        75,
        'The Code of Criminal Procedure, 1898',
        1898,
        'en',
        review: true,
        noteEn: 'Procedure for arrest, investigation, trial, bail and appeal.',
        noteBn: 'গ্রেপ্তার, তদন্ত, বিচার, জামিন ও আপিলের প্রক্রিয়া।',
        amendmentEn: 'Amended by Ordinance 2025 (act id 1549).',
        amendmentBn: 'অধ্যাদেশ, ২০২৫ (act id 1549) দ্বারা সংশোধিত।',
      ),
      _law(
        24,
        'The Evidence Act, 1872',
        1872,
        'en',
        noteEn: 'Rules of admissibility, burden and standard of proof.',
        noteBn: 'সাক্ষ্যগ্রহণ, প্রমাণের বোঝা ও মানদণ্ডের নিয়ম।',
      ),
      _law(
        46,
        'The Negotiable Instruments Act, 1881',
        1881,
        'en',
        noteEn: 'Cheque-dishonour complaints (section 138).',
        noteBn: 'চেক অনাদায়ের অভিযোগ (ধারা ১৩৮)।',
      ),
    ],
    'family': [
      _law(
        1444,
        'পারিবারিক আদালত আইন, ২০২৩',
        2023,
        'bn',
        review: true,
        noteEn: 'Establishes family courts and their jurisdiction.',
        noteBn: 'পারিবারিক আদালত গঠন ও এখতিয়ার নির্ধারণ করে।',
      ),
      _law(
        305,
        'The Muslim Family Laws Ordinance, 1961',
        1961,
        'en',
        noteEn: 'Muslim marriage, divorce (talaq), dower and family matters.',
        noteBn: 'মুসলিম বিবাহ, তালাক, দেনমোহর ও পারিবারিক বিষয়।',
      ),
      _law(
        64,
        'The Guardians and Wards Act, 1890',
        1890,
        'en',
        noteEn: 'Guardianship of the person and property of minors.',
        noteBn: 'নাবালকের ব্যক্তি ও সম্পত্তির অভিভাবকত্ব।',
      ),
      _law(
        20,
        'The Divorce Act, 1869',
        1869,
        'en',
        noteEn: 'Court divorce for Christian marriages.',
        noteBn: 'খ্রিস্টান বিবাহের আদালতীয় বিচ্ছেদ।',
      ),
    ],
    'property': [
      _law(
        86,
        'The Code of Civil Procedure, 1908',
        1908,
        'en',
        review: true,
        noteEn: 'Civil suit procedure — filing, evidence, execution (T.S.).',
        noteBn: 'দেওয়ানী মোকদ্দমার প্রক্রিয়া — দাখিল, সাক্ষ্য ও কার্যকরীকরণ।',
        amendmentEn: 'Amended by Ordinance 2025 (act id 1531).',
        amendmentBn: 'অধ্যাদেশ, ২০২৫ (act id 1531) দ্বারা সংশোধিত।',
      ),
      _law(
        48,
        'The Transfer of Property Act, 1882',
        1882,
        'en',
        noteEn: 'Transfers of property: sale, mortgage, lease and gift.',
        noteBn: 'সম্পত্তি হস্তান্তর: বিক্রয়, বন্ধক, লিজ ও দান।',
      ),
      _law(
        36,
        'The Specific Relief Act, 1877',
        1877,
        'en',
        noteEn: 'Specific performance, injunctions, recovering possession.',
        noteBn: 'চুক্তি বিশেষভাবে পালন, নিষেধাজ্ঞা ও দখল-পুনরুদ্ধার।',
      ),
      _law(
        90,
        'The Registration Act, 1908',
        1908,
        'en',
        noteEn: 'Registration of documents affecting immovable property.',
        noteBn: 'স্থাবর সম্পত্তি-সংশ্লিষ্ট দস্তাবেজ নিবন্ধন।',
      ),
    ],
    'labor': [
      _law(
        952,
        'বাংলাদেশ শ্রম আইন, ২০০৬',
        2006,
        'bn',
        noteEn:
            'Wages, working hours, service conditions, industrial relations.',
        noteBn: 'মজুরি, কর্মঘণ্টা, সেবার শর্তাবলি ও শিল্প-সম্পর্ক।',
      ),
      _law(
        1285,
        'বাংলাদেশ ইপিজেড শ্রম আইন, ২০১৯',
        2019,
        'bn',
        noteEn: 'Labour conditions specific to export processing zones.',
        noteBn: 'রপ্তানি প্রক্রিয়াকরণ এলাকার শ্রমিকদের জন্য বিশেষ শ্রম-আইন।',
      ),
    ],
    'women_child': [
      _law(
        835,
        'নারী ও শিশু নির্যাতন দমন আইন, ২০০০',
        2000,
        'bn',
        review: true,
        noteEn: 'Core tribunal law for offences against women and children.',
        noteBn: 'নারী ও শিশুদের প্রতি অপরাধে ট্রাইব্যুনাল-সংশ্লিষ্ট মূল আইন।',
        amendmentEn:
            'Amended 2020 (act id 1351) & ordinance 2025 (act id 1524).',
        amendmentBn:
            '২০২০ (act id 1351) ও ২০২৫ অধ্যাদেশে (act id 1524) সংশোধিত।',
      ),
      _law(
        1063,
        'পারিবারিক সহিংসতা (প্রতিরোধ ও সুরক্ষা) আইন, ২০১০',
        2010,
        'bn',
        noteEn: 'Protection orders and relief for survivors.',
        noteBn: 'সুরক্ষা আদেশ ও ভুক্তভোগীদের ত্রাণ।',
      ),
      _law(
        1119,
        'শিশু আইন, ২০১৩',
        2013,
        'bn',
        noteEn: 'Juvenile justice: children in contact with law.',
        noteBn: 'শিশু আদালত, শিশু-ন্যায়বিচার ও সুরক্ষা ব্যবস্থা।',
      ),
      _law(
        1207,
        'বাল্যবিবাহ নিরোধ আইন, ২০১৭',
        2017,
        'bn',
        noteEn: 'Prohibition and punishment of child marriage.',
        noteBn: 'শিশু বিবাহ নিষেধ ও দণ্ডবিধান।',
      ),
    ],
  };

  @override
  Future<List<LegalStatuteRef>> getStatutesForCaseType(
    String caseType, {
    int limit = 4,
  }) async {
    if (!ClientCaseDraft.allowedCaseTypes.contains(caseType)) {
      throw StateError('invalid_case_type');
    }
    await Future<void>.delayed(Duration.zero);
    final laws = _statuteCatalog[caseType] ?? const <LegalStatuteRef>[];
    return laws.take(limit.clamp(1, 15)).toList();
  }

  /// Recorded law sections by case id.
  final Map<String, String> caseOffences = {};

  @override
  Future<OffenceGuide> getOffenceGuide({
    String? caseType,
    String? caseId,
  }) async => OffenceGuide(
    known: mockOffences.where((o) => o.id == caseOffences[caseId]).firstOrNull,
    possible: [
      for (final o in mockOffences)
        if (caseType == null || o.caseType == caseType) o,
    ],
  );

  @override
  Future<void> setCaseOffence({
    required String caseId,
    String? offenceId,
  }) async {
    if (offenceId == null) {
      caseOffences.remove(caseId);
    } else {
      caseOffences[caseId] = offenceId;
    }
  }

  static String? _blankToNull(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static bool _matchesOptional(String? actual, String? filter) =>
      filter == null || (actual ?? '').trim().toLowerCase() == filter;

  /// Mirrors the RPC's documented tier-3 heuristic exactly.
  static String? _suggestedType(String normalized) {
    if (RegExp(r'^(GR|CR)').hasMatch(normalized)) return 'criminal';
    if (normalized.startsWith('FC')) return 'family';
    if (normalized.startsWith('TS')) return 'property';
    if (normalized.startsWith('LC')) return 'labor';
    if (RegExp(r'^(NARI|WC)').hasMatch(normalized)) return 'women_child';
    return null;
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
