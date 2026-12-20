import '../app_user.dart';
import '../user_role.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.code);
  final String code;
  @override
  String toString() => code;
}

abstract interface class AuthSessionChanges {
  Stream<void> get signedOut;
}

/// Optional stream fired when an external OAuth redirect completes sign-in.
abstract interface class AuthSessionSignedIn {
  Stream<void> get signedIn;
}

/// Optional email + password sign-in capability (W5+W6 auth).
abstract interface class EmailPasswordAuthRepository {
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
    required bool createAccount,
  });
}

/// Optional Google OAuth sign-in capability (Web + Android deep-link).
abstract interface class GoogleAuthRepository {
  Future<void> signInWithGoogle();
}

abstract interface class AuthRepository {
  Future<void> sendOtp(String phone);

  Future<void> verifyOtp({required String phone, required String otp});

  Future<String?> getVerifiedPhone();

  Future<void> signUp({required String email, required String password});

  Future<void> signIn({required String email, required String password});

  /// Sign in with Google via Supabase OAuth (web view redirect).
  Future<void> signInWithGoogle();

  Future<void> completeSignup({
    required UserRole role,
    required String fullName,
    required String language,
    required String phone,
  });

  Future<AppUser?> getCurrentUser();

  Future<void> signOut();
}
