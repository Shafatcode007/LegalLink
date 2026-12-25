import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/advocate_discovery/data/models/case_lookup_dto.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/domain/case_number_normalizer.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/case_lookup.dart';
import 'package:legal_link/features/advocate_discovery/domain/use_cases/create_client_case_from_record.dart';
import 'package:legal_link/features/advocate_discovery/domain/use_cases/lookup_case_by_number.dart';
import 'package:legal_link/features/advocate_discovery/presentation/providers/advocate_discovery_providers.dart';

void main() {
  group('CaseNumberNormalizer mirrors the SQL rule', () {
    test('NULL stays NULL; empty/whitespace collapse to empty', () {
      expect(CaseNumberNormalizer.normalize(null), isNull);
      expect(CaseNumberNormalizer.normalize(''), '');
      expect(CaseNumberNormalizer.normalize('   '), '');
    });

    test('Bangla digits translate to Western digits', () {
      expect(CaseNumberNormalizer.normalize('১২৩'), '123');
      expect(CaseNumberNormalizer.normalize('CR-৭৮৯/২০২৬'), 'CR-789/2026');
    });

    test('documented worked example: trim + collapse + glue + upper', () {
      expect(
        CaseNumberNormalizer.normalize('  gr  ১২৪ / ২০২৬ '),
        'GR 124/2026',
      );
    });

    test('spaces around - and / are glued; casing normalized', () {
      expect(CaseNumberNormalizer.normalize('gr - 124 / 2026'), 'GR-124/2026');
      expect(CaseNumberNormalizer.normalize('Gr/2026'), 'GR/2026');
      expect(CaseNumberNormalizer.normalize('GR-124/2026'), 'GR-124/2026');
    });

    test('separators are never inserted where none existed', () {
      expect(CaseNumberNormalizer.normalize('gr124'), 'GR124');
    });

    test('idempotent', () {
      final once = CaseNumberNormalizer.normalize(' cr ৭ / ২০২৬ ');
      expect(once, 'CR 7/2026');
      expect(CaseNumberNormalizer.normalize(once), once);
    });

    test('SQL-injection text stays inert data', () {
      expect(CaseNumberNormalizer.normalize("' OR 1=1 --"), "' OR 1=1--");
    });
  });

  group('LookupCaseByNumber BVA', () {
    test('validateInput rejects <2 and >80 trimmed chars', () {
      expect(LookupCaseByNumber.validateInput(''), 'invalid_case_number');
      expect(LookupCaseByNumber.validateInput('  '), 'invalid_case_number');
      expect(LookupCaseByNumber.validateInput('a'), 'invalid_case_number');
      expect(LookupCaseByNumber.validateInput('AB'), isNull);
      expect(LookupCaseByNumber.validateInput('A' * 80), isNull);
      expect(LookupCaseByNumber.validateInput('A' * 81), 'invalid_case_number');
    });

    test('invalid input errors before touching the repository', () async {
      final repo = MockAdvocateDiscoveryRepository();
      final useCase = LookupCaseByNumber(repo);
      await expectLater(
        useCase.call(caseNumber: 'a'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'invalid_case_number',
          ),
        ),
      );
    });

    test('valid input trims and reaches the repository', () async {
      final repo = MockAdvocateDiscoveryRepository();
      final useCase = LookupCaseByNumber(repo);
      final result = await useCase.call(caseNumber: ' gr-124/2026 ');
      expect(result.source, CaseLookupSource.ownCase);
      expect(result.ownCaseId, 'mock-case-1');
      expect(result.normalizedCaseNumber, 'GR-124/2026');
    });
  });

  group('Mock repository tiers', () {
    test(
      'all six seeded snapshots resolve as public_record (demo flags)',
      () async {
        final repo = MockAdvocateDiscoveryRepository();
        const numbers = [
          'BB-2201/2026',
          'CR-455/2026',
          'FC-77/2025',
          'TS-88/2025',
          'LC-12/2026',
          'NARI-5/2026',
        ];
        for (final number in numbers) {
          final result = await repo.lookupCaseByNumber(caseNumber: number);
          expect(result.source, CaseLookupSource.publicRecord, reason: number);
          expect(result.publicRecords, isNotEmpty, reason: number);
          for (final record in result.publicRecords) {
            expect(record.isDemoSeed, isTrue, reason: number);
            expect(record.sourceName, 'Demo Public Cause-List Snapshot');
          }
        }
      },
    );

    test('result set capped at 10 records', () async {
      final many = List.generate(
        12,
        (i) => PublicCaseRecord(
          id: 'cap-$i',
          caseNumber: 'CAP-1/2026',
          caseType: 'criminal',
          court: 'Dhaka CMM Court 1',
          district: 'Dhaka',
          statusLabelBn: 'x',
          statusLabelEn: 'x',
          sourceName: 'CK-CAP-FIXTURE',
          syncedAt: DateTime.utc(2026, 1, i + 1),
        ),
      );
      final repo = MockAdvocateDiscoveryRepository(publicRecords: many);
      final result = await repo.lookupCaseByNumber(caseNumber: 'CAP-1/2026');
      expect(result.publicRecords, hasLength(10));
    });

    test('tier-3 suggestions follow the documented prefixes', () async {
      final repo = MockAdvocateDiscoveryRepository();
      Future<String?> suggest(String number) async =>
          (await repo.lookupCaseByNumber(caseNumber: number)).suggestedCaseType;
      expect(await suggest('ZZ-9/2026'), isNull);
      expect(await suggest('GR-1/2026'), 'criminal');
      expect(await suggest('CR-2/2026'), 'criminal');
      expect(await suggest('FC-3/2026'), 'family');
      expect(await suggest('TS-4/2026'), 'property');
      expect(await suggest('LC-5/2026'), 'labor');
      expect(await suggest('NARI-6/2026'), 'women_child');
      expect(await suggest('WC-7/2026'), 'women_child');
    });

    test(
      'district/court filters narrow correctly (case-insensitive)',
      () async {
        final repo = MockAdvocateDiscoveryRepository();
        final wrong = await repo.lookupCaseByNumber(
          caseNumber: 'FC-77/2025',
          district: 'Dhaka',
        );
        expect(wrong.source, CaseLookupSource.notFound);
        final right = await repo.lookupCaseByNumber(
          caseNumber: 'FC-77/2025',
          district: 'chattogram',
        );
        expect(right.source, CaseLookupSource.publicRecord);
        final wrongCourt = await repo.lookupCaseByNumber(
          caseNumber: 'FC-77/2025',
          court: 'Wrong Court',
        );
        expect(wrongCourt.source, CaseLookupSource.notFound);
      },
    );

    test('queued failures throw and never fake not_found', () async {
      final repo = MockAdvocateDiscoveryRepository(
        lookupFailures: [
          StateError('network_offline'),
          StateError('session_required'),
        ],
      );
      await expectLater(
        repo.lookupCaseByNumber(caseNumber: 'BB-2201/2026'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'network_offline',
          ),
        ),
      );
      await expectLater(
        repo.lookupCaseByNumber(caseNumber: 'BB-2201/2026'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'session_required',
          ),
        ),
      );
      final recovered = await repo.lookupCaseByNumber(
        caseNumber: 'BB-2201/2026',
      );
      expect(recovered.source, CaseLookupSource.publicRecord);
    });
  });

  group('createClientCaseFromRecord', () {
    test('links a known snapshot into the case list', () async {
      final repo = MockAdvocateDiscoveryRepository();
      final useCase = CreateClientCaseFromRecord(repo);
      final brief = await useCase.call(publicRecordId: 'mock-rec-labor');
      expect(brief.caseType, 'labor');
      expect(brief.caseNumber, 'LC-12/2026');
      expect(brief.district, 'Dhaka');
      expect(brief.court, 'Dhaka Labour Court');
      expect(brief.state, 'created');
      expect(repo.cases.map((c) => c.id), contains(brief.id));
    });

    test('unknown record id is rejected cleanly', () async {
      final repo = MockAdvocateDiscoveryRepository();
      final useCase = CreateClientCaseFromRecord(repo);
      await expectLater(
        useCase.call(publicRecordId: 'nope'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'public_record_not_found',
          ),
        ),
      );
    });
  });

  group('DTO parsing (all three tiers)', () {
    test('own_case tier maps identity + state', () {
      final dto = CaseLookupResultDto.fromJson({
        'match_source': 'own_case',
        'normalized_case_number': 'GR-124/2026',
        'own_case_id': 'case-uuid',
        'own_case_type': 'bail',
        'own_case_district': 'Dhaka',
        'own_case_court': 'Dhaka CMM Court 1',
        'own_case_state': 'created',
        'public_records': <Object>[],
        'suggested_case_type': null,
      });
      final entity = dto.toEntity();
      expect(entity.source, CaseLookupSource.ownCase);
      expect(entity.ownCaseId, 'case-uuid');
      expect(entity.ownCaseState, 'created');
      expect(entity.publicRecords, isEmpty);
    });

    test('public_record tier maps nullable dates + demo flag', () {
      final dto = CaseLookupResultDto.fromJson({
        'match_source': 'public_record',
        'normalized_case_number': 'TS-88/2025',
        'own_case_id': null,
        'public_records': [
          {
            'id': 'rec-1',
            'case_number': 'TS-88/2025',
            'case_type': 'property',
            'court': 'Dhaka District Court',
            'district': 'Dhaka',
            'filing_year': 2025,
            'status_label_bn': 'দলিল যাচাই চলছে',
            'status_label_en': 'Document verification ongoing',
            'last_hearing_date': '2025-12-01',
            'next_hearing_date': null,
            'source_name': 'Demo Public Cause-List Snapshot',
            'synced_at': '2026-01-12T09:00:00.000Z',
            'is_demo_seed': true,
          },
          {
            'id': 'rec-2',
            'case_number': 'TS-88/2025',
            'case_type': 'property',
            'court': 'X',
            'district': 'Y',
            'filing_year': null,
            'status_label_bn': 'z',
            'status_label_en': 'z',
            'last_hearing_date': null,
            'next_hearing_date': null,
            'source_name': 'S',
            'synced_at': '2026-01-11T09:00:00.000Z',
            'is_demo_seed': false,
          },
        ],
        'suggested_case_type': null,
      });
      final entity = dto.toEntity();
      expect(entity.source, CaseLookupSource.publicRecord);
      expect(entity.publicRecords, hasLength(2));
      final first = entity.publicRecords.first;
      expect(first.isDemoSeed, isTrue);
      expect(first.lastHearingDate, DateTime.utc(2025, 12, 1));
      expect(first.nextHearingDate, isNull);
      expect(first.filingYear, 2025);
      expect(entity.publicRecords.last.isDemoSeed, isFalse);
      expect(entity.publicRecords.last.filingYear, isNull);
    });

    test('not_found tier keeps the suggestion hint (or null)', () {
      final withHint = CaseLookupResultDto.fromJson({
        'match_source': 'not_found',
        'normalized_case_number': 'GR-1/2026',
        'own_case_id': null,
        'public_records': <Object>[],
        'suggested_case_type': 'criminal',
      }).toEntity();
      expect(withHint.source, CaseLookupSource.notFound);
      expect(withHint.suggestedCaseType, 'criminal');

      final withoutHint = CaseLookupResultDto.fromJson({
        'match_source': 'not_found',
        'normalized_case_number': 'QQ-1/2026',
        'own_case_id': null,
        'public_records': <Object>[],
        'suggested_case_type': null,
      }).toEntity();
      expect(withoutHint.suggestedCaseType, isNull);
    });

    test('unknown match_source degrades defensively to not_found', () {
      final dto = CaseLookupResultDto.fromJson({
        'match_source': 'something_new',
        'normalized_case_number': 'X',
      }).toEntity();
      expect(dto.source, CaseLookupSource.notFound);
    });
  });

  group('failure mapping never fakes not_found', () {
    test('offline + session codes map to calm Bangla text', () {
      expect(
        describeFailure(StateError('network_offline')),
        'ইন্টারনেট সংযোগ নেই — আবার চেষ্টা করুন।',
      );
      expect(describeFailure(StateError('session_required')), contains('সেশন'));
      expect(
        describeFailure(StateError('invalid_case_number')),
        contains('২–৮০'),
      );
      expect(
        describeFailure(StateError('public_record_not_found')),
        contains('স্ন্যাপশট'),
      );
    });

    test('offline failure surfaces as an error, not a result', () async {
      final repo = MockAdvocateDiscoveryRepository(
        lookupFailures: [StateError('network_offline')],
      );
      final useCase = LookupCaseByNumber(repo);
      await expectLater(
        useCase.call(caseNumber: 'BB-2201/2026'),
        throwsA(isA<StateError>()),
      );
    });
  });
}
