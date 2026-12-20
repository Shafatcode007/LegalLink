import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/config.dart';
import '../domain/app_user.dart';
import '../../cases/data/sources/offline_store.dart';
import '../domain/repositories/auth_repository.dart';
import '../domain/user_role.dart';

const String kAndroidOAuthRedirectUrl = 'com.legallink.app://login-callback';

String toE164(String input) {
  final digits = input.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('880')) return '+$digits';
  if (digits.startsWith('0')) return '+88$digits';
  return '+880$digits';
}

class SupabaseAuthRepository
    implements
        AuthRepository,
        AuthSessionChanges,
        AuthSessionSignedIn,
        GoogleAuthRepository,
        EmailPasswordAuthRepository {
  SupabaseAuthRepository(
    this._client, {
    this.beforeSignOut,
    String? functionsBaseUrl,
    http.Client? transport,
  }) : _functionsBaseUrlOverride = functionsBaseUrl,
       _transport = transport ?? http.Client();

  final Future<void> Function()? beforeSignOut;
  final SupabaseClient _client;
  final String? _functionsBaseUrlOverride;
  final http.Client _transport;

  String get _functionsBaseUrl =>
      _functionsBaseUrlOverride ?? '${AppConfig.supabaseUrl}/functions/v1';

  @override
  Stream<void> get signedIn => _client.auth.onAuthStateChange
      .where(
        (event) =>
            event.event == AuthChangeEvent.signedIn && event.session != null,
      )
      .map((_) {});

  @override
  Stream<void> get signedOut => _client.auth.onAuthStateChange
      .where((event) => event.event == AuthChangeEvent.signedOut)
      .map((_) {});

  @override
  Future<void> sendOtp(String phone) async {
    final e164 = toE164(phone);
    final resp = await _transport.post(
      Uri.parse('$_functionsBaseUrl/send-otp'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'phone': e164}),
    );
    if (resp.statusCode == 429) {
      throw const AuthFailure('Too many requests. Try again later.');
    }
    if (resp.statusCode != 200) {
      throw const AuthFailure('Failed to send OTP');
    }
  }

  @override
  Future<void> verifyOtp({required String phone, required String otp}) async {
    final e164 = toE164(phone);
    final resp = await _transport.post(
      Uri.parse('$_functionsBaseUrl/verify-otp'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'phone': e164, 'otp': otp}),
    );
    if (resp.statusCode == 401) {
      throw const AuthFailure('Invalid OTP');
    }
    if (resp.statusCode == 410) {
      throw const AuthFailure('OTP expired');
    }
    if (resp.statusCode != 200) {
      throw const AuthFailure('Failed to verify OTP');
    }
  }

  @override
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
    required bool createAccount,
  }) async {
    try {
      if (createAccount) {
        await _client.auth.signUp(email: email.trim(), password: password);
      } else {
        await _client.auth.signInWithPassword(
          email: email.trim(),
          password: password,
        );
      }
    } on AuthException catch (error) {
      throw AuthFailure(error.message);
    }
  }

  @override
  Future<void> signInWithGoogle() async {
    try {
      final launched = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : kAndroidOAuthRedirectUrl,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
      if (!launched) throw const AuthFailure('Google sign-in is not available');
    } on AuthException catch (error) {
      throw AuthFailure(error.message);
    }
  }

  @override
  Future<String?> getVerifiedPhone() async {
    final user = _client.auth.currentUser;
    final phone = user?.phone;
    if (phone != null && phone.isNotEmpty) return phone;
    final email = user?.email;
    return (email != null && email.isNotEmpty) ? email : null;
  }

  @override
  Future<void> signUp({required String email, required String password}) async {
    await _client.auth.signUp(email: email, password: password);
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (error) {
      throw AuthFailure(error.message);
    }
  }

  @override
  Future<void> completeSignup({
    required UserRole role,
    required String fullName,
    required String language,
    required String phone,
  }) async {
    await _client.rpc(
      'complete_signup',
      params: {
        'p_role': role.value,
        'p_full_name': fullName.trim(),
        'p_language': language,
      },
    );
    await _client.auth.refreshSession();
  }

  @override
  Future<AppUser?> getCurrentUser() async {
    final id = _client.auth.currentUser?.id;
    if (id == null) return null;
    final profiles = await OfflineStore(id).fetch(
      "profile",
      () async => _client
          .from('profiles')
          .select('id,phone,full_name,language,role')
          .eq('id', id),
    );
    if (profiles.isEmpty || _client.auth.currentUser?.id != id) {
      return null;
    }
    final row = profiles.single;
    final role = switch (row['role']) {
      'client' => UserRole.client,
      'advocate' => UserRole.advocate,
      'admin' => UserRole.admin,
      _ => throw const AuthFailure('Unsupported account'),
    };
    final rawPhone = (row['phone'] as String?)?.trim() ?? '';
    final phone = rawPhone.isEmpty || rawPhone.contains('@')
        ? ''
        : (rawPhone.startsWith('+') ? rawPhone : '+$rawPhone');
    return AppUser(
      id: row['id'] as String,
      phone: phone,
      email: _client.auth.currentUser?.email?.trim() ?? '',
      fullName: row['full_name'] as String,
      language: row['language'] as String,
      role: role,
    );
  }

  @override
  Future<void> signOut() async {
    try {
      await beforeSignOut?.call();
    } finally {
      await _client.auth.signOut();
    }
  }
}
