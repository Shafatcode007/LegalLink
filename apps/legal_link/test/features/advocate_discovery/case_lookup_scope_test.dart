import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/core/widgets/nav_app_bar_controls.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/supabase_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/case_lookup.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/shared/shared.dart';

import 'case_lookup_widget_test.dart' show pumpApp, settle;
import 'repository_error_mapping_test.dart' show buildClient, signIn;

/// Records what the screen hands to the repository.
class _RecordingRepository extends MockAdvocateDiscoveryRepository {
  final List<(String, String?)> lookups = [];

  @override
  Future<CaseLookupResult> lookupCaseByNumber({
    required String caseNumber,
    String? district,
    String? court,
  }) {
    lookups.add((caseNumber, district));
    return super.lookupCaseByNumber(
      caseNumber: caseNumber,
      district: district,
      court: court,
    );
  }
}

Future<void> _openLookup(WidgetTester tester) async {
  ProviderScope.containerOf(tester.element(find.byType(AinSohayApp)))
      .read(routerProvider)
      .go('/cases/lookup');
  await tester.pumpAndSettle();
}

void main() {
  const inputs = ['সিআর-৪৫৫/২০২৬', 'CR455/2026', '৪৫৫/২০২৬'];

  for (final input in inputs) {
    testWidgets('screen passes "$input" with district ঢাকা through', (
      tester,
    ) async {
      final repo = _RecordingRepository();
      await pumpApp(tester, role: UserRole.client, repo: repo);
      await _openLookup(tester);

      await tester.enterText(find.byType(TextField).at(0), input);
      await tester.enterText(find.byType(TextField).at(1), 'ঢাকা');
      await tester.tap(find.text('মামলার তথ্য খুঁজুন').last);
      await settle(tester);

      expect(repo.lookups, [(input, 'ঢাকা')]);
      expect(tester.takeException(), isNull);
    });
  }

  test('live repository sends Bangla input to the RPC unmodified', () async {
    final bodies = <Object?>[];
    final client = buildClient((request) async {
      bodies.add(jsonDecode(request.body));
      return (
        status: 200,
        body: {
          'match_source': 'not_found',
          'normalized_case_number': 'BB-9999/2026',
          'public_records': <Object?>[],
          'suggested_case_type': 'bail',
        },
      );
    });
    await signIn(client);

    final result = await SupabaseAdvocateDiscoveryRepository(client)
        .lookupCaseByNumber(caseNumber: 'বিবি-৯৯৯৯/২০২৬', district: 'ঢাকা');

    expect(bodies, [
      {
        'p_case_number': 'বিবি-৯৯৯৯/২০২৬',
        'p_district': 'ঢাকা',
        'p_court': null,
      },
    ]);
    expect(result.suggestedCaseType, 'bail');
  });

  for (final language in ['bn', 'en']) {
    testWidgets('scope notice fits 360px at textScale 2.0 ($language)', (
      tester,
    ) async {
      await pumpApp(
        tester,
        role: UserRole.client,
        language: language,
        textScale: 2.0,
        surface: const Size(360, 4800),
      );
      await _openLookup(tester);

      final l10n = lookupAppLocalizations(Locale(language));
      expect(find.text(l10n.caseLookupScopeNotice), findsOneWidget);
      expect(find.byType(CaseNavLeadingButton), findsOneWidget);
      expect(find.byType(GoHomeActionButton), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byType(TextField).first, 'BB-2201/2026');
      await tester.tap(find.byType(AppButton).first);
      await settle(tester);
      expect(find.text(l10n.applicableLawsTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
