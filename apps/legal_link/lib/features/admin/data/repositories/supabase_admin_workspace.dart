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
  Future<DirectoryProfile?> directoryProfile(String profileId) async {
    final row = await client
        .rpc('admin_directory_profile', params: {'p_profile_id': profileId})
        .maybeSingle()
        .timeout(timeout);
    if (row == null) return null;
    return (
      phone: row['phone'] as String?,
      email: row['email'] as String?,
      language: row['language'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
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
