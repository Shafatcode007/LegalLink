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

/// Optional email + password sign-in capability (live Supabase free-tier auth).
abstract interface class EmailPasswordAuthRepository {
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
    required bool createAccount,
  });
}

abstract interface class AuthRepository {
  Future<void> sendOtp(String phone);

  Future<void> verifyOtp({required String phone, required String otp});

  Future<String?> getVerifiedPhone();

  Future<void> completeSignup({
    required UserRole role,
    required String fullName,
    required String language,
  });

  Future<AppUser?> getCurrentUser();

  Future<void> signOut();
}
