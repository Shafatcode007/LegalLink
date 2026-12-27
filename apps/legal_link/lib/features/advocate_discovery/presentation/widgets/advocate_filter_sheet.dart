import 'package:flutter/material.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/advocate_search_filter.dart';
import 'case_type_labels.dart';

/// Filter sheet for the advocate directory: case type, district, court,
/// minimum experience, fee range, language — plus Clear Filters.
/// Emits the edited filter through [onApply]; never blocks the list.
class AdvocateFilterSheet extends StatefulWidget {
  const AdvocateFilterSheet({
    required this.initial,
    required this.onApply,
    this.requiredType,
    super.key,
  });

  final AdvocateSearchFilter initial;
  final String? requiredType;
  final ValueChanged<AdvocateSearchFilter> onApply;

  @override
  State<AdvocateFilterSheet> createState() => _AdvocateFilterSheetState();
}

class _AdvocateFilterSheetState extends State<AdvocateFilterSheet> {
  late AdvocateSearchFilter _draft = widget.initial;
  late final TextEditingController _district = TextEditingController(
    text: widget.initial.district ?? '',
  );
  late final TextEditingController _court = TextEditingController(
    text: widget.initial.court ?? '',
  );
  late final TextEditingController _feeMin = TextEditingController(
    text: widget.initial.minFee?.toString() ?? '',
  );
  late final TextEditingController _feeMax = TextEditingController(
    text: widget.initial.maxFee?.toString() ?? '',
  );

  @override
  void dispose() {
    _district.dispose();
    _court.dispose();
    _feeMin.dispose();
    _feeMax.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.filtersAction, style: AppTypography.displayHeading()),
            const SizedBox(height: 20),
            if (widget.requiredType == null) _typeSection(l10n),
            _field(l10n.districtLabel, _district),
            _field(l10n.courtLabel, _court),
            _yearsSection(l10n),
            _feeSection(l10n),
            _languageSection(l10n),
            const SizedBox(height: 24),
            _actions(l10n),
          ],
        ),
      ),
    );
  }

  Widget _typeSection(AppLocalizations l10n) => _section(
    l10n.filterCaseType,
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final type in caseTypeWireValues)
          _choiceChip(
            caseTypeLabel(type, l10n),
            _draft.type == type,
            () => setState(() {
              _draft = _draft.copyWith(
                type: _draft.type == type ? null : type,
                clearType: _draft.type == type,
              );
            }),
          ),
      ],
    ),
  );

  Widget _yearsSection(AppLocalizations l10n) => _section(
    l10n.filterMinExperience,
    Wrap(
      spacing: 8,
      children: [
        for (final years in [0, 1, 3, 5, 10])
          _choiceChip(
            years >= 10 ? '10+' : '$years',
            _draft.minYears == years,
            () => setState(() {
              _draft = _draft.copyWith(
                minYears: _draft.minYears == years ? null : years,
                clearYears: _draft.minYears == years,
              );
            }),
          ),
      ],
    ),
  );

  Widget _languageSection(AppLocalizations l10n) => _section(
    l10n.filterLanguage,
    Wrap(
      spacing: 8,
      children: [
        for (final lang in ['bn', 'en'])
          _choiceChip(
            lang == 'bn' ? l10n.bangla : l10n.english,
            _draft.lang == lang,
            () => setState(() {
              _draft = _draft.copyWith(
                lang: _draft.lang == lang ? null : lang,
                clearLang: _draft.lang == lang,
              );
            }),
          ),
      ],
    ),
  );

  Widget _section(String label, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.label(color: AppColors.oxfordSoft)),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );

  Widget _field(String label, TextEditingController controller) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.label(color: AppColors.oxfordSoft)),
        const SizedBox(height: 8),
        MinTapTarget(
          child: TextField(
            controller: controller,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 14,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _feeSection(AppLocalizations l10n) => _section(
    l10n.filterFeeRange,
    Row(
      children: [
        Expanded(child: _feeField(l10n.filterFeeMin, _feeMin)),
        const SizedBox(width: 12),
        Expanded(child: _feeField(l10n.filterFeeMax, _feeMax)),
      ],
    ),
  );

  Widget _feeField(String label, TextEditingController controller) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppTypography.caption(color: AppColors.oxfordMuted)),
      const SizedBox(height: 6),
      MinTapTarget(
        child: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
        ),
      ),
    ],
  );

  Widget _choiceChip(String label, bool selected, VoidCallback onTap) =>
      ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        backgroundColor: AppColors.parchment,
        selectedColor: AppColors.brassWash,
        checkmarkColor: AppColors.brass,
        labelStyle: AppTypography.badgeText(
          color: selected ? AppColors.brass : AppColors.oxford,
        ),
      );

  Widget _actions(AppLocalizations l10n) {
    final feeError = _feeError(l10n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (feeError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              feeError,
              style: AppTypography.caption(color: AppColors.burgundy),
            ),
          ),
        AppButton.primary(
          label: l10n.applyFiltersAction,
          icon: const Icon(Icons.tune_rounded),
          isFullWidth: true,
          onPressed: feeError == null ? _apply : null,
        ),
        const SizedBox(height: 10),
        AppButton.secondary(
          label: l10n.clearFiltersAction,
          icon: const Icon(Icons.filter_alt_off_outlined),
          isFullWidth: true,
          onPressed: () {
            setState(() {
              _draft = const AdvocateSearchFilter();
              _district.clear();
              _court.clear();
              _feeMin.clear();
              _feeMax.clear();
            });
          },
        ),
      ],
    );
  }

  String? _feeError(AppLocalizations l10n) {
    final min = num.tryParse(_feeMin.text.trim());
    final max = num.tryParse(_feeMax.text.trim());
    if (min != null && min < 0) return l10n.feeValidation;
    if (max != null && max < 0) return l10n.feeValidation;
    if (min != null && max != null && max < min) return l10n.feeValidation;
    return null;
  }

  void _apply() {
    widget.onApply(
      _draft.copyWith(
        district: _nullIfBlank(_district.text),
        court: _nullIfBlank(_court.text),
        minFee: num.tryParse(_feeMin.text.trim()),
        maxFee: num.tryParse(_feeMax.text.trim()),
      ),
    );
    Navigator.of(context).pop();
  }

  static String? _nullIfBlank(String value) =>
      value.trim().isEmpty ? null : value.trim();
}
