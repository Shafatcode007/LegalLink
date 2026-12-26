import '../../../l10n/app_localizations.dart';

String localizedAuthError(AppLocalizations l10n, String? error) {
  switch (error) {
    case 'Session restore failed':
      return l10n.sessionRestoreError;
    case 'Unsupported account':
      return l10n.unsupportedAccount;
    case 'Phone number not found':
      return l10n.phoneNotFound;

    case 'Invalid OTP':
    case 'Exception: Invalid OTP':
      return l10n.invalidOtp;

    case 'Please select a role':
      return l10n.selectRoleError;

    case 'Please confirm your role':
      return l10n.confirmRoleError;

    case 'Email confirmation required':
      return l10n.emailConfirmationRequired;

    case 'Unable to complete profile':
      return l10n.profileCompletionError;

    case 'Failed to send OTP':
    case 'SMS provider not configured':
    case 'Failed to send verification code':
      return l10n.smsSendFailed;

    case 'Email login is available in live Supabase mode':
      return 'ইমেইল লগইন শুধুমাত্র লাইভ Supabase মোডে সক্রিয়।';

    case 'Invalid login credentials':
      return l10n.signInInvalidCredentials;
    case 'Name sign-in unavailable':
      return l10n.signInNameUnavailable;
    case 'Name sign-in rate limited':
      return l10n.signInRateLimited;
    case 'Unable to save role':
      return l10n.signInRoleSaveError;

    case 'Google sign-in is not available':
      return 'গুগল সাইন-ইন এই মুহূর্তে উপলব্ধ নয়।';

    default:
      return l10n.somethingWentWrong;
  }
}
