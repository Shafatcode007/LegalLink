import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../shared/tokens/app_colors.dart';

/// Adds workspace navigation to a page while keeping its existing route.
class WorkspaceRoute extends GoRoute {
  WorkspaceRoute({
    required super.path,
    required GoRouterWidgetBuilder builder,
    super.redirect,
  }) : super(
         builder: (context, state) => WorkspaceNavigation(
           isHome: state.uri.path == '/home',
           child: builder(context, state),
         ),
       );
}

class WorkspaceNavigation extends StatelessWidget {
  const WorkspaceNavigation({
    required this.isHome,
    required this.child,
    super.key,
  });

  final bool isHome;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    final l10n = AppLocalizations.of(context);
    final canGoBack =
        (ModalRoute.canPopOf(context) ?? false) || router.canPop();
    final buttonStyle = TextButton.styleFrom(minimumSize: const Size(48, 48));

    return Column(
      children: [
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: child,
          ),
        ),
        Material(
          color: AppColors.parchmentElevated,
          child: SafeArea(
            top: false,
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 16,
                children: [
                  TextButton.icon(
                    style: buttonStyle,
                    onPressed: canGoBack || !isHome
                        ? () => _goBack(context, router)
                        : null,
                    icon: const BackButtonIcon(),
                    label: Text(l10n.workspaceBack),
                  ),
                  TextButton.icon(
                    style: buttonStyle,
                    onPressed: isHome ? null : () => router.go('/home'),
                    icon: Icon(isHome ? Icons.home : Icons.home_outlined),
                    label: Text(l10n.workspaceHome),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _goBack(BuildContext context, GoRouter router) async {
    if (await router.routerDelegate.popRoute()) return;
    if (context.mounted && !isHome) router.go('/home');
  }
}
