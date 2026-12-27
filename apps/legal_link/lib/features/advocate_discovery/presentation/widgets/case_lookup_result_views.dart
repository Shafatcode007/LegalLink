import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/advocate_search_filter.dart';
import '../../domain/entities/case_lookup.dart';
import '../../domain/entities/public_advocate.dart';
import '../providers/advocate_discovery_providers.dart';
import 'advocate_card.dart' show formatFeeRange;
import 'applicable_laws_section.dart';
import 'case_type_labels.dart';
import 'offence_guide_section.dart';

/// Result views for /cases/lookup (three tiers + error state). Every
/// surface here is honest about provenance: public snapshots always carry
/// the cause-list badge, demo rows additionally the "ডেমো নমুনা তথ্য"
/// badge, and errors NEVER render as not_found (ui_ux.md §4.4).
class CaseLookupErrorCard extends StatelessWidget {
  const CaseLookupErrorCard({
    required this.message,
    required this.onRetry,
    super.key,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.burgundyWash,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, color: AppColors.burgundy),
              const SizedBox(width: 10),
              Expanded(
                child: Text(message, style: AppTypography.uiBody(fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: AppButton.secondary(
              label: l10n.retryAction,
              icon: const Icon(Icons.refresh_rounded),
              onPressed: onRetry,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tier 1 — the caller's own case.
class OwnCaseResultView extends StatelessWidget {
  const OwnCaseResultView({
    required this.result,
    required this.onOpen,
    super.key,
  });

  final CaseLookupResult result;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 20),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LookupBadges(labels: [l10n.ownCaseBadge]),
            const SizedBox(height: 12),
            Text(
              result.normalizedCaseNumber,
              style: AppTypography.displayHeading(fontSize: 20),
            ),
            const SizedBox(height: 12),
            if (result.ownCaseType != null && result.ownCaseType!.isNotEmpty)
              _metaRow(
                l10n.filterCaseType,
                caseTypeLabel(result.ownCaseType!, l10n),
              ),
            if (result.ownCaseDistrict != null &&
                result.ownCaseDistrict!.isNotEmpty)
              _metaRow(l10n.districtLabel, result.ownCaseDistrict!),
            if (result.ownCaseCourt != null && result.ownCaseCourt!.isNotEmpty)
              _metaRow(l10n.courtLabel, result.ownCaseCourt!),
            if (result.ownCaseState != null && result.ownCaseState!.isNotEmpty)
              _metaRow(
                l10n.statusLabelTitle,
                caseStateLabel(result.ownCaseState!, l10n),
              ),
            _offenceSection(),
            ApplicableLawsSection(caseType: result.ownCaseType, topSpacing: 16),
            const SizedBox(height: 16),
            AppButton.primary(
              label: l10n.openCaseAction,
              icon: const Icon(Icons.arrow_forward_rounded),
              isFullWidth: true,
              onPressed: onOpen,
            ),
          ],
        ),
      ),
    );
  }

  Widget _offenceSection() => OffenceGuideSection(
    caseType: result.ownCaseType,
    caseId: result.ownCaseId,
    canEdit: !const {'closed', 'archived'}.contains(result.ownCaseState),
  );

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

/// Tier 2 — public cause-list snapshot card(s) + inline matched verified
/// specialists + the primary "add to my cases" CTA.
class PublicRecordResultView extends StatelessWidget {
  const PublicRecordResultView({
    required this.result,
    required this.onAdd,
    this.addingRecordId,
    super.key,
  });

  final CaseLookupResult result;
  final ValueChanged<PublicCaseRecord> onAdd;
  final String? addingRecordId;

  @override
  Widget build(BuildContext context) {
    final records = result.publicRecords;
    if (records.isEmpty) return const SizedBox.shrink();
    final first = records.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final record in records)
          _SnapshotCard(
            record: record,
            onAdd: () => onAdd(record),
            isAdding: addingRecordId == record.id,
          ),
        OffenceGuideSection(caseType: first.caseType),
        ApplicableLawsSection(caseType: first.caseType, topSpacing: 16),
        _MatchedSpecialistsSection(
          filter: AdvocateSearchFilter(
            type: first.caseType,
            district: first.district,
          ),
        ),
      ],
    );
  }
}

