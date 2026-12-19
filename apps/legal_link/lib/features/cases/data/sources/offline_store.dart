import 'dart:async';
import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/case_services.dart';
import '../../domain/hearing_outbox.dart';

bool transportFailure(Object e) =>
    e is http.ClientException || e is TimeoutException || e is Offline;

class OfflineStore {
  OfflineStore(this.owner);
  final String owner;
  Box<dynamic>? get box =>
      Hive.isBoxOpen('cache_box') ? Hive.box<dynamic>('cache_box') : null;
  String key(String path) => 'v6:$owner:$path';
  List<CaseRow>? read(String path) {
    final raw = box?.get(key(path));
    if (raw is! String) {
      return null;
    }
    return (jsonDecode(raw) as List).cast<CaseRow>();
  }

  Future<void> save(String path, List<CaseRow> rows) async {
    await box?.put(key(path), jsonEncode(rows));
  }

  Future<List<CaseRow>> fetch(
    String path,
    Future<List<CaseRow>> Function() remote,
  ) async {
    try {
      final rows = await remote().timeout(const Duration(seconds: 10));
      await save(path, rows);
      return rows;
    } catch (e) {
      if (!transportFailure(e)) {
        if (e is PostgrestException) {
          await box?.delete(key(path));
        }
        rethrow;
      }
      final local = read(path);
      if (local == null) {
        rethrow;
      }
      return local;
    }
  }

  Future<void> replace(String path, CaseRow row) async {
    final list = read(path);
    if (list == null) {
      return;
    }
    await save(path, [
      for (final item in list)
        if (item['id'] == row['id']) row else item,
    ]);
  }
}

Future<void> replayMutation(SupabaseClient db, CaseRow op) async {
  final owner = op['entered_by'] as String;
  if (db.auth.currentUser?.id != owner) {
    throw StateError('Account changed');
  }
  final payload = Map<String, dynamic>.from(op['payload']);
  final cache = OfflineStore(owner);
  try {
    switch (op['target']) {
      case 'checklist_items':
        await applyChecklist(db, op, payload, cache);
      case 'payments':
        final latest = await db
            .from('invoices')
            .select('*,invoice_items(description,amount_bdt)')
            .eq('id', payload['p_invoice_id'])
            .single();
        await replayPayment(db, op, payload, latest, cache);
      case 'ai_summaries':
        await db
            .from('ai_summaries')
            .upsert(payload, onConflict: 'id', ignoreDuplicates: true);
      case 'request_update':
        await db.rpc('request_update', params: {'p_case_id': op['case_id']});
      default:
        throw ArgumentError('Unknown operation');
    }
  } catch (e) {
    if (transportFailure(e)) {
      throw Offline();
    }
    rethrow;
  }
}

Future<void> replayPayment(
  SupabaseClient db,
  CaseRow op,
  CaseRow payload,
  CaseRow latest,
  OfflineStore cache,
) async {
  final path = 'bills:${op["case_id"]}';
  if (latest['version'] != payload['p_expected_version']) {
    await cache.replace(path, latest);
    throw SyncConflict(latest);
  }
  if (db.auth.currentUser?.id != op['entered_by']) {
    throw StateError('Account changed');
  }
  paymentUpdate(latest, paisa(payload['p_amount_bdt']));
  final receipt = await db.rpc('record_payment', params: payload);
  if (receipt is! Map || receipt['invoice_id'] != payload['p_invoice_id']) {
    throw PaymentUnconfirmed();
  }
  await cache.box?.delete(cache.key(path));
}

Future<void> applyChecklist(
  SupabaseClient db,
  CaseRow op,
  CaseRow values,
  OfflineStore cache,
) async {
  final path = 'items:${op["case_id"]}';
  final result = await db
      .from('checklist_items')
      .update(values)
      .eq('case_id', op['case_id'])
      .eq('id', op['item_id'])
      .eq('updated_at', op['base'])
      .select()
      .maybeSingle();
  if (result != null) {
    await cache.replace(path, result);
    return;
  }
  final remote = await db
      .from('checklist_items')
      .select()
      .eq('id', op['item_id'])
      .eq('case_id', op['case_id'])
      .single();
  await cache.replace(path, remote);
  if (remote['status'] != values['status'] ||
      remote['reject_reason'] != values['reject_reason']) {
    throw SyncConflict(remote);
  }
}
