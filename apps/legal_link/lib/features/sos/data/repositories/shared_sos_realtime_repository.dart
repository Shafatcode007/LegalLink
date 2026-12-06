import '../../domain/repositories/sos_realtime_repository.dart';
import '../sos_channel_hub.dart';

/// Advocate district feed served from the app-wide [SosChannelHub].
class SharedSosRealtimeRepository implements SosRealtimeRepository {
  const SharedSosRealtimeRepository(this._hub);

  final SosChannelHub _hub;

  @override
  Stream<SosChange> watchDistricts(Iterable<String> districts) =>
      _hub.watch(districts);

  @override
  Stream<void> get resyncs => _hub.resyncs;
}
