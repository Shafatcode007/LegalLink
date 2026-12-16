import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../auth/presentation/auth_error_localizer.dart';
import '../../../auth/presentation/providers/auth_controller.dart';

class MinimalProfileScreen extends ConsumerStatefulWidget {
  const MinimalProfileScreen({super.key});

  @override
  ConsumerState<MinimalProfileScreen> createState() =>
      _MinimalProfileScreenState();
}

class _MinimalProfileScreenState extends ConsumerState<MinimalProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  String _language = 'bn';

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    await ref
        .read(authControllerProvider.notifier)
        .completeProfile(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
          fullName: _nameController.text.trim(),
          language: _language,
        );

    if (!mounted) {
      return;
    }

    // No manual navigation is required.
    // router.dart observes AuthState and redirects
    // to /home after profile completion succeeds.
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authControllerProvider);

    final phone = auth.phone ?? '';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: AppColors.oxford,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(
                          Icons.person_outline_rounded,
                          color: AppColors.brass,
                          size: 38,
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    Center(
                      child: Text(
                        l10n.appName,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),

                    const SizedBox(height: 44),

                    Text(
                      l10n.profileTitle,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontSize: 28, height: 1.3),
                    ),

                    const SizedBox(height: 10),

                    Text(
                      l10n.profileSubtitle,
                      style: Theme.of(context).textTheme.bodyLarge
                          ?.copyWith(color: AppColors.oxfordMuted),
                    ),

                    const SizedBox(height: 28),

                    Text(
                      l10n.fullName,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),

                    const SizedBox(height: 8),

                    TextFormField(
                      controller: _nameController,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: l10n.fullNameHint,
                        prefixIcon: const Icon(Icons.person_outline),
                      ),
                      validator: (value) {
                        if (value == null ||
                            value.trim().isEmpty ||
                            value.trim().length < 2) {
                          return l10n.nameRequired;
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 24),

                    Text(
                      l10n.email,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),

                    const SizedBox(height: 8),

                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: l10n.emailHint,
                        prefixIcon: const Icon(Icons.email_outlined),
                      ),
                      validator: (value) {
                        if (value == null ||
                            value.trim().isEmpty ||
                            !value.contains('@')) {
                          return l10n.emailRequired;
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 24),

                    Text(
                      l10n.password,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),

                    const SizedBox(height: 8),

                    TextFormField(
                      controller: _passwordController,
                      obscureText: true,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: l10n.passwordHint,
                        prefixIcon: const Icon(Icons.lock_outlined),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().length < 6) {
                          return l10n.passwordRequired;
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 24),

                    Text(
                      l10n.verifiedPhone,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),

                    const SizedBox(height: 8),

                    TextFormField(
                      initialValue: phone,
                      readOnly: true,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(
                          Icons.verified_outlined,
                          color: AppColors.brass,
                        ),
                        suffixIcon: const Icon(Icons.lock_outline_rounded),
                        helperText: l10n.verifiedPhoneHint,
                      ),
                    ),

                    const SizedBox(height: 10),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: AppColors.oxfordMuted,
                        ),

                        const SizedBox(width: 8),

                        Expanded(
                          child: Text(
                            l10n.profilePrivacy,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppColors.oxfordMuted,
                                  height: 1.4,
                                ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    Text(
                      l10n.language,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),

                    const SizedBox(height: 8),

                    DropdownButtonFormField<String>(
                      initialValue: _language,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.language_rounded),
                      ),
                      items: [
                        DropdownMenuItem(value: 'bn', child: Text(l10n.bangla)),
                        DropdownMenuItem(
                          value: 'en',
                          child: Text(l10n.english),
                        ),
                      ],
                      onChanged: auth.loading
                          ? null
                          : (value) {
                              if (value == null) {
                                return;
                              }

                              setState(() {
                                _language = value;
                              });

                              ref
                                  .read(authControllerProvider.notifier)
                                  .setLanguage(value);
                            },
                    ),

                    if (auth.error != null) ...[
                      const SizedBox(height: 16),

                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.error
                              .withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.error
                                .withValues(alpha: 0.30),
                          ),
                        ),
                        child: Text(
                          localizedAuthError(l10n, auth.error),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 32),

                    AppButton.primary(
                      label: l10n.saveContinue,
                      icon: const Icon(Icons.check_rounded),
                      onPressed: auth.loading ? null : _submit,
                      isLoading: auth.loading,
                      isFullWidth: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
