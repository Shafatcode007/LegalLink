import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/domain/user_role.dart';
import '../features/auth/presentation/providers/auth_controller.dart';
import '../features/auth/presentation/screens/otp_screen.dart';
import '../features/auth/presentation/screens/phone_screen.dart';
import '../features/auth/presentation/screens/role_selection_screen.dart';
import '../features/cases/presentation/screens/billing.dart';
import '../features/cases/presentation/screens/case_detail_screen.dart';
import '../features/cases/presentation/screens/hearing_log_screen.dart';
import '../features/checklist/presentation/screens/case_checklist_screen.dart';
import '../features/home/presentation/screens/home_screen.dart';
import '../features/onboarding/presentation/screens/minimal_profile_screen.dart';
import '../features/onboarding/presentation/screens/advocate_registration_screen.dart';
import '../features/sos/presentation/screens/sos_screen.dart';
import '../features/sos/presentation/screens/sos_broadcast_form_screen.dart';
import '../features/sos/presentation/screens/advocate_sos_inbox_screen.dart';
import '../features/admin/presentation/screens/admin_verification_queue_screen.dart';
import '../features/admin/presentation/screens/advocate_profile_view_screen.dart';
import '../features/triage/presentation/screens/triage_form_screen.dart';
import 'client_shell.dart';
import 'case_picker.dart';
import 'config.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authControllerProvider);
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
  GoRoute(path: '/login', builder: (context, state) => const PhoneScreen()),
  GoRoute(path: '/otp', builder: (context, state) => const OtpScreen()),
  GoRoute(
    path: '/role',
    builder: (context, state) => const RoleSelectionScreen(),
  ),
  GoRoute(
    path: '/profile',
    builder: (context, state) => const MinimalProfileScreen(),
  ),
  GoRoute(
    path: '/advocate-registration',
    builder: (context, state) =>
        AdvocateRegistrationScreen(userId: auth.user!.id),
  ),
  _buildShellRoute(auth),
  GoRoute(
    path: '/sos/inbox',
    builder: (context, state) => const AdvocateSosInboxScreen(),
  ),
  GoRoute(
    path: '/sos/new',
    builder: (context, state) => const SosBroadcastFormScreen(),
  ),
  GoRoute(
    path: '/admin/queue',
    builder: (context, state) => const AdminVerificationQueueScreen(),
  ),
  GoRoute(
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
    GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
    GoRoute(
      path: '/sos',
      builder: (context, state) => SosScreen(contactPhone: auth.user!.phone),
    ),
    GoRoute(
      path: '/triage',
      builder: (context, state) =>
          TriageFormScreen(caseId: state.uri.queryParameters['caseId']),
    ),
    ..._caseRoutes(auth),
  ],
);

String? _redirect(AuthState auth, String path) {
  if (auth.initializing) return path == '/login' ? null : '/login';
  if (auth.isSignedIn) return _signedInRedirect(auth, path);
  if (!auth.otpVerified) {
    final next = auth.phone == null ? '/login' : '/otp';
    return path == next ? null : next;
  }
  if (auth.role == null || !auth.roleConfirmed) {
    return path == '/role' ? null : '/role';
  }
  return path == '/profile' ? null : '/profile';
}

String? _signedInRedirect(AuthState auth, String path) {
  final role = auth.user!.role;
  if (path == '/home' || path == '/advocate/profile') return null;
  if (path == '/hearing-log' ||
      (path.startsWith('/cases/') && path.endsWith('/hearings/new'))) {
    return role == UserRole.advocate ? null : '/home';
  }
  if (path == '/triage') return role == UserRole.client ? null : '/home';
  if (role == UserRole.admin) {
    return path == '/admin/queue' ? null : '/home';
  }
  if (path == '/cases' ||
      path == '/checklist' ||
      path == '/invoices' ||
      path.startsWith('/cases/')) {
    return null;
  }
  if ((path == '/advocate-registration' || path == '/sos/inbox') &&
      role == UserRole.advocate) {
    return null;
  }
  if ((path == '/sos' || path == '/sos/new') && role == UserRole.client) {
    return null;
  }
  return '/home';
}

List<RouteBase> _caseRoutes(AuthState auth) => [
  GoRoute(
    path: '/cases',
    builder: (_, state) => CasePicker(
      checklist: state.uri.queryParameters['checklist'] == 'true',
      target: state.uri.queryParameters['target'],
    ),
  ),
  GoRoute(
    path: '/checklist',
    redirect: (_, state) => _caseQueryRedirect(state, 'checklist=true'),
    builder: (context, state) => CaseChecklistScreen(
      caseId: state.uri.queryParameters['caseId'] ?? 'CASE-2026-DHAKA-001',
    ),
  ),
  GoRoute(
    path: '/invoices',
    redirect: (_, state) => _caseQueryRedirect(state, 'target=invoices'),
    builder: (context, state) => Bills(
      state.uri.queryParameters['caseId'] ?? 'CASE-2026-DHAKA-001',
      auth.user?.role == UserRole.advocate,
    ),
  ),
  GoRoute(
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
  GoRoute(
    path: '/cases/:caseId',
    builder: (context, state) =>
        CaseDetailScreen(caseId: state.pathParameters['caseId']!),
  ),
  GoRoute(
    path: '/cases/:caseId/checklist',
    builder: (context, state) =>
        CaseChecklistScreen(caseId: state.pathParameters['caseId']!),
  ),
  GoRoute(
    path: '/cases/:caseId/hearings/new',
    builder: (context, state) =>
        HearingLogScreen(caseId: state.pathParameters['caseId']!),
  ),
];
