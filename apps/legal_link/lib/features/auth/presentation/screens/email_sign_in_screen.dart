import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../auth_error_localizer.dart';
import '../providers/auth_controller.dart';

import 'package:legal_link/shared/widgets/auth_page_frame.dart';

class EmailSignInScreen extends ConsumerStatefulWidget {
  const EmailSignInScreen({super.key});
  @override
  ConsumerState<EmailSignInScreen> createState() => _EmailSignInScreenState();
}

class _EmailSignInScreenState extends ConsumerState<EmailSignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identity = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _identity.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = ref.read(authControllerProvider.notifier);
    await auth.signIn(email: _identity.text.trim(), password: _password.text);
  }

  Future<void> _signInWithGoogle() async {
    final auth = ref.read(authControllerProvider.notifier);
    await auth.signInWithGoogle();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authControllerProvider);
    return AuthPageFrame(
      appName: l10n.appName,
      icon: Icons.email_outlined,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(l10n),
            const SizedBox(height: 28),
            _buildIdentityField(l10n, auth),
            const SizedBox(height: 16),
            _buildPasswordField(l10n, auth),
            if (auth.error != null) ...[
              const SizedBox(height: 16),
              _failure(l10n, auth.error),
            ],
            const SizedBox(height: 28),
            _buildSignInButton(l10n, auth),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            _buildGoogleButton(l10n, auth),
            const SizedBox(height: 24),
            _buildSignUpLink(l10n, auth),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(l10n.signInTitle, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 10),
      Text(l10n.signInSubtitle),
    ],
  );

  Widget _buildIdentityField(AppLocalizations l10n, AuthState auth) =>
      TextFormField(
        controller: _identity,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.username],
        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
        decoration: InputDecoration(
          labelText: l10n.signInIdentity,
          hintText: l10n.signInIdentityHint,
          prefixIcon: const Icon(Icons.email_outlined),
          constraints: const BoxConstraints(minHeight: 52),
        ),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return l10n.signInIdentityRequired;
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
          return null;
        },
        onFieldSubmitted: (_) {
          if (!auth.loading && !auth.initializing) _submit();
        },
      );

  Widget _buildSignInButton(AppLocalizations l10n, AuthState auth) =>
      AppButton.primary(
        label: l10n.continueText,
        icon: const Icon(Icons.login),
        onPressed: auth.loading || auth.initializing ? null : _submit,
        isLoading: auth.loading,
        isFullWidth: true,
      );

  Widget _buildGoogleButton(AppLocalizations l10n, AuthState auth) =>
      AppButton.secondary(
        label: '${l10n.signInWithGoogle} · ${l10n.signInWithGoogleBn}',
        icon: const Icon(Icons.login),
        onPressed: auth.loading || auth.initializing ? null : _signInWithGoogle,
        isLoading: auth.loading,
        isFullWidth: true,
      );

  Widget _buildSignUpLink(AppLocalizations l10n, auth) => Center(
    child: TextButton(
      onPressed: auth.loading || auth.initializing
          ? null
          : () => context.push('/sign-up'),
      child: RichText(
        text: TextSpan(
          text: '${l10n.signUpInstead}  ',
          style: Theme.of(context).textTheme.bodyMedium,
          children: [
            TextSpan(
              text: l10n.createAccount,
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
