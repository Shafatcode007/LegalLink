import 'package:flutter/material.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/client_case.dart';
import 'case_type_labels.dart';

/// Shared client case form (Post a Case screen + Request sheet "new case"
/// tab). Owns the controllers, emits every edit through [onDraftChange]
/// and renders inline Bangla validation (ui_ux.md §4.4). All `initial*`
/// params are optional pre-fill values (Case Number Lookup hand-off);
/// existing callers keep their exact behaviour.
class CaseDraftForm extends StatefulWidget {
  const CaseDraftForm({
    required this.onDraftChange,
    this.initialCaseNumber,
    this.initialCaseType,
    this.initialDistrict,
    this.initialCourt,
    this.allowedCaseTypes,
    super.key,
  });

  final ValueChanged<ClientCaseDraft> onDraftChange;
  final String? initialCaseNumber;
  final String? initialCaseType;
  final String? initialDistrict;
  final String? initialCourt;
  final Iterable<String>? allowedCaseTypes;

  @override
  State<CaseDraftForm> createState() => CaseDraftFormState();
}

class CaseDraftFormState extends State<CaseDraftForm> {
  late final TextEditingController _caseNumber = TextEditingController(
    text: widget.initialCaseNumber ?? '',
  );
  late final TextEditingController _district = TextEditingController(
    text: widget.initialDistrict ?? '',
  );
  late final TextEditingController _court = TextEditingController(
    text: widget.initialCourt ?? '',
  );
  final _description = TextEditingController();
  late String? _caseType = widget.initialCaseType;
  String? _typeError;
  String? _numberError;
  String? _descriptionError;

  @override
  void dispose() {
    _caseNumber.dispose();
    _district.dispose();
    _court.dispose();
    _description.dispose();
    super.dispose();
  }

  ClientCaseDraft get draft => ClientCaseDraft(
    caseType: _caseType ?? '',
    caseNumber: _caseNumber.text,
    district: _district.text,
    court: _court.text,
    description: _description.text,
  );

  /// True when the form currently satisfies every client-side rule.
  bool get isValid {
    final error = draft.validationError();
    return _caseType != null && _caseType!.isNotEmpty && error == null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _typeField(l10n),
        const SizedBox(height: 16),
        _textField(
          l10n.caseNumberLabel,
          _caseNumber,
          hint: l10n.caseNumberHint,
          error: _numberError,
          maxLength: ClientCaseDraft.maxCaseNumberLength,
        ),
        _textField(l10n.districtLabel, _district, maxLength: 60),
        _textField(l10n.courtLabel, _court, maxLength: 120),
        _textField(
          l10n.descriptionLabel,
          _description,
          maxLength: ClientCaseDraft.maxDescriptionLength,
          error: _descriptionError,
          maxLines: 4,
        ),
      ],
    );
  }

  Widget _typeField(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.filterCaseType, style: AppTypography.label()),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in caseTypeWireValues.where(
              (type) => widget.allowedCaseTypes?.contains(type) ?? true,
            ))
              ChoiceChip(
                label: Text(caseTypeLabel(type, l10n)),
                selected: _caseType == type,
                onSelected: (_) => setState(() {
                  _caseType = type;
                  _typeError = null;
                  _emit();
                }),
                backgroundColor: AppColors.parchment,
                selectedColor: AppColors.brassWash,
                checkmarkColor: AppColors.brass,
                labelStyle: AppTypography.badgeText(
                  color: _caseType == type ? AppColors.brass : AppColors.oxford,
                ),
              ),
          ],
        ),
        if (_typeError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _typeError!,
              style: AppTypography.caption(color: AppColors.burgundy),
            ),
          ),
      ],
    );
  }

  Widget _textField(
    String label,
    TextEditingController controller, {
    String? hint,
    String? error,
    int maxLength = 200,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.label()),
          const SizedBox(height: 8),
          MinTapTarget(
            child: TextField(
              controller: controller,
              maxLines: maxLines,
              maxLength: maxLength,
              decoration: InputDecoration(
                hintText: hint,
                border: const OutlineInputBorder(),
                isDense: true,
                errorText: error,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
              ),
              onChanged: (_) => _emit(),
            ),
          ),
        ],
      ),
    );
  }

  void _emit() {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _typeError = _caseType == null || _caseType!.isEmpty
          ? l10n.caseTypeRequired
          : null;
      final numberError = draft.validationError();
      _numberError = numberError == 'case_number_too_long'
          ? l10n.caseNumberTooLong
          : null;
      _descriptionError = numberError == 'description_too_long'
          ? l10n.descriptionTooLong
          : null;
    });
    widget.onDraftChange(draft);
  }
}
