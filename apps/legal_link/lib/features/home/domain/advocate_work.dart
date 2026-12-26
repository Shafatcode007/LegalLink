import 'package:riverpod/riverpod.dart';

class WorkCase {
  const WorkCase({
    required this.id,
    required this.number,
    required this.court,
    required this.type,
    this.clientName,
    this.nextDate,
    this.reviews = 0,
    this.outstanding = 0,
    this.closed = false,
  });
  final String id, number, court, type;
  final String? clientName, nextDate;
  final int reviews, outstanding;
  final bool closed;
  bool get today => !closed && nextDate == dhakaDate(DateTime.now());
}

String dhakaDate(DateTime time) => time
    .toUtc()
    .add(const Duration(hours: 6))
    .toIso8601String()
    .substring(0, 10);

abstract interface class AdvocateWork {
  Future<List<WorkCase>> cases(String owner);
  Future<int> alerts(String owner);
}

final advocateWorkProvider = Provider<AdvocateWork>(
  (ref) => throw StateError('Missing AdvocateWork binding'),
);
final workCasesProvider = FutureProvider.autoDispose
    .family<List<WorkCase>, String>(
      (ref, id) => ref.watch(advocateWorkProvider).cases(id),
      retry: (_, _) => null,
    );
final workAlertsProvider = FutureProvider.autoDispose.family<int, String>(
  (ref, id) => ref.watch(advocateWorkProvider).alerts(id),
  retry: (_, _) => null,
);

/// Reloads the dashboard's assigned cases (and the counts derived from them)
/// and its open-SOS count. Call after an advocate gains a case.
///
/// The incoming-requests badge is left to its own Realtime stream, and the
/// SOS inbox to its notifier, which holds the "Case Created" state.
void refreshAdvocateWork(Ref ref) {
  ref.invalidate(workCasesProvider);
  ref.invalidate(workAlertsProvider);
}
