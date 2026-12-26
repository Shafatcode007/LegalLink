import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/app/app.dart';
import 'package:legal_link/app/di.dart';
import 'package:legal_link/app/router.dart';
import 'package:legal_link/core/app_mode.dart';
import 'package:legal_link/features/auth/domain/app_user.dart';
import 'package:legal_link/features/auth/domain/user_role.dart';
import 'package:legal_link/features/auth/presentation/providers/auth_controller.dart';
import 'package:legal_link/features/home/presentation/screens/home_screen.dart';
import 'package:legal_link/features/sos/data/local_sos_repository.dart';
import 'package:legal_link/features/sos/domain/sos_providers.dart'
    as client_sos;
import 'package:legal_link/features/sos/presentation/screens/sos_broadcast_form_screen.dart';
import 'package:legal_link/features/sos/presentation/screens/sos_screen.dart';

import '../../auth_flow_widget_test.dart' show WidgetFakeAuthRepository;

void main() {
  for (final (role, target) in [
    (UserRole.client, SosScreen),
    (UserRole.advocate, HomeScreen),
  ]) {
    testWidgets('/sos/new sends ${role.name} to $target', (tester) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = WidgetFakeAuthRepository()
        ..verifiedPhone = '+8801700000001'
        ..currentUser = AppUser(
          id: 'user-id',
          phone: '+8801700000001',
          fullName: 'Test',
          language: 'en',
          role: role,
        );
      final container = ProviderContainer(
        overrides: [
          ...createDiOverrides(),
          appModeProvider.overrideWithValue(AppMode.demo),
          authRepositoryProvider.overrideWithValue(auth),
          client_sos.sosRepositoryProvider.overrideWithValue(
            LocalSosRepository(),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AinSohayApp(),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      container.read(routerProvider).go('/sos/new');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(target), findsOneWidget);
      expect(find.byType(SosBroadcastFormScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
