import 'dart:async';

import 'package:riverpod/riverpod.dart';

import 'case_services.dart';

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
  HearingOutbox(this.owner, this.rows, this.persist, this.send);
  final String owner;
  final List<CaseRow> rows;
  final Future<void> Function(List<CaseRow>) persist;
  final Future<void> Function(CaseRow) send;
  final changes = StreamController<Pending>.broadcast();
  bool _active = true;
  bool _busy = false;
  bool _blocked = false;
  bool paused = false;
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
        hearing['hearing_date'] == null ||
        hearing['case_id'] == null ||
        hearing['id'] == null) {
      throw ArgumentError('Invalid hearing');
    }
    if (copy.length >= 100) {
      throw StateError('সারি পূর্ণ। সিঙ্ক করে আবার চেষ্টা করুন।');
    }
    copy.add(Map.of(hearing));
  });

  Future<void> flush() async {
    if (!_active || _busy || paused || rows.isEmpty) {
      return;
    }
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
      _blocked = e is! Offline && e is! TimeoutException;
    } finally {
      _busy = false;
      _notify();
    }
  }
}

class Offline implements Exception {}
