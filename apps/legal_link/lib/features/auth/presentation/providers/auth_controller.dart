import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/app_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/user_role.dart';

class AuthState {
  const AuthState({
    this.phone,
    this.role,
    this.user,
    this.language = 'bn',
    this.otpVerified = false,
    this.roleConfirmed = false,
    this.loading = false,
    this.initializing = true,
    this.hasAuthSession = false,
    this.error,
  });

  final String? phone;
  final UserRole? role;
  final AppUser? user;

  /// Current UI language.
  ///
  /// Supported values:
  /// - bn = Bangla
  /// - en = English
  final String language;

  final bool otpVerified;
  final bool roleConfirmed;
  final bool loading;
  final bool initializing;
  final bool hasAuthSession;

  final String? error;

  bool get isSignedIn => user != null;

  AuthState copyWith({
    String? phone,
    UserRole? role,
    AppUser? user,
    String? language,
    bool? otpVerified,
    bool? roleConfirmed,
    bool? loading,
    bool? initializing,
    bool? hasAuthSession,
    String? error,
    bool clearError = false,
    bool clearUser = false,
    bool clearRole = false,
    bool clearPhone = false,
  }) {
    return AuthState(
      phone: clearPhone ? null : phone ?? this.phone,
      role: clearRole ? null : role ?? this.role,
      user: clearUser ? null : user ?? this.user,
      language: language ?? this.language,
      otpVerified: otpVerified ?? this.otpVerified,
      roleConfirmed: roleConfirmed ?? this.roleConfirmed,
      loading: loading ?? this.loading,
      initializing: initializing ?? this.initializing,
      hasAuthSession: hasAuthSession ?? this.hasAuthSession,
      error: clearError ? null : error ?? this.error,
    );
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  throw StateError('AuthRepository must be overridden in app/di.dart');
});

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  late final AuthRepository _repository;
  bool _completingProfile = false;

  @override
  AuthState build() {
    _repository = ref.read(authRepositoryProvider);
    if (_repository case final AuthSessionChanges changes) {
      final subscription = changes.signedOut.listen((_) {
        if (ref.mounted) state = const AuthState(initializing: false);
      });
      ref.onDispose(subscription.cancel);
    }
    if (_repository case final AuthSessionSignedIn signInEvents) {
      final subscription = signInEvents.signedIn.listen((_) {
        if (ref.mounted && !_completingProfile) {
          Future.microtask(_restoreSession);
        }
      });
      ref.onDispose(subscription.cancel);
    }

    Future.microtask(_restoreSession);

    return const AuthState();
  }

  Future<void> _restoreSession() async {
    try {
      final phone = await _repository.getVerifiedPhone();
      final user = await _repository.getCurrentUser();
      if (!ref.mounted) return;

      state = state.copyWith(
        phone: phone,
        user: user,
        role: user?.role,
        language: user?.language ?? state.language,
        otpVerified: user != null,
        roleConfirmed: user != null,
        hasAuthSession:
            user != null ||
            (_repository is AuthSessionSignedIn &&
                phone != null &&
                phone.isNotEmpty),
        initializing: false,
        clearError: true,
      );
    } catch (error) {
      if (ref.mounted) {
        state = AuthState(
          initializing: false,
          error: error is AuthFailure ? error.code : 'Session restore failed',
        );
      }
    }
  }

  Future<bool> signInWithEmailPassword({
    required String email,
    required String password,
    bool createAccount = false,
  }) async {
    final repo = _repository;
    if (repo is! EmailPasswordAuthRepository) {
      state = state.copyWith(
        error: 'Email login is available in live Supabase mode',
      );
      return false;
    }
    final emailAuth = repo as EmailPasswordAuthRepository;
    state = state.copyWith(loading: true, clearError: true);
    try {
      await emailAuth.signInWithEmailPassword(
        email: email.trim(),
        password: password,
        createAccount: createAccount,
      );
      final user = await _repository.getCurrentUser();
      if (!ref.mounted) return false;
      if (user != null) {
        _signedIn(user);
        return true;
      }
      state = state.copyWith(
        phone: email.trim(),
        otpVerified: true,
        hasAuthSession: true,
        roleConfirmed: false,
        loading: false,
        clearRole: true,
        clearUser: true,
      );
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(
          loading: false,
          error: error is AuthFailure ? error.code : error.toString(),
        );
      }
      return false;
    }
  }

  Future<bool> signInWithGoogle() async {
    final repo = _repository;
    if (repo is! GoogleAuthRepository) {
      state = state.copyWith(error: 'Google sign-in is not available');
      return false;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      await (repo as GoogleAuthRepository).signInWithGoogle();
      return await _finishOAuthSignIn();
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(
          loading: false,
          error: error is AuthFailure ? error.code : error.toString(),
        );
      }
      return false;
    }
  }

  Future<bool> _finishOAuthSignIn() async {
    final user = await _repository.getCurrentUser();
    final verified = await _repository.getVerifiedPhone();
    if (!ref.mounted) return false;
    if (user != null) {
      _signedIn(user);
      return true;
    }
    state = verified != null && verified.isNotEmpty
        ? state.copyWith(
            phone: verified,
            otpVerified: true,
            hasAuthSession: true,
            roleConfirmed: false,
            loading: false,
            clearRole: true,
            clearUser: true,
          )
        : state.copyWith(loading: false);
    return true;
  }

  void selectRole(UserRole role) {
    state = state.copyWith(role: role, roleConfirmed: false, clearError: true);
  }

  void confirmRole() {
    if (state.role == null) {
      state = state.copyWith(error: 'Please select a role');

      return;
    }

    state = state.copyWith(roleConfirmed: true, clearError: true);
  }

  /// Changes the current UI language.
  ///
  /// This immediately updates the app locale through AinSohayApp.
  void setLanguage(String language) {
    if (language != 'bn' && language != 'en') {
      return;
    }

    state = state.copyWith(language: language, clearError: true);
  }

  Future<bool> completeProfile({
    required String email,
    required String password,
    required String fullName,
    required String language,
    String? phone,
    UserRole? signupRole,
  }) async {
    final role = signupRole ?? state.role;

    if (role == null || role == UserRole.admin) {
      state = state.copyWith(error: 'Please select a role');
      return false;
    }

    if (signupRole == null && !state.roleConfirmed) {
      state = state.copyWith(error: 'Please confirm your role');
      return false;
    }

    return _completeProfileSession(
      email,
      password,
      fullName,
      language,
      phone,
      role,
    );
  }

  Future<bool> _completeProfileSession(
    String email,
    String password,
    String fullName,
    String language,
    String? phone,
    UserRole role,
  ) async {
    if (_completingProfile) return false;
    _completingProfile = true;
    var hasSession = state.hasAuthSession;
    state = state.copyWith(loading: true, role: role, clearError: true);

    try {
      if (!hasSession) {
        await _repository.signUp(email: email, password: password);
        hasSession = true;
      }
      await _createProfileRpc(role, fullName, language, phone);

      final user = await _repository.getCurrentUser();
      if (!ref.mounted) return false;

      if (user == null) {
        state = state.copyWith(
          loading: false,
          hasAuthSession: hasSession,
          roleConfirmed: hasSession,
          error: 'Unable to complete profile',
        );
        return false;
      }

      _signedIn(user);
      return true;
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(
          loading: false,
          hasAuthSession: hasSession,
          roleConfirmed: hasSession,
          error: error.toString(),
        );
      }
      return false;
    } finally {
      _completingProfile = false;
    }
  }

  Future<void> _createProfileRpc(
    UserRole role,
    String fullName,
    String language,
    String? phone,
  ) async {
    await _repository.completeSignup(
      role: role,
      fullName: fullName,
      language: language,
      phone: phone,
    );
  }

  /// Sign up with email + password (creates Supabase Auth session).
  Future<bool> signUp({required String email, required String password}) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _repository.signUp(email: email, password: password);
      final user = await _repository.getCurrentUser();
      if (user != null) {
        _signedIn(user);
      } else {
        state = state.copyWith(
          phone: email.trim(),
          otpVerified: true,
          loading: false,
          hasAuthSession: true,
        );
      }
      return true;
    } catch (error) {
      state = state.copyWith(loading: false, error: error.toString());
      return false;
    }
  }

  /// Sign in with email + password.
  Future<bool> signIn({required String email, required String password}) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _repository.signIn(email: email, password: password);
      final user = await _repository.getCurrentUser();
      if (user != null) {
        _signedIn(user);
      } else {
        state = state.copyWith(
          phone: email.trim(),
          otpVerified: true,
          loading: false,
          hasAuthSession: true,
        );
      }
      return true;
    } catch (error) {
      state = state.copyWith(loading: false, error: error.toString());
      return false;
    }
  }

  void _signedIn(AppUser user) {
    state = state.copyWith(
      user: user,
      phone: user.phone,
      role: user.role,
      language: user.language,
      otpVerified: true,
      roleConfirmed: true,
      hasAuthSession: true,
      loading: false,
      clearError: true,
    );
  }

  Future<void> signOut() async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      await _repository.signOut();
      if (ref.mounted) state = const AuthState(initializing: false);
    } catch (_) {
      if (ref.mounted) {
        state = state.copyWith(loading: false, error: 'Sign out failed');
      }
    }
  }
}
