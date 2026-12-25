import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/advocate_discovery/domain/entities/legal_statute.dart';
import 'package:legal_link/features/advocate_discovery/presentation/widgets/applicable_laws_section.dart';
import 'package:legal_link/features/triage/data/citation_parse.dart';
import 'package:legal_link/features/triage/data/summary_draft_mapper.dart';
import 'package:legal_link/features/triage/data/triage_result_mapper.dart';
import 'package:legal_link/features/triage/domain/entities/triage.dart';
import 'package:legal_link/features/triage/presentation/widgets/triage_result_view.dart';
import 'package:legal_link/l10n/app_localizations.dart';

const _launcherChannel = MethodChannel('plugins.flutter.io/url_launcher');

LegalStatuteRef _law({
  int actId = 75,
  String title = 'The Code of Criminal Procedure, 1898',
  bool review = false,
}) => LegalStatuteRef(
  actId: actId,
  title: title,
  year: 1898,
  language: 'en',
  needs2026Review: review,
  amendmentNoteBn: review ? 'অধ্যাদেশ, ২০২৫ দ্বারা সংশোধিত।' : null,
  noteEn: 'Governs bail applications.',
  noteBn: 'জামিন আবেদন পরিচালনা করে।',
  sourceUrl: 'https://bdlaws.minlaw.gov.bd/act-print-$actId.html',
  sourceAttribution: 'bdlaws.minlaw.gov.bd (metadata index)',
);

Widget _harness(Widget child, {double textScale = 1.0}) => MaterialApp(
  // Pin Bangla like the signed-in product default (bare MaterialApp would
  // fall back to English and the BN-string assertions would miss).
  locale: const Locale('bn'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (context, inner) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      disableAnimations: true,
      textScaler: TextScaler.linear(textScale),
    ),
    child: inner!,
  ),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

