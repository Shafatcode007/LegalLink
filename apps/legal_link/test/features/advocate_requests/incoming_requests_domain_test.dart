import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_request.dart';
import 'package:legal_link/features/advocate_requests/data/models/incoming_request_dto.dart';
import 'package:legal_link/features/advocate_requests/data/repositories/mock_advocate_requests_repository.dart';
import 'package:legal_link/features/advocate_requests/data/sources/incoming_requests_cache.dart';
import 'package:legal_link/features/advocate_requests/presentation/providers/advocate_requests_providers.dart';

Map<String, dynamic> _row({
  String id = 'r-1',
  String? caseNumber = 'GR-1/2026',
  String? caseDescription = 'বিবরণ',
  String? clientName = 'ক্লায়েন্ট ক',
  String status = 'pending',
  String? rejectionReason,
}) => {
  'id': id,
  'case_id': 'c-1',
  'client_id': 'cl-1',
  'advocate_id': 'a-1',
  'case_number': caseNumber,
  'case_type': 'bail',
  'district': 'Dhaka',
  'court': 'Dhaka CMM Court 1',
  'case_description': caseDescription,
  'client_name': clientName,
  'message': 'বার্তা',
  'status': status,
  'rejection_reason': rejectionReason,
  'created_at': '2026-12-25T03:00:00Z',
  'responded_at': null,
  'updated_at': '2026-12-25T03:00:00Z',
};

