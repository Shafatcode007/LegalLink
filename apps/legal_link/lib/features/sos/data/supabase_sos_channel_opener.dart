import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/repositories/sos_realtime_repository.dart';
import '../domain/sos_channels.dart';
import 'models/sos_request_dto.dart';
import 'sos_channel_opener.dart';

/// `sos:{district}` over Supabase Realtime postgres_changes: INSERT + UPDATE
/// on sos_requests filtered by district (TRD §6.5, frozen topic and filter).
class SupabaseSosChannelOpener implements SosChannelOpener {
  SupabaseSosChannelOpener(this._client);

  final SupabaseClient _client;

  @override
  SosChannelHandle open(String district, SosChannelCallbacks callbacks) {
    final topic = sosChannelTopic(district);
    final filter = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'district',
      value: district,
    );
    final channel = _client
        .channel(topic)
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'sos_requests',
          filter: filter,
          callback: (p) => _emit(callbacks, SosChangeType.inserted, p),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'sos_requests',
          filter: filter,
          callback: (p) => _emit(callbacks, SosChangeType.updated, p),
        )
        .subscribe((status, error) {
          switch (status) {
            case RealtimeSubscribeStatus.subscribed:
              callbacks.onSubscribed();
            case RealtimeSubscribeStatus.channelError:
            case RealtimeSubscribeStatus.timedOut:
              callbacks.onChannelError(error ?? StateError('$topic: $status'));
            case RealtimeSubscribeStatus.closed:
              break;
          }
        });
    return _SupabaseChannelHandle(_client, channel);
  }

  static void _emit(
    SosChannelCallbacks callbacks,
    SosChangeType type,
    PostgresChangePayload payload,
  ) {
    try {
      callbacks.onChange(
        SosChange(type, SosRequestDto.fromJson(payload.newRecord)),
      );
    } catch (error, stackTrace) {
      callbacks.onRowError(error, stackTrace);
    }
  }
}

class _SupabaseChannelHandle implements SosChannelHandle {
  _SupabaseChannelHandle(this._client, this._channel);

  final SupabaseClient _client;
  final RealtimeChannel _channel;

  @override
  Future<void> close() => _client.removeChannel(_channel);
}
