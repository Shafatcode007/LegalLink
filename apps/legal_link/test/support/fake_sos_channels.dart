import 'package:legal_link/features/sos/data/sos_channel_opener.dart';
import 'package:legal_link/features/sos/domain/domain.dart';

/// Counts realtime channels per topic without any network (TRD §8.3 test).
class FakeSosChannelOpener implements SosChannelOpener {
  final opens = <String, int>{};
  final closes = <String, int>{};
  final _active = <String, List<FakeSosChannel>>{};

  /// Highest number of simultaneously open channels seen for any topic.
  int maxConcurrent = 0;

  int opened(String district) => opens[sosChannelTopic(district)] ?? 0;
  int closed(String district) => closes[sosChannelTopic(district)] ?? 0;
  int active(String district) =>
      _active[sosChannelTopic(district)]?.length ?? 0;
  int get totalActive =>
      _active.values.fold(0, (sum, list) => sum + list.length);

  @override
  SosChannelHandle open(String district, SosChannelCallbacks callbacks) {
    final topic = sosChannelTopic(district);
    opens.update(topic, (n) => n + 1, ifAbsent: () => 1);
    final channel = FakeSosChannel._(this, topic, callbacks);
    final list = _active.putIfAbsent(topic, () => [])..add(channel);
    if (list.length > maxConcurrent) maxConcurrent = list.length;
    return channel;
  }

  FakeSosChannel _current(String district) =>
      _active[sosChannelTopic(district)]!.last;

  void emit(String district, SosChange change) =>
      _current(district).callbacks.onChange(change);

  void fail(String district) => _current(district).callbacks
      .onChannelError(StateError('${sosChannelTopic(district)}: channelError'));

  void subscribed(String district) =>
      _current(district).callbacks.onSubscribed();
}

class FakeSosChannel implements SosChannelHandle {
  FakeSosChannel._(this._owner, this.topic, this.callbacks);

  final FakeSosChannelOpener _owner;
  final String topic;
  final SosChannelCallbacks callbacks;
  bool _closed = false;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _owner.closes.update(topic, (n) => n + 1, ifAbsent: () => 1);
    _owner._active[topic]?.remove(this);
  }
}

SosRequestItem sosItem(
  String id, {
  String district = 'Dhaka',
  SosStatus status = SosStatus.open,
}) => SosRequestItem(
  id: id,
  clientId: 'client-$id',
  personName: 'Person $id',
  thana: 'Ramna',
  district: district,
  contactPhone: '+8801700000001',
  status: status,
);
