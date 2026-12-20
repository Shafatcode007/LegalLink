import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/shared/shared.dart';
import 'package:legal_link/shared/widgets/auth_page_frame.dart';

import '../../../../l10n/app_localizations.dart';
import '../auth_error_localizer.dart';
import '../providers/auth_controller.dart';

/// Primary sign-in screen (W5+W6 plan change: email/password + Google OAuth).
///
/// Retains the [PhoneScreen] symbol so the GoRouter `/login` auth shell stays
/// unchanged across Web and Android.
class PhoneScreen extends ConsumerStatefulWidget {
  const PhoneScreen({super.key});
  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _createAccount = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty || !trimmed.contains('@') || !trimmed.contains('.')) {
      return 'সঠিক ইমেইল ঠিকানা লিখুন।';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if ((value ?? '').length < 6) {
      return 'পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে।';
    }
    return null;
  }

  Future<void> _submitEmail() async {
    if (!_formKey.currentState!.validate()) return;
    await ref
        .read(authControllerProvider.notifier)
        .signInWithEmailPassword(
          email: _email.text,
          password: _password.text,
          createAccount: _createAccount,
        );
  }

  Future<void> _submitGoogle() async {
    await ref.read(authControllerProvider.notifier).signInWithGoogle();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authControllerProvider);
    final disabled = auth.loading || auth.initializing;
    return AuthPageFrame(
      appName: l10n.appName,
      icon: Icons.balance_rounded,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeading(context),
            const SizedBox(height: 20),
            _emailField(),
            const SizedBox(height: 14),
            _passwordField(disabled),
            const SizedBox(height: 8),
            _createAccountToggle(auth),
            const SizedBox(height: 16),
            _buildPrimaryAction(auth, disabled),
            const SizedBox(height: 16),
            _buildOrDivider(),
            const SizedBox(height: 16),
            _buildGoogleAction(auth, disabled),
            if (auth.error != null) ...[
              const SizedBox(height: 16),
              _failure(l10n, auth.error),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeading(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _createAccount
            ? 'নতুন অ্যাকাউন্ট তৈরি (Sign Up)'
            : 'ইমেইল ও পাসওয়ার্ড লগইন',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 8),
      Text(
        'আপনার ইমেইল অথবা গুগল অ্যাকাউন্ট দিয়ে নিরাপদে প্রবেশ করুন।',
        style: AppTypography.banglaBody(
          fontSize: 16,
          color: AppColors.oxfordSoft,
        ),
      ),
    ],
  );

  Widget _buildPrimaryAction(AuthState auth, bool disabled) =>
      AppButton.primary(
        label: _createAccount
            ? 'অ্যাকাউন্ট তৈরি করুন (Sign Up)'
            : 'ইমেইল দিয়ে প্রবেশ করুন (Sign In)',
        icon: const Icon(Icons.mail_outline_rounded),
        onPressed: disabled ? null : _submitEmail,
        isLoading: auth.loading,
        isFullWidth: true,
      );

  Widget _buildGoogleAction(AuthState auth, bool disabled) =>
      AppButton.secondary(
        label: 'Continue with Google · গুগল দিয়ে প্রবেশ',
        icon: const Icon(Icons.g_mobiledata_rounded, size: 24),
        onPressed: disabled ? null : _submitGoogle,
        isFullWidth: true,
      );

  Widget _buildOrDivider() => Row(
    children: [
      const Expanded(child: Divider(color: AppColors.stone)),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          'অথবা (or)',
          style: AppTypography.caption(color: AppColors.oxfordSoft),
        ),
      ),
      const Expanded(child: Divider(color: AppColors.stone)),
    ],
  );

  Widget _createAccountToggle(AuthState auth) => MinTapTarget(
    minHeight: 48,
    minWidth: 48,
    child: CheckboxListTile(
      value: _createAccount,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        'নতুন অ্যাকাউন্ট তৈরি করুন (Sign up)',
        style: AppTypography.banglaBody(fontSize: 16),
      ),
      onChanged: auth.loading
          ? null
          : (value) => setState(() => _createAccount = value ?? false),
    ),
  );

  Widget _emailField() => TextFormField(
    controller: _email,
    keyboardType: TextInputType.emailAddress,
    textInputAction: TextInputAction.next,
    autofillHints: const [AutofillHints.email],
    decoration: const InputDecoration(
      labelText: 'ইমেইল (Email)',
      hintText: 'you@example.com',
      prefixIcon: Icon(Icons.mail_outline_rounded),
      constraints: BoxConstraints(minHeight: 52),
    ),
    validator: _validateEmail,
  );

  Widget _passwordField(bool disabled) => TextFormField(
    controller: _password,
    obscureText: true,
    textInputAction: TextInputAction.done,
    autofillHints: const [AutofillHints.password],
    decoration: const InputDecoration(
      labelText: 'পাসওয়ার্ড (Password)',
      prefixIcon: Icon(Icons.lock_outline_rounded),
      constraints: BoxConstraints(minHeight: 52),
    ),
    validator: _validatePassword,
    onFieldSubmitted: (_) {
      if (!disabled) _submitEmail();
    },
  );

  Widget _failure(AppLocalizations l10n, String? error) => Semantics(
    liveRegion: true,
    child: AuthHint(
      icon: Icons.error_outline,
      text: localizedAuthError(l10n, error),
    ),
  );
}
