import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/repositories/auth_repository.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/auth/presentation/screens/email_sign_in_screen.dart';
import 'package:legal_link/features/auth/presentation/screens/email_sign_up_screen.dart';
import 'package:legal_link/features/auth/presentation/screens/role_selection_screen.dart';
import 'package:legal_link/features/home/presentation/screens/home_screen.dart';
import 'package:legal_link/features/onboarding/presentation/screens/minimal_profile_screen.dart';
import 'package:legal_link/l10n/app_localizations.dart';
import 'package:legal_link/features/home/presentation/widgets/dashboard_notices.dart';
import 'package:legal_link/shared/shared.dart';

class WidgetFakeAuthRepository
    implements
        AuthRepository,
        EmailPasswordAuthRepository,
        GoogleAuthRepository {
  String? verifiedPhone;
  AppUser? currentUser;

  @override
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
    required bool createAccount,
  }) async {
    verifiedPhone = email.trim();
  }

  @override
  Future<void> signInWithGoogle() async {
    verifiedPhone = 'google.client@legallink.app';
  }

  @override
  Future<void> signUp({required String email, required String password}) async {
    verifiedPhone = email;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    verifiedPhone = email;
  }

  @override
  Future<String?> getVerifiedPhone() async {
    return verifiedPhone;
  }

  @override
  Future<void> completeSignup({
    required UserRole role,
    required String fullName,
    required String language,
    String? phone,
  }) async {
    final phoneToUse = phone != null && phone.isNotEmpty
        ? phone
        : verifiedPhone;

    if (phoneToUse == null || phoneToUse.isEmpty) {
      throw Exception('Phone not verified');
    }

    currentUser = AppUser(
      id: 'widget-user',
      phone: phoneToUse,
      fullName: fullName,
      language: language,
      role: role,
    );
  }

  @override
  Future<AppUser?> getCurrentUser() async {
    return currentUser;
  }

  @override
  Future<void> signOut() async {
    verifiedPhone = null;
    currentUser = null;
  }
}

class SignupEventRepository extends WidgetFakeAuthRepository
    implements AuthSessionSignedIn {
  final events = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get signedIn => events.stream;

  @override
  Future<void> signUp({required String email, required String password}) async {
    await super.signUp(email: email, password: password);
    events.add(null);
  }
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();

  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
      disableAnimations: true,
    );
  });
  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .clearAccessibilityFeaturesTestValue();
  });
  for (final role in [UserRole.client, UserRole.advocate]) {
    testWidgets('email signup creates a ${role.name} profile', (tester) async {
      final repository = SignupEventRepository();
      addTearDown(repository.events.close);
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AinSohayApp(),
        ),
      );
      await tester.pumpAndSettle();
      container.read(routerProvider).push('/sign-up');
      await tester.pumpAndSettle();
      final signup = find.byType(EmailSignUpScreen);
      final l10n = AppLocalizations.of(tester.element(signup));
      final fields = find.descendant(
        of: signup,
        matching: find.byType(TextFormField),
      );
      for (final (index, value) in [
        (0, 'New Account'),
        (1, 'signup@example.com'),
        (2, 'longer-test-password'),
      ]) {
        await tester.ensureVisible(fields.at(index));
        await tester.enterText(fields.at(index), value);
      }
      if (role == UserRole.advocate) {
        await tapVisible(
          tester,
          find.byType(DropdownButtonFormField<UserRole>),
        );
        await tester.tap(find.text(l10n.advocateRole).last);
        await tester.pumpAndSettle();
      }
      await tapVisible(
        tester,
        find.widgetWithText(AppButton, l10n.createAccount),
      );
      expect(repository.currentUser?.role, role);
      expect(repository.currentUser?.fullName, 'New Account');
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(DashboardNotices), findsOneWidget);
    });
  }

  testWidgets('new protected deep links wait for session restoration', (
    tester,
  ) async {
    final repository = WidgetFakeAuthRepository();
    final container = ProviderContainer(
      overrides: [authRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider);
    router.go('/advocate-registration');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const AinSohayApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(EmailSignInScreen), findsOneWidget);
    container.read(routerProvider).go('/sos');
    await tester.pumpAndSettle();
    expect(find.byType(EmailSignInScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('client completes full auth onboarding and logout flow', (
    tester,
  ) async {
    final repository = WidgetFakeAuthRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
        child: const AinSohayApp(),
      ),
    );

    await tester.pumpAndSettle();

    // -------------------------------------------------
    // EMAIL SIGN IN
    // -------------------------------------------------

    expect(find.byType(EmailSignInScreen), findsOneWidget);

    final emailField = find.byType(TextFormField).at(0);
    final passwordField = find.byType(TextFormField).at(1);

    await tester.enterText(emailField, 'akib@example.com');
    await tester.enterText(passwordField, 'password123');
    await tester.pump();

    final signInButton = find.byType(AppButton).first;

    await tapVisible(tester, signInButton);

    // -------------------------------------------------
    // ROLE
    // -------------------------------------------------

    expect(find.byType(RoleSelectionScreen), findsOneWidget);

    final clientRole = find.text(
      '\u0995\u09cd\u09b2\u09be\u09af\u09bc\u09c7\u09a8\u09cd\u099f',
    );

    await tester.ensureVisible(clientRole);
    await tester.pumpAndSettle();
    await tester.tap(clientRole);
    await tester.pump();

    final continueButton = find.byType(AppButton).first;
    await tapVisible(tester, continueButton);

    // -------------------------------------------------
    // PROFILE
    // -------------------------------------------------

    expect(find.byType(MinimalProfileScreen), findsOneWidget);

    final nameField = find.byType(TextFormField).first;
    await tester.enterText(nameField, 'Akib Hassan');
    await tester.pump();

    final saveButton = find.byType(AppButton).first;
    await tapVisible(tester, saveButton);

    // -------------------------------------------------
    // HOME
    // -------------------------------------------------

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Akib Hassan'), findsOneWidget);
    expect(find.text('ইমেইল'), findsOneWidget);
    expect(find.text('akib@example.com'), findsOneWidget);
    expect(find.text('মোবাইল'), findsNothing);
    expect(repository.currentUser!.phone, isEmpty);
    expect(repository.currentUser, isNotNull);
    expect(repository.currentUser!.role, UserRole.client);
    expect(repository.currentUser!.language, 'bn');

    // -------------------------------------------------
    // LOGOUT
    // -------------------------------------------------

    final homeL10n = AppLocalizations.of(
      tester.element(find.byType(HomeScreen)),
    );
    final logoutButton = find.widgetWithText(AppButton, homeL10n.signOut);
    await tapVisible(tester, logoutButton);

    expect(find.byType(EmailSignInScreen), findsOneWidget);
    expect(repository.currentUser, isNull);
  });

  testWidgets('client signs in via Continue with Google into onboarding', (
    tester,
  ) async {
    final repository = WidgetFakeAuthRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
        child: const AinSohayApp(),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.byType(EmailSignInScreen)),
    );
    final googleBtn = find.text(
      '${l10n.signInWithGoogle} · ${l10n.signInWithGoogleBn}',
    );
    await tapVisible(tester, googleBtn);

    expect(find.byType(RoleSelectionScreen), findsOneWidget);
    expect(repository.verifiedPhone, 'google.client@legallink.app');
  });
}
