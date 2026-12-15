import 'dart:async';
import 'dart:math' as math;

import '../domain/repositories/sos_realtime_repository.dart';
import '../domain/sos_channels.dart';
import 'channel_registry.dart';
import 'sos_channel_opener.dart';

class _OpenChannel {
  const _OpenChannel(this.district, this.handle);
  final String district;
  final SosChannelHandle handle;
}

/// Single owner of every `sos:{district}` channel in the app (TRD §6.5, §8.3).
///
/// Listeners are reference-counted per district: the first opens the
/// channel, later ones share it, the last one to leave closes it. A failed
/// channel is closed and reopened after [backoff]; it is never open twice.
class SosChannelHub {
  SosChannelHub(this._opener, {this.backoff = defaultBackoff});

  static const _backoffSeconds = [1, 2, 5, 10, 30];

  static Duration defaultBackoff(int attempt) => Duration(
    seconds: _backoffSeconds[math.min(attempt, _backoffSeconds.length - 1)],
  );

  final SosChannelOpener _opener;
  final Duration Function(int attempt) backoff;
  final _listeners = <String, Set<StreamController<SosChange>>>{};
  final _suspended = <String>{};
  final _recovering = <String>{};
  final _retries = <String, Timer>{};
  final _attempts = <String, int>{};
  final _closing = <String, Future<void>>{};
  final _generation = <String, int>{};
  final _resyncs = StreamController<void>.broadcast();
  late final _registry = ChannelRegistry<_OpenChannel>(
    open: _open,
    close: _close,
  );
  bool _disposed = false;

  /// Fires after app resume and after a failed channel is subscribed again.
  Stream<void> get resyncs => _resyncs.stream;

  Stream<SosChange> watch(Iterable<String> districts) {
    if (_disposed) return const Stream.empty();
    final wanted = sosDistricts(districts);
    late final StreamController<SosChange> controller;
    controller = StreamController<SosChange>(
      onListen: () {
        for (final d in wanted) {
          (_listeners[d] ??= {}).add(controller);
        }
        _sync();
      },
      onCancel: () => _detach(controller, wanted),
    );
    return controller.stream;
  }

  Stream<SosChange> watchRequest(String id, String district) =>
      watch([district]).where((change) => change.request.id == id);

  /// App resumed: reopen failed channels now and ask listeners to re-fetch.
  void onResumed() {
    if (_disposed) return;
    for (final district in List.of(_retries.keys)) {
      unawaited(_reopen(district));
    }
    _resyncs.add(null);
  }

  /// Sign-out / auth change: close every channel and end every listener.
  void closeAll() {
    for (final timer in _retries.values) {
      timer.cancel();
    }
    _retries.clear();
    _suspended.clear();
    _recovering.clear();
    _attempts.clear();
    final controllers = {for (final set in _listeners.values) ...set};
    _listeners.clear();
    _registry.closeAll();
    for (final controller in controllers) {
      unawaited(controller.close());
    }
  }

  void dispose() {
    closeAll();
    _disposed = true;
    unawaited(_resyncs.close());
  }

  void _detach(StreamController<SosChange> controller, Set<String> wanted) {
    for (final district in wanted) {
      final set = _listeners[district];
      if (set == null || !set.remove(controller) || set.isNotEmpty) continue;
      _listeners.remove(district);
      _retries.remove(district)?.cancel();
      _suspended.remove(district);
      _recovering.remove(district);
      _attempts.remove(district);
    }
    _sync();
  }

  void _sync() {
    if (_disposed) return;
    _registry.sync({
      for (final district in _listeners.keys)
        if (!_suspended.contains(district)) district,
    });
  }

  _OpenChannel _open(String district) {
    final generation = _bump(district);
    bool current() => _generation[district] == generation;
    final handle = _opener.open(
      district,
      SosChannelCallbacks(
        onChange: (change) {
          if (current()) _broadcast(district, (l) => l.add(change));
        },
        onRowError: (error, stackTrace) {
          if (!current()) return;
          _broadcast(district, (l) => l.addError(error, stackTrace));
        },
        onChannelError: (error) {
          if (current()) _onChannelError(district, error);
        },
        onSubscribed: () {
          if (current()) _onSubscribed(district);
        },
      ),
    );
    return _OpenChannel(district, handle);
  }

  void _close(_OpenChannel channel) {
    _bump(channel.district);
    _closing[channel.district] = channel.handle.close().catchError((_) {});
  }

  int _bump(String district) =>
      _generation[district] = (_generation[district] ?? 0) + 1;

  void _broadcast(
    String district,
    void Function(StreamController<SosChange> listener) send,
  ) {
    for (final listener in List.of(_listeners[district] ?? const {})) {
      if (!listener.isClosed) send(listener);
    }
  }

  /// Fail loud (TRD P8), then close and retry with bounded backoff.
  void _onChannelError(String district, Object error) {
    _broadcast(district, (l) => l.addError(error));
    _suspended.add(district);
    _recovering.add(district);
    _sync();
    final attempt = _attempts[district] ?? 0;
    _attempts[district] = attempt + 1;
    _retries[district] = Timer(backoff(attempt), () => _reopen(district));
  }

  Future<void> _reopen(String district) async {
    _retries.remove(district)?.cancel();
    await _closing[district];
    if (_disposed || !_suspended.remove(district)) return;
    _sync();
  }

  void _onSubscribed(String district) {
    _attempts.remove(district);
    if (_recovering.remove(district)) _resyncs.add(null);
  }
}
