import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_offences.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/supabase_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/client_case.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/offence.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';

import 'case_lookup_widget_test.dart' show pumpApp, settle;
import 'repository_error_mapping_test.dart' show buildClient, signIn;

final _en = lookupAppLocalizations(const Locale('en'));

class _FailingGuide extends MockAdvocateDiscoveryRepository {
  @override
  Future<OffenceGuide> getOffenceGuide({String? caseType, String? caseId}) =>
      Future.error(StateError('network_offline'));
}

MockAdvocateDiscoveryRepository _ownCase(String state) =>
    MockAdvocateDiscoveryRepository(
      cases: [
        ClientCaseBrief(
          id: 'c-1',
          caseNumber: 'CR-31/2026',
          caseType: 'criminal',
          state: state,
        ),
      ],
    );

Future<void> _lookup(WidgetTester tester, String number) async {
  ProviderScope.containerOf(tester.element(find.byType(AinSohayApp)))
      .read(routerProvider)
      .go('/cases/lookup');
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, number);
  await tester.tap(find.byType(AppButton).first);
  await settle(tester);
}

void main() {
  testWidgets('public record lists possible offences, never as the charge', (
    tester,
  ) async {
    await pumpApp(
      tester,
      role: UserRole.client,
      language: 'en',
      surface: const Size(1000, 4800),
    );
    await _lookup(tester, 'CR-455/2026');

    expect(find.text(_en.offencePossibleTitle), findsOneWidget);
    expect(find.text(_en.offencePossibleNote), findsOneWidget);
    expect(find.text(_en.offenceKnownTitle), findsNothing);
    expect(find.text('Murder'), findsOneWidget);
    expect(find.text(mockOffences.first.punishmentEn), findsOneWidget);
    expect(find.text(_en.offenceDisclaimer), findsOneWidget);
    // Only the caller's own case can store a section.
    expect(find.text(_en.offenceChooseAction), findsNothing);

    expect(find.text('Cheating to obtain property'), findsNothing);
    await tester.tap(find.text(_en.offenceShowAll(4)));
    await tester.pumpAndSettle();
    expect(find.text('Cheating to obtain property'), findsOneWidget);
  });

  testWidgets('own case: choose, then remove, the law section', (tester) async {
    final repo = _ownCase('created');
    await pumpApp(
      tester,
      role: UserRole.client,
      language: 'en',
      repo: repo,
      surface: const Size(1000, 4800),
    );
    await _lookup(tester, 'CR-31/2026');

    await tester.tap(find.text(_en.offenceChooseAction));
    await settle(tester);
    // Bail is a procedure, not a law section someone is charged under.
    expect(find.text('Bail in a non-bailable case'), findsNothing);
    await tester.enterText(find.byType(TextField).last, '৩৭৯');
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsOneWidget);
    await tester.tap(find.byType(ListTile));
    await settle(tester);

    expect(repo.caseOffences, {'c-1': '11-379'});
    expect(find.text(_en.offenceKnownTitle), findsOneWidget);
    expect(find.text(_en.offencePossibleTitle), findsNothing);
    expect(find.text('Theft'), findsOneWidget);
    expect(find.text('Murder'), findsNothing);

    await tester.tap(find.text(_en.offenceChangeAction));
    await settle(tester);
    await tester.tap(find.text(_en.offenceClearAction));
    await settle(tester);
    expect(repo.caseOffences, isEmpty);
    expect(find.text(_en.offencePossibleTitle), findsOneWidget);
  });

  testWidgets('closed case cannot change its section', (tester) async {
    await pumpApp(
      tester,
      role: UserRole.client,
      language: 'en',
      repo: _ownCase('closed'),
      surface: const Size(1000, 4800),
    );
    await _lookup(tester, 'CR-31/2026');
    expect(find.text(_en.offencePossibleTitle), findsOneWidget);
    expect(find.text(_en.offenceChooseAction), findsNothing);
  });

  testWidgets('a guide failure is stated and keeps the lookup result', (
    tester,
  ) async {
    await pumpApp(
      tester,
      role: UserRole.client,
      language: 'en',
      repo: _FailingGuide(),
      surface: const Size(1000, 4800),
    );
    await _lookup(tester, 'CR-455/2026');
    expect(find.text(_en.offenceLoadFailed), findsOneWidget);
    expect(find.text('CR-455/2026'), findsWidgets);
  });

  for (final language in ['bn', 'en']) {
    testWidgets('fits 360px at textScale 2.0 ($language)', (tester) async {
      final l10n = lookupAppLocalizations(Locale(language));
      await pumpApp(
        tester,
        role: UserRole.client,
        language: language,
        repo: _ownCase('created'),
        textScale: 2.0,
        surface: const Size(360, 9000),
      );
      await _lookup(tester, 'CR-31/2026');
      expect(find.text(l10n.offencePossibleTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(l10n.offenceChooseAction));
      await settle(tester);
      expect(find.text(l10n.offencePickerTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('live repository maps the RPC payload and errors', () async {
    final requests = <String>[];
    final client = buildClient((request) async {
      requests.add('${request.url.pathSegments.last} ${request.body}');
      if (request.url.path.endsWith('set_case_offence')) {
        return (status: 400, body: {'code': 'P0001', 'message': 'case_closed'});
      }
      return (
        status: 200,
        body: {
          'known': {
            'id': '11-379',
            'case_type': 'criminal',
            'title_en': 'Theft',
            'title_bn': 'চুরি',
            'description_en': 'd',
            'description_bn': 'ব',
            'punishment_en': 'p',
            'punishment_bn': 'শ',
            'law_title': 'The Penal Code, 1860',
            'section': '379',
            'source_url': 'https://bdlaws.minlaw.gov.bd/act-print-11.html',
            'source_as_of': '2026-12-27',
          },
          'possible': <Object?>[],
        },
      );
    });
    await signIn(client);
    final repo = SupabaseAdvocateDiscoveryRepository(client);

    final guide = await repo.getOffenceGuide(
      caseType: 'criminal',
      caseId: 'c-1',
    );
    expect(guide.known?.titleFor('bn'), 'চুরি');
    expect(guide.possible, isEmpty);
    await expectLater(
      repo.setCaseOffence(caseId: 'c-1'),
      throwsA(
        isA<StateError>().having((e) => e.message, 'message', contains('বন্ধ')),
      ),
    );
    expect(requests, [
      'get_offence_guide {"p_case_type":"criminal","p_case_id":"c-1"}',
      'set_case_offence {"p_case_id":"c-1","p_offence_id":null}',
    ]);
  });
}
