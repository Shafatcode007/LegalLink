import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/case_file_delivery.dart';
import '../../domain/entities/case_advocate_management.dart';
import '../../domain/entities/case_export.dart';
import '../../domain/repositories/case_repository.dart';
import '../../domain/use_cases/case_advocate_management_use_cases.dart';

/// Platform export delivery. The concrete io/web implementation is bound
/// in lib/app/di.dart (the composition root) — presentation must not
/// import data/ (TRD §8.1). Override in tests to avoid platform channels.
final caseFileDeliveryProvider = Provider<CaseFileDelivery>(
  (ref) => throw UnimplementedError(
    'caseFileDeliveryProvider must be overridden in lib/app/di.dart',
  ),
);

/// Use-case bindings for the Remove / Change Lawyer + export features.
final getCaseAdvocateFeeStatusProvider = Provider<GetCaseAdvocateFeeStatus>(
  (ref) => GetCaseAdvocateFeeStatus(ref.watch(caseRepositoryProvider)),
);

final removeCaseAdvocateProvider = Provider<RemoveCaseAdvocate>(
  (ref) => RemoveCaseAdvocate(ref.watch(caseRepositoryProvider)),
);

final listCaseAdvocateHistoryProvider = Provider<ListCaseAdvocateHistory>(
  (ref) => ListCaseAdvocateHistory(ref.watch(caseRepositoryProvider)),
);

final getCaseExportBundleProvider = Provider<GetCaseExportBundle>(
  (ref) => GetCaseExportBundle(ref.watch(caseRepositoryProvider)),
);

final recordCaseExportProvider = Provider<RecordCaseExport>(
  (ref) => RecordCaseExport(ref.watch(caseRepositoryProvider)),
);

/// Fee-clearance snapshot keyed by caseId. `autoDispose` on purpose:
/// billing status must NEVER be served from a stale cache — every gate
/// open re-runs the live RPC (same rationale as caseLookupProvider in
/// advocate_discovery_providers.dart, PR #81 invalidation lesson).
final caseFeeStatusProvider = FutureProvider.autoDispose
    .family<CaseAdvocateFeeStatus, String>((ref, caseId) async {
      return ref.watch(getCaseAdvocateFeeStatusProvider)(caseId);
    });

/// Handover history strip data keyed by caseId (autoDispose: history is
/// read per screen open, never cached across cases/sessions).
final caseAdvocateHistoryProvider = FutureProvider.autoDispose
    .family<List<CaseAdvocateHistoryEntry>, String>((ref, caseId) async {
      return ref.watch(listCaseAdvocateHistoryProvider)(caseId);
    });

/// Dossier bundle for the export sheet (autoDispose: fetched per sheet
/// open; re-fetched after a removal so the fee badge stays truthful).
final caseExportBundleProvider = FutureProvider.autoDispose
    .family<CaseExportBundle, String>((ref, caseId) async {
      return ref.watch(getCaseExportBundleProvider)(caseId);
    });
