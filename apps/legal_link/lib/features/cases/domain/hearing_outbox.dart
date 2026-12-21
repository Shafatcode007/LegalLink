import 'dart:async';

import 'package:riverpod/riverpod.dart';

import 'case_services.dart';

import 'package:uuid/uuid.dart';

class SyncConflict implements Exception {
  SyncConflict(this.remote);
  final CaseRow remote;
}

final outboxProvider = Provider<HearingOutbox?>((ref) => null);
typedef Pending = ({int count, bool syncing, bool blocked});
final pendingProvider = StreamProvider<Pending>((ref) async* {
  final queue = ref.watch(outboxProvider);
  if (queue == null) {
    return;
  }
  yield queue.status;
  yield* queue.changes.stream;
});

class HearingOutbox {
  HearingOutbox(this.owner, this.rows, this.persist, this.send) {
    _blocked = rows.isNotEmpty && (rows.first['attempts'] as int? ?? 0) >= 5;
  }
  final String owner;
  final List<CaseRow> rows;
  final Future<void> Function(List<CaseRow>) persist;
  final Future<void> Function(CaseRow) send;
  final changes = StreamController<Pending>.broadcast();
  bool _active = true;
  bool _busy = false;
  bool _blocked = false;
  bool consentRevoked = false;
  bool paused = false;
  CaseRow? conflict;
  DateTime? retryAt;
  Future<void> queue(
    String target,
    String caseId,
    CaseRow payload, {
    String? itemId,
    String? base,
  }) async {
    if (!{
      'payments',
      'checklist_items',
      'request_update',
      'ai_summaries',
    }.contains(target)) {
      throw ArgumentError('Live only');
    }
    await enqueue({
      'id': const Uuid().v4(),
      'case_id': caseId,
      'entered_by': owner,
      'target': target,
      'payload': payload,
      'item_id': itemId,
      'base': base,
    });
    if (!_blocked && retryAt == null) {
      unawaited(flush());
    }
  }

  Future<void> resolve(bool mine) async {
    if (!_active || _busy || rows.isEmpty) {
      return;
    }
    final remote = conflict;
    await _change((list) {
      if (!mine) {
        list.removeAt(0);
        return;
      }
      final head = Map<String, dynamic>.from(list.first);
      if (remote != null) {
        head['base'] = remote['updated_at'];
        if (head['target'] == 'payments') {
          head['payload'] = {
            ...head['payload'] as CaseRow,
            'p_expected_version': remote['version'],
          };
        }
      }
      head['attempts'] = 0;
      list[0] = head;
    });
    conflict = null;
    consentRevoked = false;
    _blocked = false;
    retryAt = null;
    _notify();
    await flush();
  }

  Future<void> autoFlush() async {
    if (_blocked || (retryAt?.isAfter(DateTime.now()) ?? false)) {
      return;
    }
    await flush();
  }

  Future<void> _tail = Future.value();
  Pending get status => (count: rows.length, syncing: _busy, blocked: _blocked);
  void _notify() {
    if (_active) {
      changes.add(status);
    }
  }

  void close() {
    _active = false;
    changes.close();
  }

  // Serialize durable replacements, even when a new form arrives during replay.
  Future<void> _change(void Function(List<CaseRow>) apply) {
    final next = _tail.then((_) async {
      final copy = [...rows];
      apply(copy);
      await persist(copy);
      rows
        ..clear()
        ..addAll(copy);
      _notify();
    });
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<void> enqueue(CaseRow hearing) => _change((copy) {
    if (!_active ||
        hearing['entered_by'] != owner ||
        (hearing['target'] == null && hearing['hearing_date'] == null) ||
        hearing['case_id'] == null ||
        hearing['id'] == null) {
      throw ArgumentError('Invalid hearing');
    }
    if (copy.length >= 100) {
      throw StateError('সারি পূর্ণ। সিঙ্ক করে আবার চেষ্টা করুন।');
    }
    copy.add({
      'client_ts': DateTime.now().toUtc().toIso8601String(),
      'attempts': 0,
      ...hearing,
    });
  });

  Future<void> flush() async {
    if (!_active || _busy || paused || rows.isEmpty || conflict != null) {
      return;
    }
    retryAt = null;
    _busy = true;
    _blocked = false;
    _notify();
    try {
      while (_active && !paused && rows.isNotEmpty) {
        final row = rows.first;
        if (row['entered_by'] != owner) {
          throw StateError('Invalid owner');
        }
        await send(row).timeout(const Duration(seconds: 12));
        await _change((items) => items.removeAt(0));
      }
    } catch (e) {
      if (e is SyncConflict) {
        conflict = e.remote;
      }
      consentRevoked = _isConsentRevoked(e);
      _blocked = e is! Offline && e is! TimeoutException;
      if (!_blocked && rows.isNotEmpty) {
        final count = (rows.first['attempts'] as int? ?? 0) + 1;
        _blocked = count >= 5;
        if (!_blocked) {
          retryAt = DateTime.now().add(
            Duration(seconds: [2, 8, 32, 128][count - 1]),
          );
        }
        await _change(
          (items) => items[0] = {...items.first, 'attempts': count},
        );
      }
    } finally {
      _busy = false;
      _notify();
    }
  }

  bool _isConsentRevoked(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('consent_revoked') ||
        msg.contains('rls_denied') ||
        msg.contains('42501');
  }
}

class Offline implements Exception {}
