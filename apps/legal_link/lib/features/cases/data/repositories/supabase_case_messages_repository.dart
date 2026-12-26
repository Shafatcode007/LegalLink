import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/ordered_query.dart';
import '../../domain/case_messages.dart';

class SupabaseCaseMessagesRepository implements CaseMessagesRepository {
  SupabaseCaseMessagesRepository(this._client);

  final SupabaseClient _client;
  static const _timeout = Duration(seconds: 12);

  @override
  Future<CaseConversation?> open(String caseId) async {
    final viewerId = _client.auth.currentUser?.id;
    if (viewerId == null) return null;
    final row = await _client
        .from('cases')
        .select('client_id,advocate_id,case_number,state')
        .eq('id', caseId)
        .maybeSingle()
        .timeout(_timeout);
    if (row == null || _client.auth.currentUser?.id != viewerId) return null;
    final clientId = row['client_id'] as String;
    final advocateId = row['advocate_id'] as String?;
    if (advocateId == null ||
        (viewerId != clientId && viewerId != advocateId)) {
      return null;
    }
    return CaseConversation(
      caseId: caseId,
      clientId: clientId,
      advocateId: advocateId,
      viewerId: viewerId,
      caseNumber: row['case_number'] as String?,
      canSend: const {'created', 'active'}.contains(row['state']),
    );
  }

  @override
  Future<List<CaseMessage>> list(
    CaseConversation thread, {
    int? beforeId,
  }) async {
    _checkSession(thread);
    var query = _client
        .from('case_messages')
        .select('id,sender_id,body,created_at')
        .eq('case_id', thread.caseId)
        .eq('client_id', thread.clientId)
        .eq('advocate_id', thread.advocateId);
    if (beforeId != null) query = query.lt('id', beforeId);
    final rows = await query
        .orderBy('id.desc')
        .limit(CaseMessagesRepository.pageSize)
        .timeout(_timeout);
    _checkSession(thread);
    return [
      for (final row in rows)
        CaseMessage(
          id: row['id'] as int,
          senderId: row['sender_id'] as String,
          body: row['body'] as String,
          createdAt: DateTime.parse(row['created_at'] as String),
        ),
    ];
  }

  @override
  Future<void> send(
    CaseConversation thread,
    String requestId,
    String body,
  ) async {
    _checkSession(thread);
    await _client
        .from('case_messages')
        .upsert(
          {
            'case_id': thread.caseId,
            'client_id': thread.clientId,
            'advocate_id': thread.advocateId,
            'sender_id': thread.viewerId,
            'request_id': requestId,
            'body': body,
          },
          onConflict: 'case_id,sender_id,request_id',
          ignoreDuplicates: true,
        )
        .timeout(_timeout);
  }

  void _checkSession(CaseConversation thread) {
    if (_client.auth.currentUser?.id != thread.viewerId) {
      throw StateError('Session changed');
    }
  }
}
