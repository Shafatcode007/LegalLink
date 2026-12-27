import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/admin/presentation/screens/admin_cases_screen.dart';
import '../features/admin/presentation/screens/admin_directory.dart';
import '../features/admin/presentation/screens/workspace_notices.dart';
import '../features/admin/presentation/screens/admin_verification_queue_screen.dart';
import '../features/admin/presentation/screens/advocate_profile_view_screen.dart';
import '../features/advocate_discovery/presentation/screens/advocate_profile_screen.dart';
import '../features/advocate_discovery/presentation/screens/advocates_screen.dart';
import '../features/advocate_discovery/presentation/screens/case_lookup_screen.dart';
import '../features/advocate_discovery/presentation/screens/new_case_screen.dart';
import '../features/advocate_requests/presentation/screens/incoming_requests_screen.dart';
import '../features/auth/domain/user_role.dart';
import '../features/auth/presentation/providers/auth_controller.dart';
import '../features/auth/presentation/screens/email_sign_in_screen.dart';
import '../features/auth/presentation/screens/email_sign_up_screen.dart';
import '../features/auth/presentation/screens/role_selection_screen.dart';
import '../features/cases/presentation/screens/billing.dart';
import '../features/cases/presentation/screens/case_detail_screen.dart';
import '../features/cases/presentation/screens/case_messages_screen.dart';
import '../features/documents/presentation/screens/case_files_screen.dart';
import '../features/cases/presentation/screens/hearing_log_screen.dart';
import '../features/checklist/presentation/screens/case_checklist_screen.dart';
import '../features/home/presentation/screens/home_screen.dart';
import '../features/onboarding/presentation/screens/minimal_profile_screen.dart';
import '../features/onboarding/presentation/screens/advocate_registration_screen.dart';
import '../features/sos/presentation/screens/sos_screen.dart';
import '../features/sos/presentation/screens/advocate_sos_inbox_screen.dart';
import '../features/triage/presentation/screens/triage_form_screen.dart';
import 'client_shell.dart';
import 'case_picker.dart';
import 'config.dart';
import 'workspace_navigation.dart';

final routerProvider = Provider<GoRouter>((ref) {
  ref.watch(
    authControllerProvider.select(
      (state) => (
        state.initializing,
        state.user,
        state.hasAuthSession,
        state.roleConfirmed,
      ),
    ),
  );
  final auth = ref.read(authControllerProvider);
  final router = GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      final redirect = _redirect(auth, state.uri.path);
      if (redirect != null || !AppConfig.useSupabaseAuth) return redirect;
      final id =
          state.pathParameters['caseId'] ?? state.uri.queryParameters['caseId'];
      if (id != null &&
          !RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$')
              .hasMatch(id)) {
        return '/home';
      }
      return null;
    },
    routes: _buildRoutes(auth),
  );
  ref.onDispose(router.dispose);
  return router;
});

List<RouteBase> _buildRoutes(AuthState auth) => [
  GoRoute(
    path: '/login',
    builder: (context, state) => const EmailSignInScreen(),
  ),
  GoRoute(
    path: '/sign-up',
    builder: (context, state) => const EmailSignUpScreen(),
  ),
  GoRoute(
    path: '/role',
    builder: (context, state) => const RoleSelectionScreen(),
  ),
  GoRoute(
    path: '/profile',
    builder: (context, state) => const MinimalProfileScreen(),
  ),
  WorkspaceRoute(
    path: '/advocate-registration',
    builder: (context, state) =>
        AdvocateRegistrationScreen(userId: auth.user!.id),
  ),
  _buildShellRoute(auth),
  ..._adminWorkspaceRoutes(),
  WorkspaceRoute(
    path: '/sos/inbox',
    builder: (context, state) => const AdvocateSosInboxScreen(),
  ),
  WorkspaceRoute(
    path: '/advocate/requests',
    builder: (context, state) => const IncomingRequestsScreen(),
  ),
  // The old broadcast form cannot send a live SOS; /sos can.
  GoRoute(path: '/sos/new', redirect: (_, _) => '/sos'),
  WorkspaceRoute(
    path: '/admin/queue',
    builder: (context, state) => const AdminVerificationQueueScreen(),
  ),
  WorkspaceRoute(
    path: '/advocate/profile',
    builder: (context, state) =>
        AdvocateProfileViewScreen(advocateId: auth.user!.id),
  ),
];

