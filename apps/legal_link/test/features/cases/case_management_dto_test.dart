import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/cases/data/models/case_advocate_management_dto.dart';
import 'package:legal_link/features/cases/data/models/case_export_dto.dart';
import 'package:legal_link/features/cases/data/repositories/stub_case_repository.dart';
import 'package:legal_link/features/cases/domain/entities/case_advocate_management.dart';
import 'package:legal_link/features/cases/domain/entities/case_detail.dart';

/// DTO mapping + StubCaseRepository parity across the three fee scenarios
/// (all_paid / no_invoices_issued / unpaid_fees) required by the
/// Remove/Change Lawyer contract.
void main() {
  group('CaseAdvocateManagementDto', () {
    test('fee status JSON maps every whitelist field', () {
      final status = CaseAdvocateManagementDto.feeStatusFromJson({
        'case_id': 'c1',
        'has_advocate': true,
        'advocate_id': 'a1',
        'advocate_display_name': 'এডভোকেট রহমান',
        'paid_invoice_count': 2,
        'paid_total': 2300,
        'unpaid_invoice_count': 0,
        'unpaid_total': 0,
        'currency': 'BDT',
        'fee_status': 'all_paid',
        'can_remove': true,
        'blocking_reason': null,
      });
      expect(status.caseId, 'c1');
      expect(status.hasAdvocate, isTrue);
      expect(status.advocateDisplayName, 'এডভোকেট রহমান');
      expect(status.paidInvoiceCount, 2);
      expect(status.paidTotal, 2300);
      expect(status.feeStatus, CaseFeeStatus.allPaid);
      expect(status.canRemove, isTrue);
      expect(status.blockingReason, isNull);

      final roundTrip = CaseAdvocateManagementDto.feeStatusToJson(status);
      expect(roundTrip['fee_status'], 'all_paid');
      expect(roundTrip['can_remove'], isTrue);
      expect(roundTrip['currency'], 'BDT');
    });

    test('string-typed numerics from PostgREST coerce safely', () {
      final status = CaseAdvocateManagementDto.feeStatusFromJson({
        'case_id': 'c1',
        'has_advocate': true,
        'paid_invoice_count': '3',
        'paid_total': '150.5',
        'unpaid_invoice_count': '1',
        'unpaid_total': '99.25',
        'fee_status': 'unpaid_fees',
        'can_remove': false,
        'blocking_reason': 'unpaid_advocate_fees',
      });
      expect(status.paidInvoiceCount, 3);
      expect(status.paidTotal, 150.5);
      expect(status.unpaidTotal, 99.25);
      expect(status.feeStatus, CaseFeeStatus.unpaidFees);
      expect(status.canRemove, isFalse);
      expect(status.blockingReason, 'unpaid_advocate_fees');
    });

    test('draft_invoice_count + case_not_open blocking_reason map cleanly', () {
      final status = CaseAdvocateManagementDto.feeStatusFromJson({
        'case_id': 'c1',
        'has_advocate': true,
        'paid_invoice_count': 1,
        'paid_total': 1150,
        'unpaid_invoice_count': 0,
        'unpaid_total': 0,
        'draft_invoice_count': 2,
        'currency': 'BDT',
        'fee_status': 'all_paid',
        'can_remove': false,
        'blocking_reason': 'case_not_open',
      });
      expect(status.draftInvoiceCount, 2);
      expect(status.blockingReason, 'case_not_open');
      expect(status.canRemove, isFalse);
      expect(status.feeStatus, CaseFeeStatus.allPaid);

      final roundTrip = CaseAdvocateManagementDto.feeStatusToJson(status);
      expect(roundTrip['draft_invoice_count'], 2);
      expect(roundTrip['blocking_reason'], 'case_not_open');
    });

    test(
      'draft_invoice_count defaults to 0 when the additive key is absent',
      () {
        final status = CaseAdvocateManagementDto.feeStatusFromJson({
          'case_id': 'c1',
          'has_advocate': false,
          'fee_status': 'no_advocate',
        });
        expect(status.draftInvoiceCount, 0);
      },
    );

    test('unknown fee_status degrades to no_advocate', () {
      final status = CaseAdvocateManagementDto.feeStatusFromJson({
        'case_id': 'c1',
        'fee_status': 'bogus',
      });
      expect(status.feeStatus, CaseFeeStatus.noAdvocate);
      expect(status.canRemove, isFalse);
    });

    test('history + removal JSON round-trip', () {
      final history = CaseAdvocateManagementDto.historyFromJson({
        'case_id': 'c1',
        'action': 'change_initiated',
        'fee_status': 'no_invoices_issued',
        'paid_invoice_count': 0,
        'paid_total': 0,
        'currency': 'BDT',
        'created_at': '2026-12-25T10:00:00.000Z',
      });
      expect(history.action, CaseAdvocateAction.changeInitiated);
      expect(history.feeStatus, CaseFeeStatus.noInvoicesIssued);
      expect(history.createdAt, DateTime.utc(2026, 12, 25, 10));

      final removal = CaseAdvocateManagementDto.removalFromJson({
        'case_id': 'c1',
        'previous_advocate_id': 'a1',
        'new_state': 'created',
        'fee_status': 'all_paid',
        'paid_invoice_count': 1,
        'paid_total': 2300,
        'currency': 'BDT',
        'removed_at': '2026-12-25T11:00:00.000Z',
      });
      expect(removal.newState, 'created');
      expect(removal.feeStatus, CaseFeeStatus.allPaid);
      expect(removal.removedAt, DateTime.utc(2026, 12, 25, 11));
    });
  });

  group('CaseExportDto', () {
    test('maps the full bundle whitelist and ignores unknown keys', () {
      final bundle = CaseExportDto.fromJson({
        'case': {
          'id': 'c1',
          'case_number': 'GR 124/2026',
          'case_number_normalized': 'GR 124/2026',
          'case_type': 'criminal',
          'state': 'active',
          'district': 'Dhaka',
          'court': 'Dhaka CMM Court 1',
          'description': 'যুক্তাক্ষর বিবরণ',
          'created_at': '2026-11-01T00:00:00.000Z',
          'updated_at': '2026-12-01T00:00:00.000Z',
          'public_record_id': null,
          'secret_column': 'must-not-map',
        },
        'advocate_status': {
          'current_advocate_name': 'এডভোকেট রহমান',
          'history': [
            {
              'created_at': '2026-12-20T00:00:00.000Z',
              'action': 'removed',
              'fee_status': 'all_paid',
              'paid_invoice_count': 1,
              'paid_total': 1150,
              'currency': 'BDT',
            },
          ],
        },
        'hearings': [
          {
            'hearing_date': '2026-12-01',
            'court': 'Dhaka CMM Court 1',
            'outcome_notes': 'শুনানি',
            'next_hearing_date': '2026-12-15',
          },
        ],
        'documents': [
          {
            'doc_type': 'fir',
            'mime_type': 'application/pdf',
            'size_bytes': 2048,
            'status': 'uploaded',
            'created_at': '2026-11-05T00:00:00.000Z',
          },
        ],
        'invoices_summary': {
          'paid_count': 1,
          'paid_total': 1150,
          'unpaid_count': 0,
          'unpaid_total': 0,
          'currency': 'BDT',
          'fee_clearance_status': 'all_paid',
        },
        'applicable_statutes': [
          {
            'act_id': 24,
            'title': 'The Code of Criminal Procedure, 1898',
            'year': 1898,
            'source_url': 'https://bdlaws.minlaw.gov.bd/act-print-24.html',
          },
        ],
        'generated_at': '2026-12-25T09:00:00.000Z',
        'app_attribution': 'LegalLink',
      });

      expect(bundle.caseId, 'c1');
      expect(bundle.description, 'যুক্তাক্ষর বিবরণ');
      expect(bundle.advocateName, 'এডভোকেট রহমান');
      expect(bundle.advocateHistory.single.paidTotal, 1150);
      expect(
        bundle.hearings.single.nextHearingDate,
        DateTime.utc(2026, 12, 15),
      );
      expect(bundle.documents.single.sizeBytes, 2048);
      expect(bundle.invoicesSummary.feeClearanceStatus, 'all_paid');
      expect(bundle.statutes.single.actId, 24);
      expect(bundle.appAttribution, 'LegalLink');

      final roundTrip = CaseExportDto.toJson(bundle);
      expect(roundTrip['case'], isA<Map>());
      expect((roundTrip['case'] as Map)['description'], 'যুক্তাক্ষর বিবরণ');
    });

    test('empty/missing blocks degrade to safe defaults', () {
      final bundle = CaseExportDto.fromJson({
        'case': {'id': 'c1'},
      });
      expect(bundle.hearings, isEmpty);
      expect(bundle.documents, isEmpty);
      expect(bundle.statutes, isEmpty);
      expect(bundle.invoicesSummary.feeClearanceStatus, 'no_advocate');
    });
  });

  group('StubCaseRepository fee-scenario parity', () {
    const caseId = '33333333-3333-3333-3333-333333333301';

    CaseDetail ownedCase(String id) => CaseDetail(
      id: id,
      clientId: 'test-user',
      caseNumber: 'GR-1/2026',
      caseType: 'bail',
      advocateId: 'adv-1',
      advocateName: 'এডভোকেট রহমান',
      state: CaseLifecycleState.active,
    );

    test(
      'all_paid: can_remove=true, removal clears advocate + writes history',
      () async {
        final repo = StubCaseRepository(
          initialCases: {caseId: ownedCase(caseId)},
          feeStatuses: {
            caseId: const CaseAdvocateFeeStatus(
              caseId: caseId,
              hasAdvocate: true,
              advocateId: 'adv-1',
              advocateDisplayName: 'এডভোকেট রহমান',
              paidInvoiceCount: 1,
              paidTotal: 1150,
              feeStatus: CaseFeeStatus.allPaid,
              canRemove: true,
            ),
          },
        );

        final fee = await repo.getCaseAdvocateFeeStatus(caseId);
        expect(fee.canRemove, isTrue);

        final result = await repo.removeCaseAdvocate(
          caseId,
          reason: 'পরিবর্তন',
          intent: 'change_initiated',
        );
        expect(result.previousAdvocateId, 'adv-1');
        expect(result.feeStatus, CaseFeeStatus.allPaid);
        expect(result.newState, 'created');

        final updated = await repo.getCaseDetail(caseId, clientReadOnly: true);
        expect(updated.caseDetail.advocateId, isNull);
        expect(updated.caseDetail.state, CaseLifecycleState.created);

        final history = await repo.listCaseAdvocateHistory(caseId);
        expect(history.single.action, CaseAdvocateAction.changeInitiated);
        expect(history.single.feeStatus, CaseFeeStatus.allPaid);

        // Post-removal fee status flips to no_advocate.
        final after = await repo.getCaseAdvocateFeeStatus(caseId);
        expect(after.hasAdvocate, isFalse);
        expect(after.feeStatus, CaseFeeStatus.noAdvocate);
      },
    );

    test(
      'no_invoices_issued: removal succeeds with zero paid invoices',
      () async {
        final repo = StubCaseRepository(
          initialCases: {caseId: ownedCase(caseId)},
          feeStatuses: {
            caseId: const CaseAdvocateFeeStatus(
              caseId: caseId,
              hasAdvocate: true,
              advocateId: 'adv-1',
              feeStatus: CaseFeeStatus.noInvoicesIssued,
              canRemove: true,
            ),
          },
        );
        final result = await repo.removeCaseAdvocate(caseId);
        expect(result.feeStatus, CaseFeeStatus.noInvoicesIssued);
        expect(result.paidInvoiceCount, 0);
      },
    );

    test('unpaid_fees: removal is blocked', () async {
      final repo = StubCaseRepository(
        initialCases: {caseId: ownedCase(caseId)},
        feeStatuses: {
          caseId: const CaseAdvocateFeeStatus(
            caseId: caseId,
            hasAdvocate: true,
            advocateId: 'adv-1',
            unpaidInvoiceCount: 2,
            unpaidTotal: 2300,
            feeStatus: CaseFeeStatus.unpaidFees,
            canRemove: false,
            blockingReason: 'unpaid_advocate_fees',
          ),
        },
      );
      expect(
        () => repo.removeCaseAdvocate(caseId),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'unpaid_advocate_fees',
          ),
        ),
      );
    });

    test('no advocate: removal raises no_advocate_assigned', () async {
      final repo = StubCaseRepository(
        initialCases: {
          caseId: CaseDetail(
            id: caseId,
            clientId: 'test-user',
            caseType: 'bail',
          ),
        },
      );
      expect(
        () => repo.removeCaseAdvocate(caseId),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'no_advocate_assigned',
          ),
        ),
      );
    });

    test('export bundle + record export work off the stub store', () async {
      final repo = StubCaseRepository(
        initialCases: {caseId: ownedCase(caseId)},
      );
      final bundle = await repo.getCaseExportBundle(caseId);
      expect(bundle.caseId, caseId);
      expect(bundle.caseNumber, 'GR-1/2026');
      expect(bundle.invoicesSummary.feeClearanceStatus, 'all_paid');
      final logId = await repo.recordCaseExport(
        caseId,
        format: 'html',
        sections: ['fee_clearance'],
      );
      expect(logId, contains(caseId));
    });
  });
}
