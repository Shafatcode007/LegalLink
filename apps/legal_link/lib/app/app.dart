import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/presentation/providers/auth_controller.dart';
import '../l10n/app_localizations.dart';
import 'router.dart';
import '../features/cases/domain/hearing_outbox.dart';
import 'theme.dart';
import 'sync_bar.dart';
import 'notice_alerts.dart';
import '../features/cases/domain/notice_alerts.dart';

class AinSohayApp extends ConsumerWidget {
  const AinSohayApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(outboxProvider);
    ref.watch(noticeAlertsProvider);
    final router = ref.watch(routerProvider);
    final auth = ref.watch(authControllerProvider);

    return MaterialApp.router(
      title: 'Ain Sohay',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(auth.language),
      routerConfig: router,
      builder: (context, child) =>
          SyncBar(router.routerDelegate.navigatorKey, child!),
      scaffoldMessengerKey: noticeMessenger,
      locale: Locale(auth.language),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
