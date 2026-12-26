import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/app_user.dart';
import '../../cases/data/sources/offline_store.dart';
import '../domain/repositories/auth_repository.dart';
import '../domain/user_role.dart';

const String kAndroidOAuthRedirectUrl = 'com.legallink.app://login-callback';

class SupabaseAuthRepository
    implements
        AuthRepository,
        AuthSessionChanges,
        AuthSessionSignedIn,
        GoogleAuthRepository,
        EmailPasswordAuthRepository,
        SavedSignupRepository {
  SupabaseAuthRepository(this._client, {this.beforeSignOut, this.nameLoginUrl});

  final Future<void> Function()? beforeSignOut;
  final Uri? nameLoginUrl;
  final SupabaseClient _client;
  static const _roleKey = 'legallink_onboarding_role';
  static const _nameKey = 'legallink_onboarding_name';
  static const _languageKey = 'legallink_onboarding_language';

  ({String id, Future<AppUser?> result})? _loadingProfile;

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
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
    required bool createAccount,
  }) async {
    try {
      if (createAccount) {
        await signUp(email: email, password: password);
      } else {
        await signIn(email: email, password: password);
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
    final result = await _client.auth.signUp(
      email: email.trim(),
      password: password,
    );
    if (result.session == null) {
      throw const AuthFailure('Email confirmation required');
    }
  }

  @override
  Future<void> signUpWithProfile({
    required String email,
    required String password,
    required UserRole role,
    required String fullName,
    required String language,
  }) async {
    final result = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {
        _roleKey: role.value,
        _nameKey: fullName.trim(),
        _languageKey: language,
      },
    );
    if (result.session == null) {
      throw const AuthFailure('Email confirmation required');
    }
  }

  @override
  UserRole? get pendingRole =>
      switch (_client.auth.currentUser?.userMetadata?[_roleKey]) {
        'client' => UserRole.client,
        'advocate' => UserRole.advocate,
        _ => null,
      };

  @override
  Future<void> saveRole(UserRole role) async {
    await _client.auth.updateUser(UserAttributes(data: {_roleKey: role.value}));
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    final identity = email.trim();
    try {
      if (identity.contains('@')) {
        await _client.auth.signInWithPassword(
          email: identity,
          password: password,
        );
      } else {
        await _signInByName(identity, password);
      }
    } on AuthException catch (error) {
      throw AuthFailure(error.message);
    }
  }

  Future<void> _signInByName(String name, String password) async {
    final url = nameLoginUrl;
    if (url == null) throw const AuthFailure('Name sign-in unavailable');
    final response = await http
        .post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'name': name, 'password': password}),
        )
        .timeout(const Duration(seconds: 15));
    switch (response.statusCode) {
      case 200:
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        await _client.auth.setSession(data['refresh_token'] as String);
      case 400 || 401:
        throw const AuthFailure('Invalid login credentials');
      case 429:
        throw const AuthFailure('Name sign-in rate limited');
      default:
        throw const AuthFailure('Name sign-in unavailable');
    }
  }

  @override
  Future<void> completeSignup({
    required UserRole role,
    required String fullName,
    required String language,
    String? phone,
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
    final pending = _loadingProfile;
    if (pending?.id == id) return pending!.result;
    final result = _loadProfile(id);
    _loadingProfile = (id: id, result: result);
    try {
      return await result;
    } finally {
      if (identical(_loadingProfile?.result, result)) _loadingProfile = null;
    }
  }

  Future<AppUser?> _loadProfile(String id) async {
    var profiles = await _readProfiles(id);
    if (_client.auth.currentUser?.id != id) return null;
    final metadata = _client.auth.currentUser?.userMetadata;
    final role = pendingRole;
    final name = metadata?[_nameKey];
    if (profiles.isEmpty &&
        role != null &&
        name is String &&
        name.trim().isNotEmpty) {
      await completeSignup(
        role: role,
        fullName: name,
        language: metadata?[_languageKey] == 'en' ? 'en' : 'bn',
      );
      profiles = await _readProfiles(id);
      if (profiles.isEmpty && _client.auth.currentUser?.id == id) {
        throw const AuthFailure('Unable to complete profile');
      }
    }
    if (profiles.isEmpty || _client.auth.currentUser?.id != id) return null;
    return _mapProfile(profiles.single);
  }

  Future<List<Map<String, dynamic>>> _readProfiles(String id) =>
      OfflineStore(id).fetch(
        "profile",
        () async => _client
            .from('profiles')
            .select('id,phone,full_name,language,role')
            .eq('id', id),
      );

  AppUser _mapProfile(Map<String, dynamic> row) {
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
