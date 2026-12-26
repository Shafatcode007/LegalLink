import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/user_role.dart';
import '../auth_error_localizer.dart';
import '../providers/auth_controller.dart';

import 'package:legal_link/shared/widgets/auth_page_frame.dart';

class EmailSignUpScreen extends ConsumerStatefulWidget {
  const EmailSignUpScreen({super.key});
  @override
  ConsumerState<EmailSignUpScreen> createState() => _EmailSignUpScreenState();
}

class _EmailSignUpScreenState extends ConsumerState<EmailSignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _fullName = TextEditingController();
  final _phone = TextEditingController();
  bool _obscure = true;
  UserRole _role = UserRole.client;
  final String _language = 'bn';

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _fullName.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = ref.read(authControllerProvider.notifier);
    await auth.completeProfile(
      email: _email.text.trim(),
      password: _password.text,
      fullName: _fullName.text.trim(),
      language: _language,
      signupRole: _role,
      phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
    );
  }

  Future<void> _signUpWithGoogle() async {
    final auth = ref.read(authControllerProvider.notifier);
    await auth.signInWithGoogle();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authControllerProvider);
    return AuthPageFrame(
      appName: l10n.appName,
      icon: Icons.person_add_outlined,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(l10n),
            const SizedBox(height: 16),
            _buildGoogleButton(l10n, auth),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            _buildNameField(l10n, auth),
            const SizedBox(height: 16),
            _buildEmailField(l10n, auth),
            const SizedBox(height: 16),
            _buildPasswordField(l10n, auth),
            const SizedBox(height: 16),
            _buildPhoneField(l10n, auth),
            const SizedBox(height: 16),
            _buildRoleField(l10n, auth),
            if (auth.error != null) ...[
              const SizedBox(height: 16),
              _failure(l10n, auth.error),
            ],
            const SizedBox(height: 28),
            _buildCreateAccountButton(l10n, auth),
            const SizedBox(height: 24),
            _buildSignInLink(l10n, auth),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(l10n.signUpTitle, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 10),
      Text(l10n.signUpSubtitle),
    ],
  );

  Widget _buildNameField(AppLocalizations l10n, AuthState auth) =>
      TextFormField(
        controller: _fullName,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.name],
        decoration: InputDecoration(
          labelText: l10n.fullName,
          hintText: l10n.fullNameHint,
          prefixIcon: const Icon(Icons.person_outline),
          constraints: const BoxConstraints(minHeight: 52),
        ),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return l10n.nameRequired;
          }
          return null;
        },
        onFieldSubmitted: (_) {
          if (!auth.loading && !auth.initializing) _submit();
        },
      );

  Widget _buildEmailField(AppLocalizations l10n, AuthState auth) =>
      TextFormField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.email],
        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
        decoration: InputDecoration(
          labelText: l10n.email,
          hintText: l10n.emailPlaceholder,
          prefixIcon: const Icon(Icons.email_outlined),
          constraints: const BoxConstraints(minHeight: 52),
        ),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return l10n.emailRequired;
          }
          return null;
        },
        onFieldSubmitted: (_) {
          if (!auth.loading && !auth.initializing) _submit();
        },
      );

  Widget _buildPasswordField(AppLocalizations l10n, AuthState auth) =>
      TextFormField(
        controller: _password,
        keyboardType: TextInputType.visiblePassword,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.password],
        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
        obscureText: _obscure,
        decoration: InputDecoration(
          labelText: l10n.password,
          hintText: l10n.passwordPlaceholder,
          prefixIcon: const Icon(Icons.lock_outlined),
          suffixIcon: IconButton(
            icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
          constraints: const BoxConstraints(minHeight: 52),
        ),
        validator: (value) {
          if (value == null || value.isEmpty) {
            return l10n.passwordRequired;
          }
          if (value.length < 6) {
            return l10n.passwordHint;
          }
          return null;
        },
        onFieldSubmitted: (_) {
          if (!auth.loading && !auth.initializing) _submit();
        },
      );

  Widget _buildPhoneField(AppLocalizations l10n, auth) => TextFormField(
    controller: _phone,
    keyboardType: TextInputType.phone,
    textInputAction: TextInputAction.done,
    autofillHints: const [AutofillHints.telephoneNumber],
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(10),
    ],
    decoration: InputDecoration(
      labelText: l10n.phone,
      hintText: l10n.phoneHint,
      prefixIcon: const Icon(Icons.phone_outlined),
      prefixText: '+880 ',
      constraints: const BoxConstraints(minHeight: 52),
    ),
    onFieldSubmitted: (_) {
      if (!auth.loading && !auth.initializing) _submit();
    },
  );

  Widget _buildRoleField(AppLocalizations l10n, AuthState auth) =>
      DropdownButtonFormField<UserRole>(
        initialValue: _role,
        decoration: InputDecoration(
          labelText: l10n.role,
          constraints: const BoxConstraints(minHeight: 52),
        ),
        items: [
          DropdownMenuItem(
            value: UserRole.client,
            child: Text(l10n.clientRole),
          ),
          DropdownMenuItem(
            value: UserRole.advocate,
            child: Text(l10n.advocateRole),
          ),
        ],
        onChanged: auth.loading
            ? null
            : (role) {
                if (role != null) setState(() => _role = role);
              },
      );

  Widget _buildCreateAccountButton(AppLocalizations l10n, AuthState auth) =>
      AppButton.primary(
        label: l10n.createAccount,
        icon: const Icon(Icons.person_add),
        onPressed: auth.loading || auth.initializing ? null : _submit,
        isLoading: auth.loading,
        isFullWidth: true,
      );

  Widget _buildGoogleButton(AppLocalizations l10n, AuthState auth) =>
      AppButton.secondary(
        label: '${l10n.signInWithGoogle} · ${l10n.signInWithGoogleBn}',
        icon: const Icon(Icons.login),
        onPressed: auth.loading || auth.initializing ? null : _signUpWithGoogle,
        isLoading: auth.loading,
        isFullWidth: true,
      );

  Widget _buildSignInLink(AppLocalizations l10n, auth) => Center(
    child: TextButton(
      onPressed: auth.loading || auth.initializing
          ? null
          : () => context.push('/login'),
      child: RichText(
        text: TextSpan(
          text: '${l10n.signInInstead}  ',
          style: Theme.of(context).textTheme.bodyMedium,
          children: [
            TextSpan(
              text: l10n.continueText,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.oxford,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _failure(AppLocalizations l10n, String? error) => Semantics(
    liveRegion: true,
    child: AuthHint(
      icon: Icons.error_outline,
      text: localizedAuthError(l10n, error),
    ),
  );
}
