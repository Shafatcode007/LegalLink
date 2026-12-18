import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/case_services.dart';
import '../../../triage/domain/entities/summary.dart';

class LiveServices implements CaseServices {
  LiveServices(this.db);
  final SupabaseClient db;
  @override
  Future<List<CaseRow>> notices(String id, bool advocate) async {
    if (!advocate) {
      return db
          .from('client_ai_summaries')
          .select('id,final_bn,state,updated_at')
          .eq('case_id', id)
          .eq('state', 'published')
          .order('updated_at');
    }
    return db
        .from('ai_summaries')
        .select('id,final_bn,draft_bn,state,updated_at,expires_at')
        .eq('case_id', id)
        .inFilter('state', ['draft', 'published'])
        .order('updated_at');
  }

  @override
  Future<CaseRow> draft(
    String caseId,
    String notes,
    SummaryDraft draft,
  ) async => db
      .from('ai_summaries')
      .insert({
        'case_id': caseId,
        'raw_input': notes,
        'draft_bn': draft.draftBn,
        'model': draft.model,
        'prompt_version': draft.promptVersion,
        'tokens_used': draft.tokens,
      })
      .select()
      .single();
  @override
  Future<PinStatus> pinStatus() async {
    final row = await db
        .from('advocates')
        .select('pin_fail_count,pin_locked_until')
        .eq('profile_id', db.auth.currentUser!.id)
        .single();
    return (
      failures: row['pin_fail_count'] as int,
      until: DateTime.tryParse(row['pin_locked_until'] ?? ''),
    );
  }

  @override
  Future<bool> publish(String id, String pin, String text) async {
    try {
      final result = await db.rpc(
        'publish_ai_summary',
        params: {'p_summary_id': id, 'p_pin': pin, 'p_final_bn': text},
      );
      return result is Map && result['state'] == 'published';
    } on PostgrestException catch (e) {
      if (e.message.contains('pin_locked')) {
        return false;
      }
      if (e.message.contains('pin_not_set')) {
        throw StateError('প্রথমে পিন সেট করুন।');
      }
      rethrow;
    }
  }

  @override
  Future<List<CaseRow>> invoices(String id) async => db
      .from('invoices')
      .select('*,invoice_items(description,amount_bdt)')
      .eq('case_id', id)
      .order('created_at');

  @override
  Future<void> pay(
    CaseRow invoice,
    int amount,
    String method,
    String txn,
  ) async {
    paymentUpdate(invoice, amount);
    final version = invoice['version'] as int;
    try {
      final receipt = await db.rpc(
        'record_payment',
        params: {
          'p_invoice_id': invoice['id'],
          'p_amount_bdt': money(amount),
          'p_method': method,
          'p_txn_id': txn.isEmpty ? null : txn,
          'p_expected_version': version,
        },
      );
      if (receipt is! Map || receipt['invoice_id'] != invoice['id']) {
        throw PaymentUnconfirmed();
      }
    } on PostgrestException catch (e) {
      if (e.message.contains('sync_conflict')) {
        throw PaymentConflict();
      }
      if (e.message.contains('invalid_payment')) {
        throw const FormatException();
      }
      if (e.code == 'P0001' || e.code == '42501') {
        rethrow;
      }
      throw PaymentUnconfirmed();
    } catch (_) {
      throw PaymentUnconfirmed();
    }
  }
}

class DemoServices implements CaseServices {
  final _rows = <CaseRow>[];
  final _bills = <String, CaseRow>{};
  int failures = 0;
  DateTime? until;
  @override
  Future<List<CaseRow>> notices(String id, bool advocate) async => [
    for (final r in _rows)
      if (r['case_id'] == id && (advocate || r['state'] == 'published'))
        {
          if (advocate) ...r,
          'id': r['id'],
          'state': r['state'],
          'final_bn': r['final_bn'],
        },
  ];
  @override
  Future<CaseRow> draft(String caseId, String notes, SummaryDraft draft) async {
    final row = <String, dynamic>{
      'id': _rows.length.toString(),
      'case_id': caseId,
      'draft_bn': draft.draftBn,
      'state': 'draft',
    };
    _rows.add(row);
    return row;
  }

  @override
  Future<PinStatus> pinStatus() async {
    if (until != null && !until!.isAfter(DateTime.now())) {
      until = null;
      failures = 0;
    }
    return (failures: failures, until: until);
  }

  @override
  Future<bool> publish(String id, String pin, String text) async {
    if ((await pinStatus()).until != null) {
      return false;
    }
    if (pin != '1234') {
      if (++failures >= 5) {
        until = DateTime.now().add(const Duration(minutes: 30));
      }
      return false;
    }
    final row = _rows.singleWhere(
      (e) => e['id'] == id && e['state'] == 'draft',
    );
    row.addAll({'state': 'published', 'final_bn': text});
    failures = 0;
    return true;
  }

  @override
  Future<List<CaseRow>> invoices(String id) async => [
    _bills.putIfAbsent(
      id,
      () => {
        'id': id,
        'invoice_no': 'INV-2026-001',
        'state': 'sent',
        'subtotal_bdt': '2000',
        'vat_bdt': '300',
        'total_bdt': '2300',
        'paid_bdt': '0',
        'invoice_items': [
          {'description': 'শুনানি ফি', 'amount_bdt': '2000'},
        ],
      },
    ),
  ];
  @override
  Future<void> pay(
    CaseRow invoice,
    int amount,
    String method,
    String txn,
  ) async {
    invoice.addAll(paymentUpdate(invoice, amount));
  }
}
