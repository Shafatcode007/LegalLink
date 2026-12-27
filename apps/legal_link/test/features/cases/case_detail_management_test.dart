import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/advocate_discovery/data/repositories/mock_advocate_discovery_repository.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_search_filter.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/public_advocate.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/cases/data/repositories/stub_case_repository.dart';
import 'package:legal_link/features/cases/domain/entities/case_advocate_management.dart';
import 'package:legal_link/features/cases/domain/entities/case_detail.dart';
import 'package:legal_link/features/cases/domain/case_file_delivery.dart';
import 'package:legal_link/features/cases/presentation/screens/billing.dart';
import 'package:legal_link/features/cases/presentation/screens/case_detail_screen.dart';
import 'package:legal_link/l10n/app_localizations.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

class _BrokenDirectory extends MockAdvocateDiscoveryRepository {
  @override
  Future<List<PublicAdvocate>> searchAdvocates(AdvocateSearchFilter filter) =>
      Future.error(StateError('network_offline'));
}

/// Client Case Detail: fee-gated Remove/Change Lawyer, export dossier
/// sheet, deep-link Back/Home visibility, and advocate-view isolation.
void main() {
  const caseId = '33333333-3333-3333-3333-333333333301';

  WidgetFakeAuthRepository fakeAuthRepo(UserRole role, String language) {
    return WidgetFakeAuthRepository()
      ..verifiedPhone = '+8801700000001'
      ..currentUser = AppUser(
        id: 'test-user',
        phone: '+8801700000001',
        fullName: role == UserRole.client ? 'ক্লায়েন্ট ক' : 'এডভোকেট রহমান',
        language: language,
        role: role,
      );
  }

  CaseDetail ownedCase({
    String? advocateId = 'adv-1',
    CaseLifecycleState state = CaseLifecycleState.active,
  }) => CaseDetail(
    id: caseId,
    clientId: 'test-user',
    caseNumber: 'GR-9/2026',
    caseType: 'bail',
    advocateId: advocateId,
    advocateName: 'এডভোকেট রহমান',
    advocateVerified: advocateId != null,
    court: 'Dhaka CMM Court 1',
    district: 'Dhaka',
    state: state,
  );

  Future<void> pumpApp(
    WidgetTester tester, {
    required UserRole role,
    required StubCaseRepository caseRepo,
    CaseFileDelivery? delivery,
    MockAdvocateDiscoveryRepository? directory,
    String language = 'bn',
    double textScale = 1.0,
    Size surface = const Size(1000, 2400),
  }) async {
    tester.view.physicalSize = surface;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        ...createDiOverrides(
          advocateDiscoveryRepository:
              directory ?? MockAdvocateDiscoveryRepository(),
          caseRepository: caseRepo,
          caseFileDelivery: delivery,
        ),
        appModeProvider.overrideWithValue(AppMode.demo),
        authRepositoryProvider.overrideWithValue(fakeAuthRepo(role, language)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: const AinSohayApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void goTo(WidgetTester tester, String location) {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AinSohayApp)),
    );
    container.read(routerProvider).go(location);
  }

  GoRouter routerAt(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(AinSohayApp)))
          .read(routerProvider);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
    }
  }

  /// AppBar-scoped icon finders: the PR #84 workspace bottom bar also
  /// renders arrow_back / home_outlined, so scope to the AppBar subtree.
  Finder appBarIcon(WidgetTester tester, IconData icon) =>
      find.descendant(of: find.byType(AppBar), matching: find.byIcon(icon));

  Future<void> openCase(
    WidgetTester tester, {
    required StubCaseRepository caseRepo,
    CaseFileDelivery? delivery,
    MockAdvocateDiscoveryRepository? directory,
    String language = 'bn',
    double textScale = 1.0,
    Size surface = const Size(1000, 2400),
    UserRole role = UserRole.client,
  }) async {
    await pumpApp(
      tester,
      role: role,
      caseRepo: caseRepo,
      delivery: delivery,
      directory: directory,
      language: language,
      textScale: textScale,
      surface: surface,
    );
    goTo(tester, '/cases/$caseId');
    await settle(tester);
  }

  StubCaseRepository repoFor(
    CaseAdvocateFeeStatus fee, {
    CaseLifecycleState caseState = CaseLifecycleState.active,
  }) => StubCaseRepository(
    initialCases: {caseId: ownedCase(state: caseState)},
    feeStatuses: {caseId: fee},
  );

  const allPaidFee = CaseAdvocateFeeStatus(
    caseId: caseId,
    hasAdvocate: true,
    advocateId: 'adv-1',
    advocateDisplayName: 'এডভোকেট রহমান',
    paidInvoiceCount: 1,
    paidTotal: 1150,
    feeStatus: CaseFeeStatus.allPaid,
    canRemove: true,
  );

  const caseNotOpenFee = CaseAdvocateFeeStatus(
    caseId: caseId,
    hasAdvocate: true,
    advocateId: 'adv-1',
    advocateDisplayName: 'এডভোকেট রহমান',
    paidInvoiceCount: 1,
    paidTotal: 1150,
    feeStatus: CaseFeeStatus.allPaid,
    canRemove: false,
    blockingReason: 'case_not_open',
  );

  const unpaidFee = CaseAdvocateFeeStatus(
    caseId: caseId,
    hasAdvocate: true,
    advocateId: 'adv-1',
    advocateDisplayName: 'এডভোকেট রহমান',
    unpaidInvoiceCount: 2,
    unpaidTotal: 2300,
    feeStatus: CaseFeeStatus.unpaidFees,
    canRemove: false,
    blockingReason: 'unpaid_advocate_fees',
  );

  testWidgets(
    'client owner: management section shows advocate + fee badge + both actions',
    (tester) async {
      await openCase(tester, caseRepo: repoFor(allPaidFee));

      expect(find.byType(CaseDetailScreen), findsOneWidget);
      expect(find.text('আইনজীবী ব্যবস্থাপনা'), findsOneWidget);
      expect(find.text('বর্তমান আইনজীবী: এডভোকেট রহমান'), findsOneWidget);
      expect(find.text('ফি পরিশোধিত'), findsOneWidget);
      expect(find.text('আইনজীবী পরিবর্তন'), findsOneWidget);
      expect(find.text('আইনজীবী সরান'), findsOneWidget);
      // Deep-link back + home controls (AppBar-scoped).
      expect(appBarIcon(tester, Icons.arrow_back), findsOneWidget);
      expect(appBarIcon(tester, Icons.home_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '360px @ textScale 2.0: zero overflow on the fixed AppBar + section',
    (tester) async {
      await openCase(
        tester,
        caseRepo: repoFor(allPaidFee),
        textScale: 2.0,
        surface: const Size(360, 900),
      );

      expect(appBarIcon(tester, Icons.arrow_back), findsOneWidget);
      expect(appBarIcon(tester, Icons.home_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'closed case: hides Change/Remove/Find CTAs, shows locked note, keeps Download/Share',
    (tester) async {
      await openCase(
        tester,
        caseRepo: repoFor(caseNotOpenFee, caseState: CaseLifecycleState.closed),
      );

      // Localized read-only note replaces every lawyer-change CTA.
      expect(
        find.text(
          'বন্ধ বা আর্কাইভড মামলায় আইনজীবী নিয়োগ পরিবর্তন করা যাবে না।',
        ),
        findsOneWidget,
      );
      expect(find.text('আইনজীবী সরান'), findsNothing);
      expect(find.text('আইনজীবী পরিবর্তন'), findsNothing);
      expect(find.text('আইনজীবী খুঁজুন / নিয়োগ করুন'), findsNothing);
      // Download/Share + bills stay accessible on a closed case.
      expect(find.text('মামলার বিবরণ ডাউনলোড / শেয়ার করুন'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'archived case: locked note + zero overflow at textScale 2.0 / 360px',
    (tester) async {
      await openCase(
        tester,
        caseRepo: repoFor(
          caseNotOpenFee,
          caseState: CaseLifecycleState.archived,
        ),
        textScale: 2.0,
        surface: const Size(360, 900),
      );

      expect(
        find.text(
          'বন্ধ বা আর্কাইভড মামলায় আইনজীবী নিয়োগ পরিবর্তন করা যাবে না।',
        ),
        findsOneWidget,
      );
      expect(find.text('আইনজীবী সরান'), findsNothing);
      expect(find.text('আইনজীবী পরিবর্তন'), findsNothing);
      expect(find.text('আইনজীবী খুঁজুন / নিয়োগ করুন'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unpaid fees block removal with a View Invoices CTA', (
    tester,
  ) async {
    await openCase(tester, caseRepo: repoFor(unpaidFee));

    await tester.tap(find.text('আইনজীবী সরান'));
    await settle(tester);

    expect(find.text('আগে ফি পরিশোধ করুন'), findsOneWidget);
    expect(find.textContaining('অপরিশোধিত বিল'), findsWidgets);
    expect(find.text('বিল দেখুন / পরিশোধ করুন'), findsOneWidget);

    await tester.tap(find.text('বিল দেখুন / পরিশোধ করুন'));
    await settle(tester);

    // The client invoice surface is the pushed Bills screen (the
    // /invoices route is advocate-gated in router.dart).
    expect(find.byType(Bills), findsOneWidget);
    expect(find.text('বিল ও পরিশোধ'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'all_paid: acknowledgment-gated removal updates the UI to unassigned',
    (tester) async {
      final repo = repoFor(allPaidFee);
      await openCase(tester, caseRepo: repo);

      await tester.tap(find.text('আইনজীবী সরান'));
      await settle(tester);

      expect(find.text('এই মামলা থেকে আইনজীবী সরাবেন?'), findsOneWidget);
      expect(find.textContaining('সমস্ত বিল পরিশোধিত'), findsOneWidget);

      // Confirm is gated on the acknowledgment checkbox.
      final confirm = find.widgetWithText(TextButton, 'নিশ্চিত করুন');
      expect(tester.widget<TextButton>(confirm).onPressed, isNull);

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(confirm).onPressed, isNotNull);

      await tester.tap(confirm);
      await settle(tester);

      // Post-removal: unassigned state with the Find/Assign CTA.
      expect(find.text('আইনজীবী খুঁজুন / নিয়োগ করুন'), findsWidgets);
      expect(find.text('আইনজীবী সরান'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'change lawyer: after confirmation the directory opens with requestCaseId',
    (tester) async {
      await openCase(tester, caseRepo: repoFor(allPaidFee));

      await tester.tap(find.text('আইনজীবী পরিবর্তন'));
      await settle(tester);

      expect(find.text('এই মামলার আইনজীবী পরিবর্তন করবেন?'), findsOneWidget);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'নিশ্চিত করুন'));
      await settle(tester);

      final uri = routerAt(tester).state.uri;
      expect(uri.path, '/advocates');
      expect(uri.queryParameters['requestCaseId'], caseId);
      expect(tester.takeException(), isNull);
    },
  );

  PublicAdvocate bailAdvocate(String id) => PublicAdvocate(
    id: id,
    fullName: 'Advocate $id',
    specializations: const ['bail'],
  );

  for (final language in ['bn', 'en']) {
    final l10n = lookupAppLocalizations(Locale(language));

    testWidgets('change lawyer warns when only the current one fits '
        '($language)', (tester) async {
      final repo = repoFor(allPaidFee);
      await openCase(
        tester,
        caseRepo: repo,
        directory: MockAdvocateDiscoveryRepository(
          advocates: [bailAdvocate('adv-1')],
        ),
        language: language,
        textScale: 2.0,
        surface: const Size(360, 6000),
      );
      await tester.tap(find.text(l10n.changeLawyerAction));
      await settle(tester);
      expect(find.text(l10n.noReplacementWarning), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Backing out keeps the lawyer.
      await tester.tap(find.widgetWithText(TextButton, l10n.cancelAction));
      await settle(tester);
      expect(find.text(l10n.changeLawyerAction), findsOneWidget);
      expect(routerAt(tester).state.uri.path, '/cases/$caseId');
    });

    testWidgets('change lawyer warns when the check fails ($language)', (
      tester,
    ) async {
      await openCase(
        tester,
        caseRepo: repoFor(allPaidFee),
        directory: _BrokenDirectory(),
        language: language,
      );
      await tester.tap(find.text(l10n.changeLawyerAction));
      await settle(tester);
      expect(find.text(l10n.replacementCheckFailedWarning), findsOneWidget);
    });
  }

  testWidgets('no warning when another advocate fits, or when only removing', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('bn'));
    await openCase(
      tester,
      caseRepo: repoFor(allPaidFee),
      directory: MockAdvocateDiscoveryRepository(
        advocates: [bailAdvocate('adv-1'), bailAdvocate('adv-2')],
      ),
    );
    for (final action in [l10n.changeLawyerAction, l10n.removeLawyerAction]) {
      await tester.tap(find.text(action));
      await settle(tester);
      expect(find.byType(CheckboxListTile), findsOneWidget);
      expect(find.text(l10n.noReplacementWarning), findsNothing);
      expect(find.text(l10n.replacementCheckFailedWarning), findsNothing);
      await tester.tap(find.widgetWithText(TextButton, l10n.cancelAction));
      await settle(tester);
    }
  });

  testWidgets('advocate view never shows Remove/Change or export controls', (
    tester,
  ) async {
    await openCase(
      tester,
      caseRepo: repoFor(allPaidFee),
      role: UserRole.advocate,
    );

    expect(find.text('আইনজীবী ব্যবস্থাপনা'), findsNothing);
    expect(find.text('আইনজীবী সরান'), findsNothing);
    expect(find.text('আইনজীবী পরিবর্তন'), findsNothing);
    expect(find.text('মামলার বিবরণ ডাউনলোড / শেয়ার করুন'), findsNothing);
    // Back/Home still present for the advocate (AppBar-scoped).
    expect(appBarIcon(tester, Icons.arrow_back), findsOneWidget);
    expect(appBarIcon(tester, Icons.home_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('export sheet: toggles + HTML download via delivery adapter', (
    tester,
  ) async {
    final delivery = _RecordingDelivery();
    await openCase(tester, caseRepo: repoFor(allPaidFee), delivery: delivery);

    await tester.tap(find.text('মামলার বিবরণ ডাউনলোড / শেয়ার করুন'));
    await settle(tester);

    expect(find.text('মামলার ডসিয়ার'), findsOneWidget);
    expect(find.text('শুনানির ইতিহাস'), findsOneWidget);
    expect(find.text('ফি ক্লিয়ারেন্স'), findsOneWidget);
    expect(find.text('প্রযোজ্য আইন'), findsOneWidget);
    expect(find.text('HTML ডসিয়ার ডাউনলোড'), findsOneWidget);
    expect(find.text('টেক্সট সারাংশ শেয়ার'), findsOneWidget);
    expect(find.text('সারাংশ কপি'), findsOneWidget);

    await tester.tap(find.text('HTML ডসিয়ার ডাউনলোড'));
    await settle(tester);

    expect(delivery.deliveredFiles, hasLength(1));
    expect(delivery.deliveredFiles.single, endsWith('.html'));
    expect(delivery.deliveredFiles.single, startsWith('legallink_case_'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('export summary copy uses the clipboard adapter', (tester) async {
    final delivery = _RecordingDelivery();
    await openCase(tester, caseRepo: repoFor(allPaidFee), delivery: delivery);

    await tester.tap(find.text('মামলার বিবরণ ডাউনলোড / শেয়ার করুন'));
    await settle(tester);
    await tester.tap(find.text('সারাংশ কপি'));
    await settle(tester);

    expect(delivery.copiedTexts, hasLength(1));
    expect(delivery.copiedTexts.single, contains('LegalLink'));
    expect(tester.takeException(), isNull);
  });
}

class _RecordingDelivery implements CaseFileDelivery {
  final deliveredFiles = <String>[];
  final copiedTexts = <String>[];

  @override
  Future<void> deliverFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    deliveredFiles.add(fileName);
  }

  @override
  Future<void> shareText(String text) async {
    copiedTexts.add(text);
  }

  @override
  Future<void> copyToClipboard(String text) async {
    copiedTexts.add(text);
  }
}
