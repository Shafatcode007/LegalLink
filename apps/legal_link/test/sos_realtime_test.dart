import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/features/sos/data/channel_registry.dart';
import 'package:legal_link/features/sos/data/repositories/noop_sos_realtime_repository.dart';
import 'package:legal_link/features/sos/data/sos_channel_hub.dart';
import 'package:legal_link/features/sos/domain/domain.dart';

import 'support/fake_sos_channels.dart';

void main() {
  group('sos channel naming (TRD §6.5, §8.3)', () {
    test('topic is sos:{district}', () {
      expect(sosChannelTopic('Dhaka'), 'sos:Dhaka');
    });

    test('districts are trimmed, de-duplicated and empty ones dropped', () {
      expect(sosDistricts([' Dhaka', 'Dhaka', '', '  ', 'Sylhet ']), {
        'Dhaka',
        'Sylhet',
      });
    });
  });

  group('ChannelRegistry — exactly one channel per key', () {
    late List<String> opened;
    late List<String> closed;
    late ChannelRegistry<String> registry;

    setUp(() {
      opened = [];
      closed = [];
      registry = ChannelRegistry<String>(
        open: (key) {
          opened.add(key);
          return key;
        },
        close: closed.add,
      );
    });

    test('syncing the same keys twice opens each channel once', () {
      registry.sync({'sos:Dhaka'});
      registry.sync({'sos:Dhaka'});

      expect(opened, ['sos:Dhaka']);
      expect(registry.keys, {'sos:Dhaka'});
    });

    test('adding a district opens only the new channel', () {
      registry.sync({'sos:Dhaka'});
      registry.sync({'sos:Dhaka', 'sos:Sylhet'});

      expect(opened, ['sos:Dhaka', 'sos:Sylhet']);
      expect(closed, isEmpty);
    });

    test('removing a district closes only that channel', () {
      registry.sync({'sos:Dhaka', 'sos:Sylhet'});
      registry.sync({'sos:Sylhet'});

      expect(closed, ['sos:Dhaka']);
      expect(registry.keys, {'sos:Sylhet'});
    });

    test('closeAll closes every open channel', () {
      registry.sync({'sos:Dhaka', 'sos:Sylhet'});
      registry.closeAll();

      expect(closed..sort(), ['sos:Dhaka', 'sos:Sylhet']);
      expect(registry.keys, isEmpty);
    });
  });

  test('a change carries the shared SosRequestItem model', () {
    const request = SosRequestItem(
      id: 'x',
      clientId: 'c',
      personName: 'p',
      thana: 'Ramna',
      district: 'Dhaka',
      contactPhone: '+8801700000001',
      status: SosStatus.accepted,
    );
    const change = SosChange(SosChangeType.updated, request);

    expect(change.type, SosChangeType.updated);
    expect(change.request.status.isAccepted, isTrue);
  });

  test('without Supabase config, di.dart binds the no-op realtime feed', () {
    final container = ProviderContainer(overrides: createDiOverrides());
    addTearDown(container.dispose);

    final repo = container.read(sosRealtimeRepositoryProvider);
    expect(repo, isA<NoopSosRealtimeRepository>());
    expect(repo.watchDistricts(['Dhaka']), emitsDone);
    expect(repo.resyncs, emitsDone);
  });

  group('sosDistrictKey — stable String family key (TRD §8.3)', () {
    test('order, duplicates and whitespace give the same key', () {
      final keys = {
        sosDistrictKey(['Sylhet', 'Dhaka']),
        sosDistrictKey(['Dhaka', 'Sylhet', 'Dhaka']),
        sosDistrictKey([' Dhaka ', 'Sylhet']),
      };
      expect(keys, {'Dhaka|Sylhet'});
    });

    test('districts stay case-sensitive and empty sets give an empty key', () {
      expect(sosDistrictKey(['dhaka']), isNot(sosDistrictKey(['Dhaka'])));
      expect(sosDistrictKey(['', '  ']), '');
    });

    test('a key round-trips to its district set', () {
      expect(sosDistrictsFromKey('Dhaka|Sylhet'), {'Dhaka', 'Sylhet'});
      expect(sosDistrictsFromKey(''), isEmpty);
    });
  });

  group('SosChannelHub', () {
    late FakeSosChannelOpener opener;
    late SosChannelHub hub;

    setUp(() {
      opener = FakeSosChannelOpener();
      hub = SosChannelHub(opener);
    });
    tearDown(() => hub.dispose());

    test('backoff is 1 s, 2 s, 5 s, 10 s, then capped at 30 s', () {
      expect(
        [for (var i = 0; i < 7; i++) SosChannelHub.defaultBackoff(i).inSeconds],
        [1, 2, 5, 10, 30, 30, 30],
      );
    });

    test('the channel stays open until the last listener leaves', () async {
      final a = hub.watch(['Dhaka']).listen((_) {});
      final b = hub.watch(['Dhaka']).listen((_) {});
      await a.cancel();
      expect(opener.active('Dhaka'), 1);
      await b.cancel();
      expect(opener.active('Dhaka'), 0);
      expect(opener.opened('Dhaka'), 1);
    });

    test('events fan out to every listener of that district only', () async {
      final dhaka = <String>[];
      final sylhet = <String>[];
      hub.watch(['Dhaka']).listen((c) => dhaka.add(c.request.id));
      hub.watch(['Dhaka', 'Sylhet']).listen((c) => sylhet.add(c.request.id));
      opener.emit('Dhaka', SosChange(SosChangeType.inserted, sosItem('a')));
      opener.emit(
        'Sylhet',
        SosChange(SosChangeType.inserted, sosItem('b', district: 'Sylhet')),
      );
      await pumpEventQueue();
      expect(dhaka, ['a']);
      expect(sylhet, ['a', 'b']);
    });

    test('watchRequest only forwards changes for that SOS id', () async {
      final seen = <String>[];
      hub.watchRequest('a', 'Dhaka').listen((c) => seen.add(c.request.id));
      opener.emit('Dhaka', SosChange(SosChangeType.updated, sosItem('b')));
      opener.emit('Dhaka', SosChange(SosChangeType.updated, sosItem('a')));
      await pumpEventQueue();
      expect(seen, ['a']);
    });

    testWidgets('backoff escalates and resets once subscribed', (tester) async {
      hub.watch(['Dhaka']).listen((_) {}, onError: (_) {});
      opener.fail('Dhaka');
      await tester.pump(const Duration(seconds: 1));
      expect(opener.opened('Dhaka'), 2);

      opener.fail('Dhaka');
      await tester.pump(const Duration(seconds: 1));
      expect(opener.opened('Dhaka'), 2, reason: 'second retry waits 2 s');
      await tester.pump(const Duration(seconds: 1));
      expect(opener.opened('Dhaka'), 3);

      opener.subscribed('Dhaka');
      opener.fail('Dhaka');
      await tester.pump(const Duration(seconds: 1));
      expect(opener.opened('Dhaka'), 4, reason: 'reset to 1 s');
      expect(opener.maxConcurrent, 1);
    });

    testWidgets('recovery and app resume each request one resync', (
      tester,
    ) async {
      var resyncs = 0;
      hub.resyncs.listen((_) => resyncs++);
      hub.watch(['Dhaka']).listen((_) {}, onError: (_) {});
      opener.subscribed('Dhaka');
      await tester.pump();
      expect(resyncs, 0, reason: 'first subscribe is not a gap');

      opener.fail('Dhaka');
      await tester.pump(const Duration(seconds: 1));
      opener.subscribed('Dhaka');
      await tester.pump();
      expect(resyncs, 1);

      hub.onResumed();
      await tester.pump();
      expect(resyncs, 2);
    });

    testWidgets('resume during backoff reopens immediately', (tester) async {
      hub.watch(['Dhaka']).listen((_) {}, onError: (_) {});
      opener.fail('Dhaka');
      await tester.pump();
      hub.onResumed();
      await tester.pump();
      expect(opener.opened('Dhaka'), 2);

      await tester.pump(const Duration(seconds: 5));
      expect(opener.opened('Dhaka'), 2, reason: 'pending retry cancelled');
      expect(opener.maxConcurrent, 1);
    });

    test('closeAll (sign-out) closes channels and ends listeners', () async {
      var done = false;
      hub.watch(['Dhaka', 'Sylhet']).listen((_) {}, onDone: () => done = true);
      hub.closeAll();
      await pumpEventQueue();
      expect(opener.totalActive, 0);
      expect(done, isTrue);

      hub.watch(['Dhaka']).listen((_) {});
      expect(opener.active('Dhaka'), 1, reason: 'next session starts fresh');
    });
  });
}
