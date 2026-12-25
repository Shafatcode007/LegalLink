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
            'id,case_number,case_type,court,district,state,'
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
          .order('updated_at', ascending: false)
          .order('id')
          .order('hearing_date', referencedTable: 'hearings', ascending: false)
          .order('created_at', referencedTable: 'hearings', ascending: false)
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
  Future<List<WorkCase>> cases(String owner) async => const [
    WorkCase(
      id: 'CASE-2026-DHAKA-001',
      number: 'GR-2026-0412',
      court: 'Dhaka CMM Court 1',
      type: 'bail',
    ),
  ];
}