class _SnapshotCard extends StatelessWidget {
  const _SnapshotCard({
    required this.record,
    required this.onAdd,
    this.isAdding = false,
  });

  final PublicCaseRecord record;
  final VoidCallback onAdd;
  final bool isAdding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    return Card(
      margin: const EdgeInsets.only(top: 20),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LookupBadges(
              labels: [
                l10n.publicSnapshotBadge,
                if (record.isDemoSeed) l10n.demoDataBadge,
              ],
            ),
            const SizedBox(height: 12),
            Text(
              record.caseNumber,
              style: AppTypography.displayHeading(fontSize: 20),
            ),
            const SizedBox(height: 12),
            ..._detailRows(l10n, isBn),
            const SizedBox(height: 16),
            AppButton.primary(
              label: l10n.addRecordToCasesAction,
              icon: const Icon(Icons.person_search_rounded),
              isFullWidth: true,
              isLoading: isAdding,
              onPressed: isAdding ? null : onAdd,
            ),
          ],
        ),
      ),
    );
  }

  /// (label, value) pairs rendered as meta rows; order is the card's
  /// information hierarchy (type → place → year → status → hearings).
  List<Widget> _detailRows(AppLocalizations l10n, bool isBn) {
    final rows = <(String, String)>[
      (l10n.filterCaseType, caseTypeLabel(record.caseType, l10n)),
      (l10n.districtLabel, record.district),
      (l10n.courtLabel, record.court),
      if (record.filingYear != null)
        (l10n.filedYearLabel, '${record.filingYear}'),
      (
        l10n.statusLabelTitle,
        isBn ? record.statusLabelBn : record.statusLabelEn,
      ),
      (
        l10n.lastHearingLabel,
        PublicCaseRecord.formatDay(record.lastHearingDate),
      ),
      (
        l10n.nextHearingLabel,
        PublicCaseRecord.formatDay(record.nextHearingDate),
      ),
      (
        l10n.syncedOn(PublicCaseRecord.formatDay(record.syncedAt)),
        record.sourceName,
      ),
    ];
    return [for (final row in rows) _metaRow(row.$1, row.$2)];
  }

  Widget _metaRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 170,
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

/// Inline verified-specialist matches for a snapshot (type + district of
/// the first record). Decorative: a failure here never breaks the card.
class _MatchedSpecialistsSection extends ConsumerWidget {
  const _MatchedSpecialistsSection({required this.filter});

  final AdvocateSearchFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(matchedSpecialistsProvider(filter));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 8),
          child: Text(
            l10n.matchedSpecialistsTitle,
            style: AppTypography.label(),
          ),
        ),
        ...async.when(
          loading: () => const [
            LegalSkeletonLoader(
              width: double.infinity,
              height: 64,
              borderRadius: 12,
            ),
            SizedBox(height: 8),
            LegalSkeletonLoader(
              width: double.infinity,
              height: 64,
              borderRadius: 12,
            ),
          ],
          error: (_, _) => [_mutedText(l10n.loadFailedRetry)],
          data: (advocates) => advocates.isEmpty
              ? [_mutedText(l10n.noMatchedSpecialists)]
              : [
                  for (final advocate in advocates)
                    _SpecialistTile(advocate: advocate),
                ],
        ),
      ],
    );
  }

  Widget _mutedText(String value) =>
      Text(value, style: AppTypography.caption(color: AppColors.oxfordMuted));
}

/// One matched verified advocate: name + transparent fee range + Forest
/// badge, tappable through to the advocate profile. The badge is wrapped
/// in Flexible+FittedBox so it scales down instead of overflowing at
/// textScale 2.0 (same precedent as AdvocateCard, ui_ux.md §8.8).
class _SpecialistTile extends StatelessWidget {
  const _SpecialistTile({required this.advocate});

