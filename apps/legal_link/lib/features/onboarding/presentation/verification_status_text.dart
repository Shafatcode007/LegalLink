import '../../../l10n/app_localizations.dart';
import '../domain/advocate_application.dart';

/// Status line for an advocate who cannot take cases yet; null once verified.
String? verificationStatusText(
  AppLocalizations l10n,
  AdvocateApplication? application,
) {
  if (application == null) return l10n.registrationNotSubmitted;
  final reason = application.rejectionReason?.trim() ?? '';
  return switch (application.verification) {
    AdvocateVerification.verified => null,
    AdvocateVerification.pending => l10n.verificationPending,
    AdvocateVerification.rejected when reason.isNotEmpty =>
      '${l10n.registrationRejected}\n'
          '${l10n.registrationRejectionReason(reason)}',
    AdvocateVerification.rejected => l10n.registrationRejected,
  };
}