ShellRoute _buildShellRoute(AuthState auth) => ShellRoute(
  builder: (context, state, child) => auth.user?.role == UserRole.client
      ? ClientShell(
          phone: auth.user!.phone,
          expanded: state.uri.path == '/sos',
          child: child,
        )
      : child,
  routes: [
    WorkspaceRoute(
      path: '/home',
      builder: (context, state) => const HomeScreen(),
    ),
    WorkspaceRoute(
      path: '/sos',
      builder: (context, state) => SosScreen(contactPhone: auth.user!.phone),
    ),
    WorkspaceRoute(
      path: '/triage',
      builder: (context, state) =>
          TriageFormScreen(caseId: state.uri.queryParameters['caseId']),
    ),
    WorkspaceRoute(
      path: '/advocates',
      builder: (context, state) {
        final query = state.uri.queryParameters;
        final requestCaseId = query['requestCaseId'];
        if (requestCaseId != null && requestCaseId.isNotEmpty) {
          return CaseAdvocatesScreen(caseId: requestCaseId);
        }
        return AdvocatesScreen(
          initialType: query['type'],
          initialDistrict: query['district'],
          initialCourt: query['court'],
        );
      },
    ),
    WorkspaceRoute(
      path: '/advocates/:advocateId',
      builder: (context, state) => AdvocateProfileScreen(
        advocateId: state.pathParameters['advocateId']!,
      ),
    ),
    ..._caseRoutes(auth),
  ],
);

String? _redirect(AuthState auth, String path) {
  if (auth.initializing) return path == '/login' ? null : '/login';
  if (auth.hasAuthSession) {
    // User has a valid Supabase Auth session (email/password or Google OAuth).
    if (auth.user == null) {
      // Signed in but no profile yet.
      if (auth.roleConfirmed) {
        // Role confirmed → go to profile completion.
        return path == '/profile' ? null : '/profile';
      } else {
        // Role not confirmed yet → role selection.
        return path == '/role' ? null : '/role';
      }
    }
    // Has profile → role-based routing.
    return _redirectWithProfile(auth, path);
  }
  // Not signed in → login or sign-up are allowed; everything else redirects to login.
  if (path == '/login' || path == '/sign-up') return null;
  return '/login';
}

String? _redirectWithProfile(AuthState auth, String path) {
  if (path.startsWith('/cases/') && path.endsWith('/hearings/new')) {
    return auth.user!.role == UserRole.advocate ? null : '/home';
  }
  if (path == '/home') return null;
  if (path == '/triage' && auth.user!.role != UserRole.client) return '/home';
  if (path == '/invoices' && auth.user!.role == UserRole.advocate) {
    return null;
  }
  if (path == '/hearing-log' && auth.user!.role == UserRole.advocate) {
    return null;
  }
  if (auth.user!.role == UserRole.admin) {
    if (path == '/cases' ||
        path.startsWith('/cases/') ||
        path == '/checklist') {
      return '/home';
    }
  }
  if (path == '/cases' ||
      path == '/triage' ||
      path == '/checklist' ||
      path.startsWith('/cases/')) {
    return null;
  }
  if ((path == '/advocate-registration' || path == '/sos/inbox') &&
      auth.user!.role == UserRole.advocate) {
    return null;
  }
  if (path == '/sos' && auth.user!.role == UserRole.client) return null;
  if (path == '/sos/new' && auth.user!.role == UserRole.client) return null;
  if (path == '/platform-notices') {
    return auth.user!.role == UserRole.admin ? '/home' : null;
  }
  if (path.startsWith('/admin/')) {
    return auth.user!.role == UserRole.admin ? null : '/home';
  }
  if (path == '/advocate/profile') return null;
  if ((path == '/advocates' || path.startsWith('/advocates/')) &&
      auth.user!.role == UserRole.client) {
    return null;
  }
  if (path == '/advocate/requests' && auth.user!.role == UserRole.advocate) {
    return null;
  }
  return '/home';
}

