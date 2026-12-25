import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/core/widgets/nav_app_bar_controls.dart';
import 'package:legal_link/l10n/app_localizations.dart';

/// Navigation helper contract: Back stays visible (and deterministic) on
/// deep links with an empty router stack, Go to Home always resets to the
/// workspace home, and system back is intercepted for empty stacks.
void main() {
  GoRouter buildRouter(String initialLocation) => GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('HomeMarker')),
      ),
      GoRoute(
        path: '/cases',
        builder: (_, _) => const Scaffold(body: Text('CasesMarker')),
      ),
      GoRoute(
        path: '/cases/lookup',
        builder: (_, _) => Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: const CaseNavLeadingButton(fallbackRoute: '/cases'),
            actions: const [GoHomeActionButton(homeRoute: '/home')],
          ),
          body: BackToHomePopScope(
            fallbackRoute: '/cases',
            child: const Text('LookupMarker'),
          ),
        ),
      ),
    ],
  );

  Widget app(GoRouter router) => MaterialApp.router(
    routerConfig: router,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
  );

  testWidgets('deep link (empty stack): Back visible, routes to fallback', (
    tester,
  ) async {
    final router = buildRouter('/cases/lookup');
    addTearDown(router.dispose);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();

    expect(router.canPop(), isFalse);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byIcon(Icons.home_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/cases');
    expect(find.text('CasesMarker'), findsOneWidget);
  });

  testWidgets('deep link: Go to Home routes to /home', (tester) async {
    final router = buildRouter('/cases/lookup');
    addTearDown(router.dispose);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/home');
    expect(router.canPop(), isFalse);
  });

  testWidgets('pushed route: Back pops to the previous page', (tester) async {
    final router = buildRouter('/home');
    addTearDown(router.dispose);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();

    router.push('/cases/lookup');
    await tester.pumpAndSettle();
    expect(router.canPop(), isTrue);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/home');
    expect(find.text('HomeMarker'), findsOneWidget);
  });

  testWidgets('system back on empty stack is intercepted to fallback', (
    tester,
  ) async {
    final router = buildRouter('/cases/lookup');
    addTearDown(router.dispose);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();

    // System back flows through the router delegate's popRoute, which
    // honors the PopScope interception.
    await router.routerDelegate.popRoute();
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/cases');
  });

  testWidgets('PopScope wiring: canPop false so back never closes the app', (
    tester,
  ) async {
    final router = buildRouter('/cases/lookup');
    addTearDown(router.dispose);
    await tester.pumpWidget(app(router));
    await tester.pumpAndSettle();

    // PopScope<Object> != PopScope<dynamic> for find.byType, so match by
    // runtime type name.
    final finder = find.byWidgetPredicate(
      (w) => w.runtimeType.toString().startsWith('PopScope'),
    );
    expect(finder, findsOneWidget);
    final scope = tester.widget<PopScope>(finder);
    expect(scope.canPop, isFalse);
    expect(scope.onPopInvokedWithResult, isNotNull);
  });
}
