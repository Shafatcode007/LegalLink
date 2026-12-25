import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/client_case.dart';
import '../providers/advocate_discovery_providers.dart';
import '../widgets/case_draft_form.dart';

/// Post a Case (`/cases/new`): optional case number, required case type,
/// district, court, brief details. Saving calls `create_client_case` and
/// routes straight to `/cases/:caseId` where the Find Specialist Advocate
/// CTA waits (Path B of the client workflow).
class NewCaseScreen extends ConsumerStatefulWidget {
  const NewCaseScreen({super.key});

  @override
  ConsumerState<NewCaseScreen> createState() => _NewCaseScreenState();
}

class _NewCaseScreenState extends ConsumerState<NewCaseScreen> {
  final _formKey = GlobalKey<FormState>();
  ClientCaseDraft? _draft;
  bool _saving = false;
  String? _error;

  bool get _canSave {
    final draft = _draft;
    return draft != null &&
        draft.caseType.isNotEmpty &&
        draft.validationError() == null &&
        !_saving;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: AppColors.parchment,
      appBar: AppBar(
        backgroundColor: AppColors.parchment,
        title: Text(l10n.newCaseTitle),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    l10n.newCaseIntro,
                    style: AppTypography.uiBody(color: AppColors.oxfordSoft),
                  ),
                  const SizedBox(height: 20),
                  CaseDraftForm(
                    onDraftChange: (draft) => setState(() => _draft = draft),
                  ),
                  if (_error != null) _errorBanner(l10n),
                  const SizedBox(height: 8),
                  AppButton.primary(
                    label: l10n.saveCaseAction,
                    icon: const Icon(Icons.save_rounded),
                    isFullWidth: true,
                    isLoading: _saving,
                    onPressed: _canSave ? _save : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorBanner(AppLocalizations l10n) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.burgundyWash,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline, color: AppColors.burgundy),
        const SizedBox(width: 10),
        Expanded(
          child: Text(_error!, style: AppTypography.uiBody(fontSize: 14)),
        ),
      ],
    ),
  );

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final router = GoRouter.maybeOf(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = AppLocalizations.of(context);
    try {
      final brief = await ref.read(createClientCaseProvider)(_draft!);
      if (!mounted) return;
      messenger?.showSnackBar(SnackBar(content: Text(l10n.caseSaved)));
      if (router != null) {
        router.go('/cases/${Uri.encodeComponent(brief.id)}');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = describeFailure(e);
        });
      }
    }
  }
}