List<RouteBase> _caseRoutes(AuthState auth) => [
  WorkspaceRoute(
    path: '/cases',
    builder: (_, state) => CasePicker(
      checklist: state.uri.queryParameters['checklist'] == 'true',
      target: state.uri.queryParameters['target'],
    ),
  ),
  WorkspaceRoute(
    path: '/checklist',
    redirect: (_, state) => _caseQueryRedirect(state, 'checklist=true'),
    builder: (context, state) => CaseChecklistScreen(
      caseId: state.uri.queryParameters['caseId'] ?? 'CASE-2026-DHAKA-001',
    ),
  ),
  WorkspaceRoute(
    path: '/invoices',
    redirect: (_, state) => _caseQueryRedirect(state, 'target=invoices'),
    builder: (context, state) => Bills(
      state.uri.queryParameters['caseId'] ?? 'CASE-2026-DHAKA-001',
      auth.user?.role == UserRole.advocate,
    ),
  ),
  WorkspaceRoute(
    path: '/hearing-log',
    redirect: (_, state) => _caseQueryRedirect(state, 'target=hearing-log'),
    builder: (context, state) => HearingLogScreen(
      caseId: state.uri.queryParameters['caseId'] ?? 'CASE-2026-DHAKA-001',
    ),
  ),
  ..._caseDetailRoutes(),
];

String? _caseQueryRedirect(GoRouterState state, String query) =>
    AppConfig.useSupabaseAuth &&
        !state.uri.queryParameters.containsKey('caseId')
    ? '/cases?$query'
    : null;

List<RouteBase> _caseDetailRoutes() => [
  // STRICTLY before /cases/:caseId so "new" and "lookup" are never
  // swallowed as an invalid :caseId UUID by the redirect guard above.
  WorkspaceRoute(
    path: '/cases/lookup',
    builder: (context, state) => const CaseLookupScreen(),
  ),
  WorkspaceRoute(
    path: '/cases/new',
    builder: (context, state) => NewCaseScreen(
      // Pre-fill from the lookup flow. NOTE: deliberately NOT a bare
      // `caseId` param — the live-mode UUID guard in `redirect` scans
      // `?caseId=` and would bounce non-UUID values to /home (PR #81).
      initialCaseNumber: state.uri.queryParameters['caseNumber'],
      initialCaseType: state.uri.queryParameters['type'],
      initialDistrict: state.uri.queryParameters['district'],
      initialCourt: state.uri.queryParameters['court'],
    ),
  ),
  WorkspaceRoute(
    path: '/cases/:caseId',
    builder: (context, state) =>
        CaseDetailScreen(caseId: state.pathParameters['caseId']!),
  ),
  WorkspaceRoute(
    path: '/cases/:caseId/messages',
    builder: (_, state) => CaseMessagesScreen(
      key: ValueKey(state.pathParameters['caseId']),
      caseId: state.pathParameters['caseId']!,
    ),
  ),
  _caseFilesRoute(),
  WorkspaceRoute(
    path: '/cases/:caseId/checklist',
    builder: (context, state) =>
        CaseChecklistScreen(caseId: state.pathParameters['caseId']!),
  ),
  WorkspaceRoute(
    path: '/cases/:caseId/hearings/new',
    builder: (context, state) =>
        HearingLogScreen(caseId: state.pathParameters['caseId']!),
  ),
];

RouteBase _caseFilesRoute() => WorkspaceRoute(
  path: '/cases/:caseId/files',
  builder: (_, state) => CaseFilesScreen(
    key: ValueKey(state.pathParameters['caseId']),
    caseId: state.pathParameters['caseId']!,
  ),
);

List<RouteBase> _adminWorkspaceRoutes() => [
  WorkspaceRoute(
    path: '/admin/cases',
    builder: (_, _) => const AdminCasesScreen(),
  ),
  WorkspaceRoute(
    path: '/admin/clients',
    builder: (_, _) => const AdminDirectory(advocates: false),
  ),
  WorkspaceRoute(
    path: '/admin/advocates',
    builder: (_, _) => const AdminDirectory(advocates: true),
  ),
  WorkspaceRoute(
    path: '/admin/notices',
    builder: (_, _) => const WorkspaceNotices(sent: true),
  ),
  WorkspaceRoute(
    path: '/platform-notices',
    builder: (_, _) => const WorkspaceNotices(sent: false),
  ),
];
