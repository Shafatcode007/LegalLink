import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/app_user.dart';
import '../../cases/data/sources/offline_store.dart';
import '../domain/repositories/auth_repository.dart';
import '../domain/user_role.dart';

String toE164(String input) {
  final digits = input.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('880')) return '+$digits';
  if (digits.startsWith('0')) return '+88$digits';
  return '+880$digits';
}

const String kAndroidOAuthRedirectUrl =
    'com.legallink.legal_link://login-callback';

class SupabaseAuthRepository
    implements
        AuthRepository,
        AuthSessionChanges,
        AuthSessionSignedIn,
        EmailPasswordAuthRepository,
        GoogleAuthRepository {
  SupabaseAuthRepository(this._client, {this.beforeSignOut});
  final Future<void> Function()? beforeSignOut;
  final SupabaseClient _client;

  @override
  Stream<void> get signedOut => _client.auth.onAuthStateChange
      .where((event) => event.event == AuthChangeEvent.signedOut)
      .map((_) {});

  @override
  Stream<void> get signedIn => _client.auth.onAuthStateChange
      .where((event) => event.event == AuthChangeEvent.signedIn)
      .map((_) {});

  @override
  Future<void> sendOtp(String phone) async {
    final e164 = toE164(phone);
    await _client.auth.signInWithOtp(phone: e164);
  }

  @override
  Future<void> verifyOtp({required String phone, required String otp}) async {
    try {
      await _client.auth.verifyOTP(
        phone: toE164(phone),
        token: otp,
        type: OtpType.sms,
      );
    } on AuthException catch (error) {
      if (error.code == 'otp_expired' || error.code == 'otp_disabled') {
        throw const AuthFailure('Invalid OTP');
      }
      rethrow;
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
      await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : kAndroidOAuthRedirectUrl,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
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
  Future<void> completeSignup({
    required UserRole role,
    required String fullName,
    required String language,
  }) async {
    // Phone is resolved by complete_signup from auth.users, never from Flutter.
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
    final phone = rawPhone.isEmpty
        ? (_client.auth.currentUser?.email ?? '')
        : (rawPhone.startsWith('+') || rawPhone.contains('@')
              ? rawPhone
              : '+$rawPhone');
    return AppUser(
      id: row['id'] as String,
      phone: phone,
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
