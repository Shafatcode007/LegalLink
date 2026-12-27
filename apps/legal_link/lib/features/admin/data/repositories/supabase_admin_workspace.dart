import 'package:legal_link/core/ordered_query.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/admin_workspace.dart';

class SupabaseAdminWorkspace implements AdminWorkspace {
  SupabaseAdminWorkspace(this.client);
  final SupabaseClient client;
  static const timeout = Duration(seconds: 15);

  @override
  Future<List<DirectoryMember>> directory({
    required bool advocates,
    required String search,
    required String? verification,
    required int page,
  }) async {
    final relation = verification == null
        ? 'advocates(verification)'
        : 'advocates!inner(verification)';
    var query = client
        .from('profiles')
        .select(advocates ? 'id,full_name,$relation' : 'id,full_name')
        .eq('role', advocates ? 'advocate' : 'client');
    if (verification != null) {
      query = query.eq('advocates.verification', verification);
    }
    if (search.isNotEmpty) {
      final term = search.replaceAll(RegExp(r'[%_*\\]'), ' ');
      query = query.ilike('full_name', '%$term%');
    }
    final offset = page * AdminWorkspace.pageSize;
    final rows = await query
        .orderBy('full_name.asc,id.desc')
        .range(offset, offset + AdminWorkspace.pageSize - 1)
        .timeout(timeout);
    return rows
        .map(
          (row) => DirectoryMember(
            row['id'] as String,
            row['full_name'] as String? ?? '',
            (row['advocates'] as Map<String, dynamic>?)?['verification']
                as String?,
          ),
        )
        .toList();
  }

  @override
  Future<List<AdminCase>> cases(int page) async {
    final offset = page * AdminWorkspace.pageSize;
    final rows = await client
        .from('cases')
        .select(
          'id,case_number,case_type,court,state,updated_at,advocate_id,'
          'client:profiles!cases_client_id_fkey(full_name),'
          'advocate:profiles!cases_advocate_id_fkey(full_name),'
          'hearings(next_hearing_date)',
        )
        .inFilter('state', ['created', 'active'])
        .order('hearing_date', referencedTable: 'hearings', ascending: false)
        .order('created_at', referencedTable: 'hearings', ascending: false)
        .limit(1, referencedTable: 'hearings')
        .order('updated_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + AdminWorkspace.pageSize - 1)
        .timeout(timeout);
    return rows
        .map(
          (row) => (
            id: row['id'] as String,
            number: row['case_number'] as String?,
            type: row['case_type'] as String,
            court: row['court'] as String?,
            state: AdminCaseState.values.byName(row['state'] as String),
            updatedAt: DateTime.parse(row['updated_at'] as String),
            client: _profileName(row['client']),
            advocate: _profileName(row['advocate']),
            nextHearing: _nextHearing(row['hearings'] as List),
            assigned: row['advocate_id'] != null,
          ),
        )
        .toList();
  }

  DateTime? _nextHearing(List<dynamic> hearings) {
    final date = hearings.firstOrNull?['next_hearing_date'] as String?;
    return date == null ? null : DateTime.tryParse(date);
  }

  String? _profileName(Object? profile) =>
      (profile as Map<String, dynamic>?)?['full_name'] as String?;

  @override
  Future<void> archiveCase(String id) async {
    await client
        .rpc('admin_archive_case', params: {'p_case_id': id})
        .timeout(timeout);
  }

  @override
  Future<void> deactivateAccount(String id) async {
    await client.functions
        .invoke('admin-deactivate-account', body: {'profileId': id})
        .timeout(const Duration(seconds: 30));
  }

  @override
  Future<DirectoryProfile?> directoryProfile(String profileId) async {
    final row = await client
        .rpc('admin_directory_profile', params: {'p_profile_id': profileId})
        .maybeSingle()
        .timeout(timeout);
    if (row == null) return null;
    final removal = await client
        .from('admin_account_deactivations')
        .select('completed_at')
        .eq('profile_id', profileId)
        .maybeSingle()
        .timeout(timeout);
    return (
      phone: row['phone'] as String?,
      email: row['email'] as String?,
      language: row['language'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      deactivated: removal?['completed_at'] != null,
    );
  }

  @override
  Future<AdvocateContact?> advocateContact(String advocateId) async {
    final row = await client
        .rpc('admin_advocate_contact', params: {'p_advocate_id': advocateId})
        .maybeSingle()
        .timeout(timeout);
    if (row == null) return null;
    return AdvocateContact(
      phone: row['phone'] as String?,
      email: row['email'] as String?,
    );
  }

  @override
  Future<int> pendingCount() => client
      .from('advocates')
      .count(CountOption.exact)
      .eq('verification', 'pending')
      .timeout(timeout);

  @override
  Future<int> audienceCount(NoticeAudience audience) => client
      .from('profiles')
      .count(CountOption.exact)
      .eq('role', audience == NoticeAudience.clients ? 'client' : 'advocate')
      .timeout(timeout);

  @override
  Future<int> send(NoticeDraft draft) async {
    try {
      return await client
              .rpc(
                'send_admin_notice',
                params: {
                  'p_request_id': draft.id,
                  'p_audience': draft.audience.name,
                  'p_recipient': draft.recipientId,
                  'p_title': draft.title,
                  'p_body': draft.body,
                  'p_expected_count': draft.expectedCount,
                },
              )
              .timeout(timeout)
          as int;
    } on PostgrestException catch (error) {
      if (error.message == 'notice_audience_changed') {
        throw const NoticeAudienceChanged();
      }
      rethrow;
    }
  }

  @override
  Future<List<WorkspaceNotice>> notices({
    required bool sent,
    required int page,
  }) async {
    const columns = 'title,body,audience,created_at';
    var query = client
        .from('admin_notices')
        .select(sent ? '$columns,admin_notice_recipients(count)' : columns);
    if (!sent) {
      // Recipient access is enforced by database row-level security.
      query = query.neq('author_id', client.auth.currentUser!.id);
    }
    final offset = page * AdminWorkspace.pageSize;
    final rows = await query
        .orderBy('created_at.desc,id.desc')
        .range(offset, offset + AdminWorkspace.pageSize - 1)
        .timeout(timeout);
    return rows
        .map(
          (row) => WorkspaceNotice(
            row['title'] as String,
            row['body'] as String,
            NoticeAudience.values.byName(row['audience'] as String),
            DateTime.parse(row['created_at'] as String),
            (row['admin_notice_recipients'] as List?)?.firstOrNull?['count']
                    as int? ??
                0,
          ),
        )
        .toList();
  }
}
