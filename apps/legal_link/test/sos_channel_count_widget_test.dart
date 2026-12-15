import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/sos/data/repositories/shared_sos_realtime_repository.dart';
import 'package:legal_link/features/sos/data/sos_channel_hub.dart';
import 'package:legal_link/features/sos/data/supabase_client_sos_repository.dart';
import 'package:legal_link/features/sos/domain/domain.dart';
import 'package:legal_link/features/sos/domain/sos_providers.dart'
    as client_sos;
import 'package:legal_link/features/sos/presentation/widgets/client_sos_status_panel.dart';
import 'package:legal_link/features/sos/domain/sos_draft.dart'
    show ClientSosRequest, ClientSosStatus, SosDraft;
import 'package:legal_link/features/sos/domain/sos_draft.dart'
    as client_draft
    show SosRepository;
import 'package:legal_link/features/sos/presentation/notifiers/sos_inbox_notifier.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:riverpod/misc.dart' show Override;

import 'support/fake_sos_channels.dart';
import 'support/supabase_fixture.dart';

/// Listens through the stable-keyed family provider (TRD §8.3).
class _FeedListener extends ConsumerWidget {
  const _FeedListener(this.districts);
  final List<String> districts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(sosDistrictFeedProvider(sosDistrictKey(districts)));
    return const SizedBox();
  }
}

/// Subscribes to the repository directly, independent of the provider cache.
class _DirectListener extends ConsumerStatefulWidget {
  const _DirectListener(this.districts, {this.errors});
  final List<String> districts;
  final List<Object>? errors;

  @override
  ConsumerState<_DirectListener> createState() => _DirectListenerState();
}