Future<void> pumpView(
  WidgetTester tester, {
  required List<LegalStatuteRef> citations,
  double textScale = 1.0,
  Size surface = const Size(1000, 2400),
}) async {
  tester.view.physicalSize = surface;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final result = TriageResult(
    caseType: 'criminal',
    urgency: 'high',
    overviewBn: 'ওভারভিউ।',
    actionsBn: ['পদক্ষেপ'],
    checklist: const [],
    questionsToAskLawyerBn: const [],
    disclaimerBn: canonicalDisclaimerBn,
    model: 'gemini-3.5-flash-lite',
    promptVersion: 'triage_v1',
    citations: citations,
  );
  await tester.pumpWidget(
    _harness(
      TriageResultView(result: result, onOpenChecklist: () {}, onReset: () {}),
      textScale: textScale,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
  });
  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .clearAccessibilityFeaturesTestValue();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_launcherChannel, null);
  });

  group('citation parsing (data layer)', () {
    test('legacy payloads without citations map to empty lists', () {
      final triage = triageResultFromJson({
        'case_type': 'bail',
        'urgency': 'high',
        'overview_bn': 'o',
        'actions_bn': <String>[],
        'checklist': <Map<String, dynamic>>[],
        'disclaimer_bn': 'd',
        'model': 'template',
        'prompt_version': 'triage_v1',
        'cached': false,
      });
      expect(triage.citations, isEmpty);

      final draft = summaryDraftFromJson({
        'draft_bn': 'খসড়া',
        'model': 'template',
        'prompt_version': 'summary_v1',
        'tokens': 0,
        'fallback_used': true,
        'disclaimer_bn': 'x',
      });
      expect(draft.citations, isEmpty);
    });

    test('populated citations map onto LegalStatuteRef entities', () {
      final triage = triageResultFromJson({
        'case_type': 'labor',
        'urgency': 'medium',
        'overview_bn': 'o',
        'actions_bn': <String>[],
        'checklist': <Map<String, dynamic>>[],
        'disclaimer_bn': 'd',
        'model': 'mock',
        'prompt_version': 'triage_v1',
        'cached': false,
        'citations': [
          {
            'act_id': 952,
            'title': 'বাংলাদেশ শ্রম আইন, ২০০৬',
            'year': 2006,
            'language': 'bn',
            'needs_2026_review': true,
            'note_bn': 'মজুরি ও শিল্প-সম্পর্ক।',
            'source_url': 'https://bdlaws.minlaw.gov.bd/act-print-952.html',
            'source_attribution': 'bdlaws.minlaw.gov.bd (metadata index)',
          },
        ],
      });
      expect(triage.citations, hasLength(1));
      expect(triage.citations.single.actId, 952);
      expect(triage.citations.single.needs2026Review, isTrue);
      expect(
        triage.citations.single.sourceUrl,
        'https://bdlaws.minlaw.gov.bd/act-print-952.html',
      );

      final draft = summaryDraftFromJson({
        'draft_bn': 'খসড়া',
        'model': 'm',
        'prompt_version': 'v',
        'tokens': 1,
        'fallback_used': false,
        'disclaimer_bn': 'x',
        'citations': [
          {
            'act_id': 11,
            'title': 'The Penal Code, 1860',
            'year': 1860,
            'source_url': 'https://bdlaws.minlaw.gov.bd/act-print-11.html',
          },
        ],
      });
      expect(draft.citations.single.title, 'The Penal Code, 1860');
    });

    test('malformed entries are skipped, valid ones survive', () {
      final laws = parseCitations([
        {'act_id': 11, 'title': 'T', 'year': 1860}, // missing url → skipped
        'not-a-map',
        {
          'act_id': 75,
          'title': 'CrPC',
          'year': 1898,
          'source_url': 'https://bdlaws.minlaw.gov.bd/act-print-75.html',
        },
      ]);
      expect(laws.map((l) => l.actId), [75]);
      expect(parseCitations(null), isEmpty);
      expect(parseCitations('nope'), isEmpty);
    });
  });

  group('triage result rendering', () {
    testWidgets('statutes section hidden for legacy (empty citations)', (
      tester,
    ) async {
      await pumpView(tester, citations: const []);
      expect(find.text('প্রযোজ্য আইনসমূহ'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tiles, review badge and disclaimer render when populated', (
      tester,
    ) async {
      await pumpView(tester, citations: [_law(review: true)]);
      expect(find.text('প্রযোজ্য আইনসমূহ'), findsOneWidget);
      expect(
        find.text('The Code of Criminal Procedure, 1898, 1898'),
        findsOneWidget,
      );
      // Locale-bn tile renders the Bangla note (entity picker falls back
      // to EN only when the BN note is absent).
      expect(find.text('জামিন আবেদন পরিচালনা করে।'), findsOneWidget);
      expect(find.text('2026 যাচাই বাকি'), findsOneWidget);
      expect(find.text('অধ্যাদেশ, ২০২৫ দ্বারা সংশোধিত।'), findsOneWidget);
      expect(
        find.textContaining('সর্বশেষ সমন্বিত পাঠ যাচাই করুন'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping a tile opens bdlaws via url_launcher', (tester) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_launcherChannel, (call) async {
            calls.add(call);
            return true;
          });
      await pumpView(tester, citations: [_law()]);
      await tester.tap(find.text('The Code of Criminal Procedure, 1898, 1898'));
      await tester.pumpAndSettle();
      expect(calls, isNotEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('launch failure degrades to the Bangla snackbar', (
      tester,
    ) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_launcherChannel, (call) async => false);
      await pumpView(tester, citations: [_law()]);
      await tester.tap(find.text('The Code of Criminal Procedure, 1898, 1898'));
      await tester.pumpAndSettle();
      expect(
        find.text('লিংক খোলা যায়নি — bdlaws.minlaw.gov.bd-এ সরাসরি যান।'),
        findsOneWidget,
      );
    });

    testWidgets('textScale 2.0 / 360px renders without overflow', (
      tester,
    ) async {
      await pumpView(
        tester,
        citations: [
          _law(
            title: 'নারী ও শিশু নির্যাতন দমন (সংশোধন) অধ্যাদেশ, an extremely long title that must wrap',
          ),
          _law(actId: 952, title: 'বাংলাদেশ শ্রম আইন, ২০০৬', review: true),
        ],
        textScale: 2.0,
        surface: const Size(360, 3600),
      );
      expect(find.text('প্রযোজ্য আইনসমূহ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('standalone list component (notice-editor reuse)', () {
    testWidgets('ApplicableLawsList renders header+tiles+disclaimer', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(ApplicableLawsList(laws: [_law()], topSpacing: 16)),
      );
      await tester.pumpAndSettle();
      expect(find.text('প্রযোজ্য আইনসমূহ'), findsOneWidget);
      expect(find.text('2026 যাচাই বাকি'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
