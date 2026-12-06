import 'package:riverpod/riverpod.dart';

import '../entities/sos_request_item.dart';
import '../sos_channels.dart';

enum SosChangeType { inserted, updated }

class SosChange {
  const SosChange(this.type, this.request);

  final SosChangeType type;
  final SosRequestItem request;
}

/// Live SOS feed for an advocate's districts (TRD §6.5 `sos:{district}`).
/// Visibility is enforced by RLS on the server, not by this interface.
abstract interface class SosRealtimeRepository {
  /// Shares one channel per district across all listeners; cancelling the
  /// last subscription for a district closes its channel.
  Stream<SosChange> watchDistricts(Iterable<String> districts);

  /// Fires when changes may have been missed (app resume, channel recovery);
  /// listeners should re-fetch from the server.
  Stream<void> get resyncs;
}

/// Abstract provider token declared in domain layer (TRD §8.1).
///
/// Concrete bindings are provided ONLY in `lib/app/di.dart`.
final sosRealtimeRepositoryProvider = Provider<SosRealtimeRepository>((ref) {
  throw UnimplementedError(
    'sosRealtimeRepositoryProvider must be overridden in lib/app/di.dart',
  );
});

/// The signed-in advocate's `advocates.districts`; bound in `lib/app/di.dart`.
/// Empty means no realtime feed (demo mode, clients, signed out).
final advocateSosDistrictsProvider = FutureProvider<List<String>>(
  (ref) async => const [],
);

/// Feed keyed by [sosDistrictKey], so equal district lists share one provider.
/// Retry is disabled: channel recovery belongs to the realtime repository.
final sosDistrictFeedProvider = StreamProvider.autoDispose
    .family<SosChange, String>(
      (ref, key) => ref
          .watch(sosRealtimeRepositoryProvider)
          .watchDistricts(sosDistrictsFromKey(key)),
      retry: (_, _) => null,
    );
