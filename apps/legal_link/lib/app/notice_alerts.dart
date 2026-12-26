import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/core/ordered_query.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/domain/user_role.dart';
import '../features/auth/presentation/providers/auth_controller.dart';
import '../features/cases/domain/notice_alerts.dart';
import 'config.dart';

const _options = FirebaseOptions(
  apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
  appId: String.fromEnvironment('FIREBASE_APP_ID'),
  messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
  projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
);
const _vapid = String.fromEnvironment('FIREBASE_VAPID_KEY');
bool get configured => [
  _options.apiKey,
  _options.appId,
  _options.messagingSenderId,
  _options.projectId,
  if (kIsWeb) _vapid,
].every((s) => s.isNotEmpty);

final noticeMessenger = GlobalKey<ScaffoldMessengerState>();
final noticeSessionProvider = Provider<NoticeSession?>((ref) {
  if (!AppConfig.useSupabaseAuth) {
    return null;
  }
  final user = ref.watch(authControllerProvider.select((s) => s.user));
  if (user?.role != UserRole.client) {
    return null;
  }
  final session = NoticeSession(Supabase.instance.client, user!.id);
  ref.onDispose(session.close);
  session.start();
  return session;
});

class NoticeSession implements NoticeAlerts {
  NoticeSession(this.db, this.uid);
  final SupabaseClient db;
  final String uid;
  Timer? timer;
  StreamSubscription<String>? tokens;
  StreamSubscription<RemoteMessage>? messages;
  final events = StreamController<String>.broadcast();
  final seen = <String>{};
  String? registeredToken;
  bool leaving = false;
  bool loading = false;
  bool initial = true;
  bool get active =>
      !leaving && !events.isClosed && db.auth.currentUser?.id == uid;
  @override
  Stream<String> get changes => events.stream;
  @override
  bool get available => configured;

  void start() {
    poll();
    timer = Timer.periodic(const Duration(seconds: 30), (_) => poll());
    if (configured) {
      register(false);
    }
  }

  Future<void> poll() async {
    if (loading || !active) {
      return;
    }
    loading = true;
    try {
      final rows = await db
          .from('notifications')
          .select('payload')
          .eq('user_id', uid)
          .eq('kind', 'summary.published')
          .orderBy('created_at.desc')
          .limit(20)
          .timeout(const Duration(seconds: 12));
      for (final row in rows.reversed) {
        final payload = row['payload'];
        if (payload is Map) {
          receive(payload, silent: initial);
        }
      }
      initial = false;
    } catch (_) {
      // Retry on the next interval after the network returns.
    } finally {
      loading = false;
    }
  }

  void receive(Map data, {bool silent = false}) {
    final id = data['summary_id'];
    final caseId = data['case_id'];
    if (!active ||
        id is! String ||
        caseId is! String ||
        !seen.add(id) ||
        silent) {
      return;
    }
    events.add(caseId);
    noticeMessenger.currentState?.showSnackBar(
      const SnackBar(content: Text('নতুন আইনি নোটিশ প্রকাশিত হয়েছে।')),
    );
  }

  @override
  Future<bool> enable() => register(true);
  Future<bool> register(bool request) async {
    if (!configured || !active) {
      return false;
    }
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: _options);
      }
      final fcm = FirebaseMessaging.instance;
      final settings = request
          ? await fcm.requestPermission()
          : await fcm.getNotificationSettings();
      if (!active ||
          settings.authorizationStatus != AuthorizationStatus.authorized) {
        return false;
      }
      messages ??= FirebaseMessaging.onMessage.listen(
        (message) => receive(message.data),
      );
      // profiles.fcm_token and the sender require an FCM token, not a Firebase installation ID.
      // ignore: deprecated_member_use
      tokens ??= fcm.onTokenRefresh.listen(
        (token) => save(token),
        onError: (Object _) {},
      );
      final script = Uri.base
          .resolve('firebase-messaging-sw.js')
          .replace(
            queryParameters: {
              'apiKey': _options.apiKey,
              'appId': _options.appId,
              'messagingSenderId': _options.messagingSenderId,
              'projectId': _options.projectId,
            },
          );
      // Retain token registration until the sender supports installation IDs.
      // ignore: deprecated_member_use
      final token = await fcm.getToken(
        vapidKey: kIsWeb ? _vapid : null,
        serviceWorkerScriptPath: kIsWeb ? script.toString() : null,
      );
      return token != null && await save(token);
    } catch (_) {
      return false;
    }
  }

  Future<bool> save(String token) async {
    if (!active) {
      return false;
    }
    try {
      final row = await db
          .from('profiles')
          .update({
            'fcm_token': token,
            'fcm_updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', uid)
          .select('id')
          .maybeSingle();
      if (row != null) {
        registeredToken = token;
      }
      return row != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> detach() async {
    leaving = true;
    final token = registeredToken;
    if (token == null) {
      return;
    }
    try {
      await db
          .from('profiles')
          .update({
            'fcm_token': null,
            'fcm_updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', uid)
          .eq('fcm_token', token)
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Signing out must still work offline.
    }
    try {
      // Invalidate the same legacy FCM token used by the sender.
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken().timeout(
        const Duration(seconds: 4),
      );
    } catch (_) {
      // Token deletion requires network access.
    }
  }

  void close() {
    timer?.cancel();
    tokens?.cancel();
    messages?.cancel();
    events.close();
  }
}
