import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/shared/shared.dart';
import 'package:legal_link/shared/widgets/auth_page_frame.dart';

import '../../../../l10n/app_localizations.dart';
import '../auth_error_localizer.dart';
import '../providers/auth_controller.dart';

class PhoneScreen extends ConsumerStatefulWidget {
  const PhoneScreen({super.key});
  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _useEmailAuth = false;
  bool _createAccount = false;

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String? _validatePhone(String? value, AppLocalizations l10n) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    return RegExp(r'^1[3-9][0-9]{8}$').hasMatch(digits)
        ? null
        : l10n.invalidPhone;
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_useEmailAuth) {
      await ref
          .read(authControllerProvider.notifier)
          .signInWithEmailPassword(
            email: _email.text,
            password: _password.text,
            createAccount: _createAccount,
          );
      return;
    }
    await ref.read(authControllerProvider.notifier).sendOtp(_phone.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authControllerProvider);
    return AuthPageFrame(
      appName: l10n.appName,
      icon: Icons.balance_rounded,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_useEmailAuth)
              ..._buildEmailForm(context, auth)
            else
              ..._buildPhoneForm(context, l10n, auth),
            const SizedBox(height: 12),
            _modeToggleButton(auth),
            if (auth.error != null) ...[
              const SizedBox(height: 16),
              _failure(l10n, auth.error),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildPhoneForm(
    BuildContext context,
    AppLocalizations l10n,
    AuthState auth,
  ) => [
    Text(l10n.phoneTitle, style: Theme.of(context).textTheme.headlineMedium),
    const SizedBox(height: 10),
    Text(l10n.phoneSubtitle),
    const SizedBox(height: 28),
    Text(l10n.phoneLabel, style: Theme.of(context).textTheme.titleMedium),
    const SizedBox(height: 8),
    _phoneField(l10n, auth),
    const SizedBox(height: 12),
    AuthHint(text: l10n.phonePrivacy, icon: Icons.lock_outline),
    const SizedBox(height: 28),
    AppButton.primary(
      label: l10n.sendOtp,
      icon: const Icon(Icons.sms_outlined),
      onPressed: auth.loading || auth.initializing ? null : _submit,
      isLoading: auth.loading,
      isFullWidth: true,
    ),
  ];

  List<Widget> _buildEmailForm(BuildContext context, AuthState auth) => [
    Text(
      _createAccount ? 'ইমেইল অ্যাকাউন্ট তৈরি' : 'ইমেইল ও পাসওয়ার্ড লগইন',
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    const SizedBox(height: 10),
    const Text(
      'লাইভ Supabase ও AI Gateway ব্যবহারের জন্য ইমেইল দিয়ে প্রবেশ করুন।',
    ),
    const SizedBox(height: 20),
    _emailField(auth),
    const SizedBox(height: 14),
    _passwordField(auth),
    const SizedBox(height: 8),
    CheckboxListTile(
      value: _createAccount,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: const Text('নতুন অ্যাকাউন্ট তৈরি করুন (Sign up)'),
      onChanged: auth.loading
          ? null
          : (value) => setState(() => _createAccount = value ?? false),
    ),
    const SizedBox(height: 16),
    AppButton.primary(
      label: _createAccount
          ? 'অ্যাকাউন্ট তৈরি করুন (Sign Up)'
          : 'ইমেইল দিয়ে প্রবেশ করুন (Sign In)',
      icon: const Icon(Icons.mail_outline_rounded),
      onPressed: auth.loading || auth.initializing ? null : _submit,
      isLoading: auth.loading,
      isFullWidth: true,
    ),
  ];

  Widget _modeToggleButton(AuthState auth) => Center(
    child: MinTapTarget(
      minHeight: 48,
      minWidth: 48,
      child: TextButton.icon(
        onPressed: auth.loading
            ? null
            : () => setState(() => _useEmailAuth = !_useEmailAuth),
        icon: Icon(
          _useEmailAuth ? Icons.sms_outlined : Icons.mail_outline_rounded,
          size: 18,
        ),
        label: Text(
          _useEmailAuth
              ? 'ফোন নম্বর ও OTP দিয়ে প্রবেশ'
              : 'ইমেইল ও পাসওয়ার্ড দিয়ে প্রবেশ (Email Login)',
        ),
      ),
    ),
  );

  Widget _emailField(AuthState auth) => TextFormField(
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

  Widget _passwordField(AuthState auth) => TextFormField(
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
      if (!auth.loading && !auth.initializing) _submit();
    },
  );

  Widget _failure(AppLocalizations l10n, String? error) => Semantics(
    liveRegion: true,
    child: AuthHint(
      icon: Icons.error_outline,
      text: localizedAuthError(l10n, error),
    ),
  );

  Widget _phoneField(AppLocalizations l10n, AuthState auth) => TextFormField(
    controller: _phone,
    keyboardType: TextInputType.phone,
    textInputAction: TextInputAction.done,
    autofillHints: const [AutofillHints.telephoneNumber],
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(10),
    ],
    decoration: InputDecoration(
      prefixText: '+880  ',
      hintText: l10n.phoneHint,
      prefixIcon: const Icon(Icons.phone_outlined),
      constraints: const BoxConstraints(minHeight: 52),
    ),
    validator: (value) => _validatePhone(value, l10n),
    onFieldSubmitted: (_) {
      if (!auth.loading && !auth.initializing) _submit();
    },
  );
}