class _DirectListenerState extends ConsumerState<_DirectListener> {
  StreamSubscription<SosChange>? _sub;
  String? _key;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(_DirectListener old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    final key = sosDistrictKey(widget.districts);
    if (key == _key) return;
    final previous = _sub;
    _key = key;
    _sub = ref
        .read(sosRealtimeRepositoryProvider)
        .watchDistricts(widget.districts)
        .listen((_) {}, onError: (Object e) => widget.errors?.add(e));
    previous?.cancel();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  late FakeSosChannelOpener opener;
  late SosChannelHub hub;

  setUp(() {
    opener = FakeSosChannelOpener();
    hub = SosChannelHub(opener);
  });

  tearDown(() => hub.dispose());

  Widget scope(Widget child, {List<Override> extra = const []}) =>
      ProviderScope(
        overrides: [
          sosRealtimeRepositoryProvider.overrideWithValue(
            SharedSosRealtimeRepository(hub),
          ),
          ...extra,
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        ),
      );

  Widget listeners(List<String> districts) =>
      Column(children: [_FeedListener(districts), _DirectListener(districts)]);

  testWidgets('two independent listeners share one sos:Dhaka channel', (
    tester,
  ) async {
    await tester.pumpWidget(scope(listeners(['Dhaka'])));
    await tester.pump();

    expect(opener.opened('Dhaka'), 1);
    expect(opener.active('Dhaka'), 1);
    expect(opener.maxConcurrent, 1);
  });

  testWidgets('forced rebuilds with equal district lists never reopen', (
    tester,
  ) async {
    final variants = [
      ['Dhaka', 'Sylhet'],
      ['Sylhet', 'Dhaka'],
      ['Dhaka', 'Sylhet', 'Dhaka'],
      [' Dhaka ', 'Sylhet'],
      ['Sylhet', 'Dhaka', 'Sylhet'],
      ['Dhaka', 'Sylhet'],
    ];
    for (final districts in variants) {
      await tester.pumpWidget(scope(listeners(List.of(districts))));
      await tester.pump();
    }

    for (final d in ['Dhaka', 'Sylhet']) {
      expect(opener.opened(d), 1, reason: 'opens for $d');
      expect(opener.closed(d), 0, reason: 'closes for $d');
    }
    expect(opener.maxConcurrent, 1);
  });

  testWidgets('changing the set opens and closes only the delta', (
    tester,
  ) async {
    await tester.pumpWidget(scope(listeners(['Dhaka'])));
    await tester.pump();
    await tester.pumpWidget(scope(listeners(['Dhaka', 'Sylhet'])));
    await tester.pump();

    expect(opener.opened('Dhaka'), 1);
    expect(opener.opened('Sylhet'), 1);
    expect(opener.closed('Dhaka'), 0);

    await tester.pumpWidget(scope(listeners(['Sylhet'])));
    await tester.pump();

    expect(opener.closed('Dhaka'), 1);
    expect(opener.active('Dhaka'), 0);
    expect(opener.opened('Sylhet'), 1);
    expect(opener.closed('Sylhet'), 0);
  });

  testWidgets('unmounting every listener closes every channel', (tester) async {
    await tester.pumpWidget(scope(listeners(['Dhaka', 'Sylhet'])));
    await tester.pump();
    expect(opener.totalActive, 2);

    await tester.pumpWidget(scope(const SizedBox()));
    await tester.pump();

    expect(opener.totalActive, 0);
    expect(opener.closed('Dhaka'), 1);
    expect(opener.closed('Sylhet'), 1);
  });

  testWidgets('a channelError reopens exactly once, never concurrently', (
    tester,
  ) async {
    final errors = <Object>[];
    await tester.pumpWidget(
      scope(
        Column(
          children: [
            const _FeedListener(['Dhaka']),
            _DirectListener(const ['Dhaka'], errors: errors),
          ],
        ),
      ),
    );
    await tester.pump();

    opener.fail('Dhaka');
    await tester.pump();
    expect(errors, hasLength(1), reason: 'the error is surfaced (TRD P8)');
    expect(opener.active('Dhaka'), 0, reason: 'failed channel is closed');

    await tester.pump(const Duration(milliseconds: 900));
    expect(opener.opened('Dhaka'), 1, reason: 'still backing off');

    await tester.pump(const Duration(milliseconds: 200));
    expect(opener.opened('Dhaka'), 2);
    expect(opener.active('Dhaka'), 1);
    expect(opener.maxConcurrent, 1);

    await tester.pump(const Duration(seconds: 60));
    expect(opener.opened('Dhaka'), 2, reason: 'no second retry');
  });

  testWidgets('client status panel and advocate feed share one channel', (
    tester,
  ) async {
    await tester.pumpWidget(
      scope(
        const Column(
          children: [
            ClientSosStatusPanel(
              request: ClientSosRequest(
                id: 'request',
                district: 'Dhaka',
                status: ClientSosStatus.open,
              ),
            ),
            _FeedListener(['Dhaka']),
          ],
        ),
        extra: [
          client_sos.sosRepositoryProvider.overrideWithValue(
            _HubClientRepository(hub),
          ),
        ],
      ),
    );
    await tester.pump();

    expect(opener.opened('Dhaka'), 1);
    expect(opener.active('Dhaka'), 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(opener.totalActive, 0);
  });

  test('SupabaseClientSosRepository.watch reuses the hub channel', () async {
    final fixture = SupabaseFixture(
      (_) async => {
        'id': 'request',
        'district': 'Dhaka',
        'status': 'accepted',
        'expires_at': '2026-12-31T00:00:00Z',
      },
    );
    addTearDown(fixture.client.dispose);
    await fixture.signIn(role: 'client');
    final repository = SupabaseClientSosRepository(fixture.client, hub: hub);

    final statuses = <ClientSosStatus>[];
    final client = repository
        .watch('request', 'Dhaka')
        .listen(
          (r) => statuses.add(r.status),
          onError: (Object e) => fail('$e'),
        );
    final advocate = hub.watch(['Dhaka']).listen((_) {});
    await pumpEventQueue();
    expect(opener.opened('Dhaka'), 1);
    expect(opener.active('Dhaka'), 1);

    final reads = fixture.requests.length;
    opener.emit(
      'Dhaka',
      SosChange(
        SosChangeType.updated,
        sosItem('request', status: SosStatus.accepted),
      ),
    );
    opener.emit('Dhaka', SosChange(SosChangeType.updated, sosItem('other')));
    await pumpEventQueue();
    expect(fixture.requests.length, reads + 1, reason: 'only its own id');
    expect(statuses.last, ClientSosStatus.accepted);

    await client.cancel();
    expect(opener.active('Dhaka'), 1, reason: 'advocate still listening');
    await advocate.cancel();
    expect(opener.active('Dhaka'), 0);
  });

  group('SosInboxNotifier on the realtime feed', () {
    late _InboxRepository repository;
    late ProviderContainer container;

    setUp(() {
      repository = _InboxRepository();
      container = ProviderContainer(
        overrides: [
          sosRepositoryProvider.overrideWithValue(repository),
          sosRealtimeRepositoryProvider.overrideWithValue(
            SharedSosRealtimeRepository(hub),
          ),
          advocateSosDistrictsProvider.overrideWith(
            (ref) async => ['Dhaka', 'Dhaka '],
          ),
        ],
      );
      addTearDown(container.dispose);
      // The inbox screen watches the notifier; an unwatched provider's
      // subscriptions are paused in Riverpod 3.
      container.listen(sosInboxProvider, (_, _) {});
    });

    Future<SosInboxState> settle() async {
      container.read(sosInboxProvider);
      await pumpEventQueue();
      return container.read(sosInboxProvider);
    }

    test('subscribes once to the advocate districts', () async {
      await settle();
      expect(opener.opened('Dhaka'), 1);
      expect(opener.active('Dhaka'), 1);
    });

    test('adds an inserted SOS once and removes it when accepted', () async {
      await settle();
      final change = SosChange(SosChangeType.inserted, sosItem('new'));
      opener.emit('Dhaka', change);
      opener.emit('Dhaka', change);
      var state = await settle();
      expect(state.items.where((i) => i.id == 'new'), hasLength(1));

      opener.emit(
        'Dhaka',
        SosChange(
          SosChangeType.updated,
          sosItem('new', status: SosStatus.accepted),
        ),
      );
      state = await settle();
      expect(state.items.map((i) => i.id), isNot(contains('new')));
    });

    test('leaves accepting, won and lost SOS cards untouched', () async {
      repository.items = [sosItem('mine'), sosItem('won'), sosItem('lost')];
      await container.read(sosInboxProvider.notifier).load();
      await settle();
      final notifier = container.read(sosInboxProvider.notifier);
      repository.results['won'] = const CaseCreationResult(
        caseId: 'case-1',
        sosId: 'won',
      );
      repository.results['lost'] = null;
      await notifier.accept('won');
      await notifier.accept('lost');
      unawaited(notifier.accept('mine'));

      for (final id in ['mine', 'won', 'lost']) {
        opener.emit(
          'Dhaka',
          SosChange(
            SosChangeType.updated,
            sosItem(id, status: SosStatus.accepted),
          ),
        );
      }
      final state = await settle();
      expect(
        state.items.map((i) => i.id),
        containsAll(['mine', 'won', 'lost']),
      );
      repository.pending.complete(null);
    });

    test('a resync refreshes the inbox from the server', () async {
      await settle();
      final before = repository.refreshes;
      hub.onResumed();
      await settle();
      expect(repository.refreshes, before + 1);
    });
  });
}

class _InboxRepository implements SosRepository {
  List<SosRequestItem> items = [];
  final results = <String, CaseCreationResult?>{};
  final pending = Completer<CaseCreationResult?>();
  int refreshes = 0;

  @override
  List<SosRequestItem> getCachedInbox() => const [];

  @override
  Future<List<SosRequestItem>> getAdvocateInbox() async => items;

  @override
  Future<CaseCreationResult?> acceptSos(String sosId) async =>
      results.containsKey(sosId) ? results[sosId] : pending.future;

  @override
  Future<void> refresh() async => refreshes++;

  @override
  Future<void> declineSos(String sosId) async {}

  @override
  Future<SosRequestItem> broadcastSos(
    SosRequestItem request, {
    required bool isOffline,
  }) async => request;

  @override
  Future<List<SosRequestItem>> flushOutbox() async => const [];
}

/// Client SOS repository whose status watch goes through the shared hub.
class _HubClientRepository extends client_draft.SosRepository {
  _HubClientRepository(this._hub);
  final SosChannelHub _hub;

  @override
  Stream<ClientSosRequest> watch(String id, String district) => _hub
      .watchRequest(id, district)
      .map(
        (c) => ClientSosRequest(
          id: id,
          district: district,
          status: ClientSosStatus.values.byName(c.request.status.name),
        ),
      );

  @override
  Future<ClientSosRequest> submit(SosDraft draft) => throw UnimplementedError();
}
