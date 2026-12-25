import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/app/workspace_navigation.dart';
import 'package:legal_link/l10n/app_localizations.dart';

GoRouter testRouter(String initialLocation) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    ShellRoute(
      builder: (_, _, child) => child,
      routes: [
        WorkspaceRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('Dashboard')),
        ),
        WorkspaceRoute(
          path: '/cases',
          builder: (_, _) => const Scaffold(body: Text('Cases')),
        ),
      ],
    ),
    WorkspaceRoute(
      path: '/registration',
      builder: (_, _) => const Scaffold(body: Text('Registration')),
    ),
  ],
);

Widget testApp(GoRouter router) => MaterialApp.router(
  routerConfig: router,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
);

void main() {
  testWidgets(
    'Back preserves the previous workspace page and Home resets the stack',
    (tester) async {
      final router = testRouter('/home');
      addTearDown(router.dispose);
      await tester.pumpWidget(testApp(router));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Back'))
            .onPressed,
        isNull,
      );
      router.push('/cases');
      await tester.pumpAndSettle();
      router.push('/registration');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Back'));
      await tester.pumpAndSettle();
      expect(find.text('Cases'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Home'));
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsOneWidget);
      expect(router.canPop(), isFalse);
    },
  );

  testWidgets('Back on a deep link with no history returns home', (
    tester,
  ) async {
    final router = testRouter('/cases');
    addTearDown(router.dispose);
    await tester.pumpWidget(testApp(router));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Back'));
    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsOneWidget);
  });
}