  final PublicAdvocate advocate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MinTapTarget(
        child: InkWell(
          onTap: () =>
              context.push('/advocates/${Uri.encodeComponent(advocate.id)}'),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.parchment,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(child: _nameAndFee(l10n)),
                Flexible(
                  fit: FlexFit.loose,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: const VerifiedBadge(compact: true),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _nameAndFee(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        advocate.fullName,
        style: AppTypography.uiBody(fontSize: 14, color: AppColors.oxford),
      ),
      const SizedBox(height: 4),
      Text(
        formatFeeRange(advocate, l10n),
        style: AppTypography.caption(color: AppColors.oxfordMuted),
      ),
    ],
  );
}

/// Tier 3 — neutral not-found state with an editable suggested type and
/// the post-as-new-case CTA. Never claims the case "does not exist"
/// anywhere else: only this tier says the number was not found.
class NotFoundResultView extends StatefulWidget {
  const NotFoundResultView({
    required this.result,
    required this.query,
    super.key,
  });

  final CaseLookupResult result;
  final CaseLookupQuery query;

  @override
  State<NotFoundResultView> createState() => _NotFoundResultViewState();
}

class _NotFoundResultViewState extends State<NotFoundResultView> {
  String? _selectedType;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.result.suggestedCaseType;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 20),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ..._introBlock(l10n),
            // Tier 3 shows statutes ONLY when the RPC returned a prefix
            // hint (the section self-hides on a null suggested type).
            OffenceGuideSection(caseType: widget.result.suggestedCaseType),
            ApplicableLawsSection(
              caseType: widget.result.suggestedCaseType,
              topSpacing: 16,
            ),
            const SizedBox(height: 16),
            Text(l10n.suggestedTypeLabel, style: AppTypography.label()),
            const SizedBox(height: 8),
            _typeChips(l10n),
            const SizedBox(height: 16),
            AppButton.primary(
              label: l10n.postAsNewAction,
              icon: const Icon(Icons.note_add_outlined),
              isFullWidth: true,
              onPressed: _selectedType == null ? null : _postAsNew,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _introBlock(AppLocalizations l10n) => [
    Text(
      l10n.notFoundTitle,
      style: AppTypography.uiBody(fontSize: 16, color: AppColors.oxford),
    ),
    const SizedBox(height: 8),
    Text(
      widget.result.normalizedCaseNumber,
      style: AppTypography.displayHeading(fontSize: 18),
    ),
    const SizedBox(height: 8),
    Text(
      l10n.notFoundBody,
      style: AppTypography.uiBody(fontSize: 14, color: AppColors.oxfordSoft),
    ),
  ];

  /// Editable suggested-type chips (pre-selected from the RPC hint).
  Widget _typeChips(AppLocalizations l10n) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final type in caseTypeWireValues)
        ChoiceChip(
          label: Text(caseTypeLabel(type, l10n)),
          selected: _selectedType == type,
          onSelected: (_) => setState(() => _selectedType = type),
          backgroundColor: AppColors.parchment,
          selectedColor: AppColors.brassWash,
          checkmarkColor: AppColors.brass,
          labelStyle: AppTypography.badgeText(
            color: _selectedType == type ? AppColors.brass : AppColors.oxford,
          ),
        ),
    ],
  );

  void _postAsNew() {
    final type = _selectedType;
    final district = widget.query.district;
    final court = widget.query.court;
    final params = <String, String>{
      'caseNumber': widget.query.caseNumber,
      if (type != null && type.isNotEmpty) 'type': type,
      if (district != null && district.isNotEmpty) 'district': district,
      if (court != null && court.isNotEmpty) 'court': court,
    };
    context.push('/cases/new?${Uri(queryParameters: params).query}');
  }
}

/// Honest-provenance badge pills (own case / public snapshot / demo data).
class LookupBadges extends StatelessWidget {
  const LookupBadges({required this.labels, super.key});

  final List<String> labels;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final label in labels)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.brassWash,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: AppTypography.badgeText(color: AppColors.oxford),
          ),
        ),
    ],
  );
}

/// Wire case-state → localized label (unknown states pass through raw).
String caseStateLabel(String state, AppLocalizations l10n) => switch (state) {
  'created' => l10n.caseStateCreated,
  'active' => l10n.caseStateActive,
  'closed' => l10n.caseStateClosed,
  'archived' => l10n.caseStateArchived,
  _ => state,
};
