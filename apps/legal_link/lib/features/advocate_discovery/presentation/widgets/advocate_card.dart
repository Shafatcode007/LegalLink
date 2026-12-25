import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/public_advocate.dart';
import 'case_type_labels.dart';

/// Verified advocate directory card (ui_ux.md §1.4.3 / §3.8): photo or
/// initials, name, Forest verified badge, years of practice, specialization
/// chips, courts, languages and a transparent fee range. No win-rate.
class AdvocateCard extends StatelessWidget {
  const AdvocateCard({required this.advocate, this.onTap, super.key});

  final PublicAdvocate advocate;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(context, l10n),
              const SizedBox(height: 12),
              _chips(l10n),
              const SizedBox(height: 12),
              _meta(l10n),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, AppLocalizations l10n) {
    return Row(
      children: [
        _avatar(),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                advocate.fullName,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.oxford,
                ),
              ),
              const SizedBox(height: 6),
              // FittedBox keeps the shared badge overflow-safe at textScale
              // 2.0 inside the constrained card column (ui_ux.md §8.8).
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: const VerifiedBadge(compact: true),
              ),
            ],
          ),
        ),
        Text(
          l10n.yearsPractice(advocate.yearsPractice ?? 0),
          style: AppTypography.caption(color: AppColors.oxfordMuted),
        ),
      ],
    );
  }

  Widget _avatar() {
    final url = advocate.avatarUrl;
    final initialsStyle = AppTypography.badgeText(color: AppColors.brass);
    if (url != null && url.isNotEmpty) {
      return CircleAvatar(
        radius: 32,
        backgroundColor: AppColors.brassWash,
        foregroundImage: NetworkImage(url),
        child: Text(advocate.initials, style: initialsStyle),
      );
    }
    return CircleAvatar(
      radius: 32,
      backgroundColor: AppColors.brassWash,
      child: Text(
        advocate.initials,
        style: initialsStyle.copyWith(fontSize: 18),
      ),
    );
  }

  Widget _chips(AppLocalizations l10n) {
    if (advocate.specializations.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final spec in advocate.specializations)
          _chip(caseTypeLabel(spec, l10n)),
      ],
    );
  }

  Widget _chip(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.brassWash,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(label, style: AppTypography.badgeText(color: AppColors.oxford)),
  );

  Widget _meta(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (advocate.courts.isNotEmpty)
          _metaRow(l10n.courtsLabel, advocate.courts.join(', ')),
        if (advocate.districts.isNotEmpty)
          _metaRow(l10n.districtLabel, advocate.districts.join(', ')),
        if (advocate.languages.isNotEmpty)
          _metaRow(l10n.languageLabel, advocate.languages.join(', ')),
        _metaRow(l10n.feeRangeLabel, formatFeeRange(advocate, l10n)),
      ],
    );
  }

  Widget _metaRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          child: Text(
            label,
            style: AppTypography.caption(color: AppColors.oxfordMuted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: AppTypography.uiBody(fontSize: 14, color: AppColors.oxford),
          ),
        ),
      ],
    ),
  );
}

/// Transparent fee band, Western digits (ui_ux.md §1.2 / §3.8).
String formatFeeRange(PublicAdvocate advocate, AppLocalizations l10n) {
  final min = advocate.feeMinBdt;
  final max = advocate.feeMaxBdt;
  String band(num? value) =>
      value == null ? '—' : NumberFormat('#,##0').format(value);
  if (min == null && max == null) return l10n.feeNotSet;
  if (min != null && max != null) {
    return '${l10n.feeCurrency} ${band(min)} – ${band(max)}';
  }
  if (min != null) return '${l10n.feeCurrency} ${band(min)}+';
  return '${l10n.feeCurrency} ${band(max)} ${l10n.feeUpTo}';
}
