import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/advocate_discovery/data/models/advocate_request_dto.dart';
import 'package:legal_link/features/advocate_discovery/data/models/client_case_dto.dart';
import 'package:legal_link/features/advocate_discovery/data/models/public_advocate_dto.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/data/sources/advocate_discovery_cache.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_request.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_search_filter.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/client_case.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/public_advocate.dart';
import 'package:legal_link/features/advocate_discovery/domain/repositories/advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/domain/use_cases/cancel_advocate_request.dart';
import 'package:legal_link/features/advocate_discovery/domain/use_cases/create_client_case.dart';
import 'package:legal_link/features/advocate_discovery/domain/use_cases/search_advocates.dart';
import 'package:legal_link/features/advocate_discovery/domain/use_cases/submit_advocate_request.dart';

void main() {
  group('AdvocateSearchFilter boundary validation', () {
    test('inverted fee range is invalid_filter', () {
      const filter = AdvocateSearchFilter(minFee: 100, maxFee: 50);
      expect(filter.validationError(), 'invalid_filter');
    });

    test('negative years / fees are invalid_filter', () {
      expect(
        const AdvocateSearchFilter(minYears: -1).validationError(),
        'invalid_filter',
      );
      expect(
        const AdvocateSearchFilter(minFee: -5).validationError(),
        'invalid_filter',
      );
      expect(
        const AdvocateSearchFilter(maxFee: -5).validationError(),
        'invalid_filter',
      );
    });

    test('boundary values 0 and equal fees are valid', () {
      expect(const AdvocateSearchFilter(minYears: 0).validationError(), null);
      expect(
        const AdvocateSearchFilter(minFee: 100, maxFee: 100).validationError(),
        null,
      );
      expect(const AdvocateSearchFilter().validationError(), null);
    });

    test('cacheKey is stable and order-independent', () {
      const a = AdvocateSearchFilter(
        type: 'bail',
        district: 'Dhaka',
        minYears: 5,
      );
      const b = AdvocateSearchFilter(
        minYears: 5,
        district: 'Dhaka',
        type: 'bail',
      );
      expect(a.cacheKey, b.cacheKey);
      expect(a.cacheKey, isNot(b.copyWith(clearType: true).cacheKey));
    });

    test('query string round-trip keeps presets only', () {
      const filter = AdvocateSearchFilter(
        type: 'bail',
        district: 'Dhaka',
        court: 'Dhaka CMM Court 1',
      );
      final restored = AdvocateSearchFilter.fromQueryParams(
        Uri(query: filter.toQueryString()).queryParameters,
      );
      expect(restored.type, 'bail');
      expect(restored.district, 'Dhaka');
      expect(restored.court, 'Dhaka CMM Court 1');
      expect(const AdvocateSearchFilter().toQueryString(), '');
    });
  });

  group('ClientCaseDraft boundary validation', () {
    test('unknown case type is rejected', () {
      const draft = ClientCaseDraft(caseType: 'divorce');
      expect(draft.validationError(), 'invalid_case_type');
    });

    test('case_number boundary: 80 ok, 81 rejected', () {
      final ok = ClientCaseDraft(caseType: 'bail', caseNumber: 'N' * 80);
      final bad = ClientCaseDraft(caseType: 'bail', caseNumber: 'N' * 81);
      expect(ok.validationError(), null);
      expect(bad.validationError(), 'case_number_too_long');
    });

    test('description boundary: 2000 ok, 2001 rejected', () {
      final ok = ClientCaseDraft(caseType: 'bail', description: 'd' * 2000);
      final bad = ClientCaseDraft(caseType: 'bail', description: 'd' * 2001);
      expect(ok.validationError(), null);
      expect(bad.validationError(), 'description_too_long');
    });

    test('blank strings trim to null in rpc params', () {
      const draft = ClientCaseDraft(
        caseType: 'bail',
        caseNumber: '   ',
        district: '',
      );
      final params = draft.toRpcParams();
      expect(params['p_case_number'], isNull);
      expect(params['p_case_type'], 'bail');
    });
  });

  group('PublicAdvocate', () {
    test('initials for multi-word, single-word and empty names', () {
      expect(
        const PublicAdvocate(id: 'a', fullName: 'Karim Rahman').initials,
        'KR',
      );
      expect(const PublicAdvocate(id: 'a', fullName: 'Nasrin').initials, 'NA');
      expect(const PublicAdvocate(id: 'a', fullName: '  ').initials, '?');
    });

    test('only verified state counts as verified', () {
      expect(const PublicAdvocate(id: 'a', fullName: 'X').isVerified, isTrue);
      expect(
        const PublicAdvocate(
          id: 'a',
          fullName: 'X',
          verification: 'pending',
        ).isVerified,
        isFalse,
      );
    });
  });

  group('DTO parsing', () {
    test('PublicAdvocateDto tolerates null optionals and string numerics', () {
      final dto = PublicAdvocateDto.fromJson({
        'id': 'adv-1',
        'full_name': 'Karim Rahman',
        'avatar_url': null,
        'specializations': ['bail'],
        'courts': null,
        'districts': ['Dhaka'],
        'languages': ['bn'],
        'years_practice': null,
        'fee_min_bdt': '5000.00',
        'fee_max_bdt': null,
        'verification': 'verified',
      });
      final entity = dto.toEntity();
      expect(entity.id, 'adv-1');
      expect(entity.courts, isEmpty);
      expect(entity.yearsPractice, isNull);
      expect(entity.feeMinBdt, 5000);
      expect(entity.feeMaxBdt, isNull);
    });

    test('AdvocateRequestDto reads embedded cases and missing blocks', () {
      final embedded = AdvocateRequestDto.fromJson({
        'id': 'r-1',
        'case_id': 'c-1',
        'client_id': 'cl-1',
        'advocate_id': 'a-1',
        'status': 'pending',
        'cases': {'case_number': 'GR-1/2026', 'case_type': 'bail'},
      });
      expect(embedded.toEntity().caseNumber, 'GR-1/2026');
      expect(embedded.toEntity().caseType, 'bail');

      final bare = AdvocateRequestDto.fromJson({
        'id': 'r-2',
        'case_id': 'c-2',
        'client_id': 'cl-1',
        'advocate_id': 'a-2',
        'status': 'rejected',
        'rejection_reason': 'busy',
      });
      final entity = bare.toEntity();
      expect(entity.status, AdvocateRequestStatus.rejected);
      expect(entity.caseNumber, isNull);
      expect(entity.allowsReRequest, isTrue);
    });

    test('ClientCaseDto keeps case_number null vs set', () {
      final without = ClientCaseDto.fromJson({
        'id': 'c-1',
        'case_type': 'family',
        'state': 'created',
      });
      final withNumber = ClientCaseDto.fromJson({
        'id': 'c-2',
        'case_number': 'GR-124/2026',
        'case_type': 'family',
        'state': 'created',
      });
      expect(without.toEntity().displayTitle, 'family');
      expect(withNumber.toEntity().displayTitle, 'GR-124/2026');
    });
  });

  group('Use cases with a fake repository', () {
    test(
      'SearchAdvocates rejects invalid filters before hitting the repo',
      () async {
        final repo = MockAdvocateDiscoveryRepository();
        await expectLater(
          SearchAdvocates(repo)(
            const AdvocateSearchFilter(minFee: 10, maxFee: 5),
          ),
          throwsA(isA<StateError>()),
        );
      },
    );

    test('SearchAdvocates delegates valid filters', () async {
      final repo = MockAdvocateDiscoveryRepository();
      final results = await SearchAdvocates(repo)(
        const AdvocateSearchFilter(district: 'Dhaka'),
      );
      expect(results, isNotEmpty);
      expect(results.every((a) => a.districts.contains('Dhaka')), isTrue);
    });

    test('CreateClientCase validates the draft', () async {
      final repo = MockAdvocateDiscoveryRepository();
      await expectLater(
        CreateClientCase(repo)(const ClientCaseDraft(caseType: 'divorce')),
        throwsA(isA<StateError>()),
      );
      final created = await CreateClientCase(repo)(
        const ClientCaseDraft(caseType: 'bail', caseNumber: 'GR-9/2026'),
      );
      expect(created.caseNumber, 'GR-9/2026');
    });

    test('SubmitAdvocateRequest routes existing vs new case', () async {
      final repo = MockAdvocateDiscoveryRepository();
      final existing = await SubmitAdvocateRequest(repo)(
        advocateId: 'mock-adv-1',
        caseId: 'mock-case-1',
        message: 'dawn',
      );
      expect(existing.caseId, 'mock-case-1');

      final withNew = await SubmitAdvocateRequest(repo)(
        advocateId: 'mock-adv-2',
        newCase: const ClientCaseDraft(caseType: 'family'),
      );
      expect(withNew.caseId, isNot('mock-case-1'));
    });

    test('SubmitAdvocateRequest rejects oversize messages', () async {
      final repo = MockAdvocateDiscoveryRepository();
      await expectLater(
        SubmitAdvocateRequest(repo)(
          advocateId: 'mock-adv-1',
          caseId: 'mock-case-1',
          message: 'm' * 1001,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test(
      'CancelAdvocateRequest delegates and mock enforces pending-only',
      () async {
        final repo = MockAdvocateDiscoveryRepository();
        final request = await SubmitAdvocateRequest(repo)(
          advocateId: 'mock-adv-1',
          caseId: 'mock-case-1',
        );
        final cancelled = await CancelAdvocateRequest(repo)(request.id);
        expect(cancelled.isCancelled, isTrue);
        await expectLater(
          CancelAdvocateRequest(repo)(request.id),
          throwsA(isA<StateError>()),
        );
      },
    );
  });

  group('Hive cache account isolation', () {
    test('Account A search cache is invisible to Account B', () async {
      final cache = AdvocateDiscoveryCache();
      const advocate = PublicAdvocate(id: 'a-1', fullName: 'Karim');
      await cache.saveSearch('userA', 'key1', [advocate]);

      final forA = cache.readSearch('userA', 'key1');
      final forB = cache.readSearch('userB', 'key1');
      expect(forA, isNotNull);
      expect(forA!.advocates.single.id, 'a-1');
      expect(forB, isNull);
    });

    test('Account A request cache is invisible to Account B', () async {
      final cache = AdvocateDiscoveryCache();
      final request = AdvocateRequest(
        id: 'r-1',
        caseId: 'c-1',
        clientId: 'userA',
        advocateId: 'a-1',
      );
      await cache.saveRequests('userA', [request]);

      expect(cache.readRequests('userA'), isNotNull);
      expect(cache.readRequests('userB'), isNull);
    });

    test('different filters key different cache entries', () async {
      final cache = AdvocateDiscoveryCache();
      await cache.saveSearch('userA', 'filterA', const []);
      expect(cache.readSearch('userA', 'filterB'), isNull);
    });
  });

  test('repository provider token is unbound by default', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    Object? caught;
    try {
      container.read(advocateDiscoveryRepositoryProvider);
    } catch (e) {
      caught = e;
    }
    // Riverpod surfaces the unbound-token failure as an error-state
    // ProviderException wrapping the StateError thrown by the token.
    expect(caught, isNotNull);
    expect(caught.toString(), contains('error state'));
  });
}
