import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/home/data/advocate_work_repository.dart';
import 'package:legal_link/features/home/domain/advocate_work.dart';
import 'package:legal_link/features/home/presentation/screens/advocate_dashboard.dart';
import 'package:legal_link/features/home/presentation/widgets/work_cases.dart';
import 'package:legal_link/features/onboarding/domain/advocate_application.dart';
import 'package:legal_link/features/onboarding/domain/advocate_registration.dart';
import 'package:legal_link/features/onboarding/domain/onboarding_providers.dart';
import 'package:legal_link/l10n/app_localizations.dart';

import 'support/supabase_fixture.dart';

Widget app(Widget home, {String locale = 'en'}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: Locale(locale),
  home: home,
);

void main() {
  test('Dhaka day changes at 18:00 UTC', () {
    expect(dhakaDate(DateTime.utc(2026, 1, 1, 17, 59)), '2026-01-01');
    expect(dhakaDate(DateTime.utc(2026, 1, 1, 18)), '2026-01-02');
  });
  test('work query scopes summaries to the signed-in advocate', () async {
    final fixture = SupabaseFixture(
      (request) async => [
        {
          'id': 'abc',
          'case_number': null,
          'case_type': 'family',
          'state': 'active',
          'hearings': [
            {'next_hearing_date': '2027-01-02'},
          ],
          'checklist_items': [
            {'count': 3},
          ],
          'invoices': [
            {'count': 1},
          ],
        },
        {
          'id': 'def',
          'case_type': 'bail',
          'state': 'archived',
          'hearings': [],
          'checklist_items': [],
          'invoices': [],
        },
      ],
    );
    addTearDown(fixture.client.dispose);
    await fixture.signIn();
    final repo = SupabaseAdvocateWork(fixture.client);
    await expectLater(repo.cases('other'), throwsStateError);
    final rows = await repo.cases('user-id');
    final query = fixture.requests.last.url.queryParameters;
    expect(query['advocate_id'], 'eq.user-id');
    expect(query['hearings.limit'], '1');
    expect(query['hearings.is_amended'], 'eq.false');
    expect(rows.first.reviews, 3);
    expect(rows.first.outstanding, 1);
    expect(rows.first.nextDate, '2027-01-02');
    expect(rows.last.closed, isTrue);
    expect(rows.last.reviews, 0);
  });

  testWidgets('filter cases and deep link to each case action', (tester) async {
    final paths = <String>[];
    await tester.pumpWidget(
      app(
        Scaffold(
          body: SingleChildScrollView(
            child: WorkCases(
              rows: [
                WorkCase(
                  id: 'a',
                  number: 'A1',
                  court: 'Dhaka',
                  type: 'family',
                  nextDate: dhakaDate(DateTime.now()),
                  reviews: 2,
                  outstanding: 1,
                ),
                const WorkCase(
                  id: 'b',
                  number: 'B1',
                  court: 'Sylhet',
                  type: 'labor',
                  closed: true,
                ),
              ],
              open: paths.add,
              canAccept: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('B1'), findsOneWidget);
    for (final filter in [
      'Today’s hearings · 1',
      'Checklist reviews · 2',
      'Unpaid invoices · 1',
      'Active cases · 1',
    ]) {
      await tester.tap(find.text(filter));
      await tester.pumpAndSettle();
      expect(find.text('B1'), findsNothing);
      expect(find.text('A1'), findsOneWidget);
    }
    for (final label in [
      'Add hearing note',
      'Timeline',
      'Checklist (2)',
      'Case messages',
      'Case files',
      'Invoices (1)',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
    }
    expect(paths, [
      '/cases/a/hearings/new',
      '/cases/a',
      '/cases/a/checklist',
      '/cases/a/messages',
      '/cases/a/files',
      '/invoices?caseId=a',
    ]);
  });

  for (final verified in [true, false]) {
    testWidgets(
      'dashboard shows registration and empty cases, verified=$verified',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(verified ? 1160 : 340, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              advocateApplicationProvider('user-id').overrideWith(
                (ref) async => AdvocateApplication(
                  registration: const AdvocateRegistration(
                    nid: '',
                    barCouncilNumber: '',
                    courts: [],
                    specializations: {},
                    feeMin: 0,
                    feeMax: 0,
                    languages: {},
                    sanadReference: '',
                    nidReference: '',
                  ),
                  verification: verified
                      ? AdvocateVerification.verified
                      : AdvocateVerification.pending,
                ),
              ),
              workCasesProvider('user-id').overrideWith((ref) async => []),
              workAlertsProvider('user-id').overrideWith((ref) async => 4),
            ],
            child: app(
              const AdvocateDashboard(
                user: AppUser(
                  id: 'user-id',
                  phone: '',
                  fullName: 'Advocate Test',
                  language: 'en',
                  role: UserRole.advocate,
                ),
                account: SizedBox.shrink(),
              ),
              locale: verified ? 'en' : 'bn',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            verified ? 'No cases assigned yet' : 'এখনও কোনো মামলা বরাদ্দ হয়নি',
          ),
          findsOneWidget,
        );
        expect(find.text('4'), verified ? findsOneWidget : findsNothing);
        final notices = find.text(
          verified ? 'Platform notices' : 'প্ল্যাটফর্মের বিজ্ঞপ্তি',
        );
        final cases = find.text(verified ? 'My cases' : 'আমার মামলা');
        expect(notices, findsOneWidget);
        expect(cases, findsOneWidget);
        if (verified) {
          expect(
            tester.getTopLeft(notices).dx,
            greaterThan(tester.getTopLeft(cases).dx),
          );
        } else {
          expect(
            tester.getTopLeft(notices).dy,
            lessThan(tester.getTopLeft(cases).dy),
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
