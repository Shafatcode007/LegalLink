import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_localizations.dart';
import '../../shared/widgets/min_tap_target.dart';

/// AppBar leading Back button that is ALWAYS visible, even when the
/// screen was reached with `context.go(...)` / deep link and the router
/// stack is empty (GoRouter hides the default back button there).
///
/// [fallbackRoute] is the deterministic destination when there is nothing
/// to pop (e.g. `/cases` for case screens, `/home` for discovery screens).
/// Outside a GoRouter tree (direct-pump test harnesses) the button stays
/// visible but inert — same defensive pattern as the screens' own
/// `GoRouter.maybeOf` navigation.
class CaseNavLeadingButton extends StatelessWidget {
  const CaseNavLeadingButton({required this.fallbackRoute, super.key});

  final String fallbackRoute;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final router = GoRouter.maybeOf(context);
    return MinTapTarget(
      child: IconButton(
        tooltip: l10n.workspaceBack,
        icon: const Icon(Icons.arrow_back),
        onPressed: router == null
            ? null
            : () {
                if (router.canPop()) {
                  router.pop();
                } else {
                  router.go(fallbackRoute);
                }
              },
      ),
    );
  }
}

/// AppBar action that deterministically returns to the workspace home
/// (`/home` renders the client home or the advocate dashboard per role).
class GoHomeActionButton extends StatelessWidget {
  const GoHomeActionButton({required this.homeRoute, super.key});

  final String homeRoute;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final router = GoRouter.maybeOf(context);
    return MinTapTarget(
      child: IconButton(
        tooltip: l10n.workspaceHome,
        icon: const Icon(Icons.home_outlined),
        onPressed: router == null ? null : () => router.go(homeRoute),
      ),
    );
  }
}

/// Wraps a screen so the Android system back button never closes the app
/// from a non-home route: with an empty router stack the pop is intercepted
/// and the user is sent to [fallbackRoute]; with history the normal pop
/// proceeds. Outside a GoRouter tree the child renders untouched.
class BackToHomePopScope extends StatelessWidget {
  const BackToHomePopScope({
    required this.fallbackRoute,
    required this.child,
    super.key,
  });

  final String fallbackRoute;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return child;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (router.canPop()) {
          router.pop();
        } else {
          router.go(fallbackRoute);
        }
      },
      child: child,
    );
  }
}