void main() {
  group('IncomingRequestDto parsing', () {
    test('maps every preview column onto the entity', () {
      final entity = IncomingRequestDto.fromJson(_row()).toEntity();
      expect(entity.id, 'r-1');
      expect(entity.caseId, 'c-1');
      expect(entity.clientId, 'cl-1');
      expect(entity.advocateId, 'a-1');
      expect(entity.caseNumber, 'GR-1/2026');
      expect(entity.caseType, 'bail');
      expect(entity.caseDistrict, 'Dhaka');
      expect(entity.caseCourt, 'Dhaka CMM Court 1');
      expect(entity.caseDescription, 'বিবরণ');
      expect(entity.clientName, 'ক্লায়েন্ট ক');
      expect(entity.message, 'বার্তা');
      expect(entity.status, AdvocateRequestStatus.pending);
      expect(entity.createdAt?.year, 2026);
      expect(entity.updatedAt?.hour, 3);
    });

    test('null optional columns stay null (no case number yet)', () {
      final entity = IncomingRequestDto.fromJson(
        _row(caseNumber: null, caseDescription: null, clientName: null),
      ).toEntity();
      expect(entity.caseNumber, isNull);
      expect(entity.caseDescription, isNull);
      expect(entity.clientName, isNull);
      expect(entity.caseType, 'bail');
    });

    test('lost-race redaction passes through as nulls', () {
      final entity = IncomingRequestDto.fromJson(
        _row(
          caseNumber: null,
          caseDescription: null,
          status: 'cancelled',
          rejectionReason: 'case_assigned_to_another_advocate',
        ),
      ).toEntity();
      expect(entity.status, AdvocateRequestStatus.cancelled);
      expect(entity.caseNumber, isNull);
      expect(entity.caseDescription, isNull);
      expect(entity.isCancelled, isTrue);
    });
  });

  group('incomingFailureMessage mapping', () {
    test('machine codes become calm Bangla messages', () {
      expect(
        incomingFailureMessage(StateError('not_verified_advocate')),
        contains('যাচাইকৃত'),
      );
      expect(
        incomingFailureMessage(StateError('request_not_pending')),
        contains('অপেক্ষমাণ নেই'),
      );
      expect(
        incomingFailureMessage(StateError('case_already_assigned')),
        contains('ইতিমধ্যে অন্য একজন'),
      );
      expect(
        incomingFailureMessage(StateError('rls_denied')),
        contains('অনুমতি নেই'),
      );
      expect(
        incomingFailureMessage(StateError('network_offline')),
        contains('ইন্টারনেট সংযোগ নেই'),
      );
    });

    test('already-localized messages and unknown payloads fall through', () {
      const bangla = 'এই আইনজীবী যাচাইকৃত নন।';
      expect(incomingFailureMessage(StateError(bangla)), bangla);
      expect(incomingFailureMessage(StateError('some_code')), 'some_code');
    });
  });

  group('Account-scoped Hive cache isolation', () {
    test('Advocate A cached inbox is invisible to Advocate B', () async {
      final cache = IncomingRequestsCache();
      final request = IncomingRequestDto.fromJson(_row()).toEntity();
      await cache.save('advA', 'pending', [request]);

      expect(cache.read('advA', 'pending'), isNotNull);
      expect(cache.read('advB', 'pending'), isNull);
      // Status tag scoping: a pending save never feeds another tab.
      expect(cache.read('advA', 'accepted'), isNull);
    });

    test('cache round-trip keeps preview fields and timestamps', () async {
      final cache = IncomingRequestsCache();
      final request = IncomingRequestDto.fromJson(_row()).toEntity();
      final cachedAt = DateTime.now().toUtc();
      await cache.save('advA', 'all', [request], cachedAt: cachedAt);

      final read = cache.read('advA', 'all')!;
      expect(read.cachedAt, cachedAt);
      final restored = read.requests.single;
      expect(restored.caseNumber, 'GR-1/2026');
      expect(restored.clientName, 'ক্লায়েন্ট ক');
      expect(restored.status, AdvocateRequestStatus.pending);
    });
  });

  group('Mock repository server-rule parity', () {
    test('reject records trimmed reason; blank becomes null', () async {
      final repo = MockAdvocateRequestsRepository();
      final pending = repo.requests.firstWhere((r) => r.isPending);
      await repo.rejectIncoming(pending.id, reason: '  ব্যস্ত  ');
      expect(repo.rejectedReasons[pending.id], 'ব্যস্ত');

      final other = repo.requests.firstWhere((r) => r.isPending);
      await repo.rejectIncoming(other.id, reason: '   ');
      expect(repo.rejectedReasons[other.id], isNull);
    });

    test(
      'oversize reason and non-pending transitions raise machine codes',
      () async {
        final repo = MockAdvocateRequestsRepository();
        final pending = repo.requests.firstWhere((r) => r.isPending);
        await expectLater(
          repo.rejectIncoming(pending.id, reason: 'r' * 501),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'reason_too_long',
            ),
          ),
        );
        await repo.acceptIncoming(pending.id);
        await expectLater(
          repo.acceptIncoming(pending.id),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'request_not_pending',
            ),
          ),
        );
      },
    );

    test('failWith injects machine-code failures for accept/reject', () async {
      final repo = MockAdvocateRequestsRepository(failWith: 'rls_denied');
      final pending = repo.requests.firstWhere((r) => r.isPending);
      await expectLater(
        repo.acceptIncoming(pending.id),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        repo.rejectIncoming(pending.id),
        throwsA(isA<StateError>()),
      );
    });

    test('listIncoming honors status filter and cache simulation', () async {
      final live = MockAdvocateRequestsRepository();
      final pendingOnly = await live.listIncoming(
        status: AdvocateRequestStatus.pending,
      );
      expect(pendingOnly.fromCache, isFalse);
      expect(pendingOnly.requests.every((r) => r.isPending), isTrue);

      final offline = MockAdvocateRequestsRepository(serveFromCache: true);
      final result = await offline.listIncoming();
      expect(result.fromCache, isTrue);
      expect(result.cachedAt, isNotNull);
    });

    test('watchIncoming emits current state then live updates', () async {
      final repo = MockAdvocateRequestsRepository();
      final emissions = <int>[];
      final sub = repo.watchIncoming().listen((list) {
        emissions.add(list.length);
      });
      await Future<void>.delayed(Duration.zero);
      final initial = emissions.length;
      await repo.acceptIncoming(
        repo.requests.firstWhere((r) => r.isPending).id,
      );
      await Future<void>.delayed(Duration.zero);
      expect(emissions.length, greaterThan(initial));
      await sub.cancel();
      await repo.dispose();
    });
  });
}
