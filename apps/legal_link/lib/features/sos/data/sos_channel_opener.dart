import '../domain/repositories/sos_realtime_repository.dart';

/// Callbacks for one `sos:{district}` channel.
class SosChannelCallbacks {
  const SosChannelCallbacks({
    required this.onChange,
    required this.onRowError,
    required this.onChannelError,
    required this.onSubscribed,
  });

  final void Function(SosChange change) onChange;

  /// A row that could not be mapped; the channel itself is healthy.
  final void Function(Object error, StackTrace stackTrace) onRowError;

  /// `channelError` / `timedOut`: the channel is down and must be reopened.
  final void Function(Object error) onChannelError;
  final void Function() onSubscribed;
}

abstract interface class SosChannelHandle {
  Future<void> close();
}

/// Opens one realtime channel for a district. Only [SosChannelHub] calls it.
abstract interface class SosChannelOpener {
  SosChannelHandle open(String district, SosChannelCallbacks callbacks);
}
