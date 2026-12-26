import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/advocate_work.dart';

class SupabaseAdvocateWork implements AdvocateWork {
  SupabaseAdvocateWork(this.client);
  final SupabaseClient client;

  void _checkOwner(String id) {
    if (client.auth.currentUser?.id != id) throw StateError('Session changed');
  }

  @override
  Future<int> alerts(String owner) async {
    _checkOwner(owner);
    return client
        .from('sos_requests')
        .count(CountOption.exact)
        .eq('status', 'open')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .timeout(const Duration(seconds: 12));
  }

  @override
  Future<List<WorkCase>> cases(String owner) async {
    _checkOwner(owner);
    final result = <WorkCase>[];
    const size = 100;
    while (true) {
      final rows = await client
          .from('cases')
          .select(
            'id,case_number,assigned_client_name,case_type,court,district,state,'
            'hearings(next_hearing_date),checklist_items(count),invoices(count)',
          )
          .eq('advocate_id', owner)
          .eq('hearings.is_amended', false)
          .inFilter('checklist_items.status', [
            'suggested_pending_advocate',
            'needs_review',
            'uploaded',
          ])
          .inFilter('invoices.state', ['sent', 'partially_paid', 'overdue'])
          // Not .order(): it always appends `.nullslast`, which PostgREST 17.2
          // renders as invalid SQL ("NULLS LASTLIMIT", 42601) before a limit.
          // Every column here is NOT NULL, so the suffix is not needed.
          .filter('order', 'updated_at', 'desc,id.desc')
          .filter('hearings.order', 'hearing_date', 'desc,created_at.desc')
          .limit(1, referencedTable: 'hearings')
          .range(result.length, result.length + size - 1)
          .timeout(const Duration(seconds: 12));
      result.addAll(rows.map(_case));
      if (rows.length < size) return result;
    }
  }

  WorkCase _case(Map<String, dynamic> row) {
    int count(String key) =>
        (row[key] as List).firstOrNull?['count'] as int? ?? 0;
    return WorkCase(
      id: row['id'],
      number: row['case_number'] ?? '',
      clientName: row['assigned_client_name'] as String?,
      type: row['case_type'],
      court: [
        row['court'],
        row['district'],
      ].whereType<String>().where((s) => s.isNotEmpty).join(', '),
      closed: const {'closed', 'archived'}.contains(row['state']),
      nextDate: (row['hearings'] as List).firstOrNull?['next_hearing_date'],
      reviews: count('checklist_items'),
      outstanding: count('invoices'),
    );
  }
}

class DemoAdvocateWork implements AdvocateWork {
  @override
  Future<int> alerts(String owner) async => 0;
  @override
  Future<List<WorkCase>> cases(String owner) async => const [];
}
