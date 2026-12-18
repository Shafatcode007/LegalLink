import 'offline_store.dart';

import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/case_services.dart';
import '../../domain/hearing_outbox.dart';
import '../../domain/repositories/case_repository.dart';

HearingOutbox openQueue(String user, SupabaseClient? db, CaseRepository repo) {
  final box = Hive.box<dynamic>('outbox_box');
  final key = 'hearings:${db == null ? "demo" : "live"}:$user';
  final rows = (jsonDecode(box.get(key, defaultValue: '[]')) as List)
      .cast<CaseRow>();
  return HearingOutbox(
    user,
    rows,
    (items) async {
      final removed = rows
          .where((r) => !items.any((i) => i['id'] == r['id']))
          .toList();
      await box.put(key, jsonEncode(items));
      for (final r in removed) {
        await box.delete('attempt:$user:${r["id"]}');
      }
    },
    (row) async {
      if (db == null) {
        await repo.logHearing(
          caseId: row['case_id'],
          hearingDate: DateTime.parse(row['hearing_date']),
          court: row['court'],
          outcomeNotes: row['outcome_notes'],
          nextHearingDate: DateTime.tryParse(row['next_hearing_date'] ?? ''),
          publishImmediately: row['published_at'] != null,
          advocateId: user,
        );
        return;
      }
      if (row['target'] != null) {
        await replayMutation(db, row);
        return;
      }
      await sendHearing(db, row);
    },
  );
}

// The server owns the hearing ID. Save a baseline before the first write
// so a lost acknowledgement can be reconciled after a restart.
Future<void> sendHearing(SupabaseClient client, CaseRow row) async {
  final box = Hive.box<dynamic>('outbox_box');
  final key = 'attempt:${row["entered_by"]}:${row["id"]}';
  final previous = box.get(key) as List?;
  try {
    final ids = await matchingHearings(client, row);
    if (previous != null && ids.any((id) => !previous.contains(id))) {
      return;
    }
    if (previous == null) {
      await box.put(key, ids);
    }
    if (client.auth.currentUser?.id != row['entered_by']) {
      throw StateError('Account changed');
    }
    await client.rpc('create_hearing', params: hearingParams(row));
  } on http.ClientException {
    throw Offline();
  }
}

CaseRow hearingParams(CaseRow row) => {
  'p_case_id': row['case_id'],
  'p_hearing_date': row['hearing_date'],
  'p_court': row['court'],
  'p_outcome_notes': row['outcome_notes'],
  'p_next_hearing_date': row['next_hearing_date'],
  'p_publish': row['published_at'] != null,
};

Future<List<String>> matchingHearings(
  SupabaseClient client,
  CaseRow row,
) async {
  if (client.auth.currentUser?.id != row['entered_by']) {
    throw StateError('Account changed');
  }
  final entries = await client
      .from('hearings')
      .select('id,court,outcome_notes,next_hearing_date,published_at')
      .eq('case_id', row['case_id'])
      .eq('hearing_date', row['hearing_date'])
      .eq('entered_by', row['entered_by'])
      .isFilter('supersedes_id', null);
  return [
    for (final entry in entries)
      if (entry['court'] == row['court'] &&
          entry['outcome_notes'] == row['outcome_notes'] &&
          entry['next_hearing_date'] == row['next_hearing_date'] &&
          (entry['published_at'] != null) == (row['published_at'] != null))
        entry['id'] as String,
  ];
}
