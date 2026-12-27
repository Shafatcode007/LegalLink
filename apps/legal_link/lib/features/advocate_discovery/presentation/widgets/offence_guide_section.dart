import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/shared/shared.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/offence.dart';
import '../../domain/repositories/advocate_discovery_repository.dart';
import '../providers/advocate_discovery_providers.dart';
import 'offence_picker_sheet.dart';

/// Offence descriptions and punishments under a lookup result. Shows the
/// section recorded for the case when there is one; otherwise common offences
/// for the case type, labelled as possibilities and never as the charge.
class OffenceGuideSection extends ConsumerStatefulWidget {
  const OffenceGuideSection({
    required this.caseType,
    this.caseId,
    this.canEdit = false,
    super.key,
  });

  final String? caseType;

  /// Set only for the caller's own case.
  final String? caseId;
  final bool canEdit;

  @override
  ConsumerState<OffenceGuideSection> createState() =>
      _OffenceGuideSectionState();
}

class _OffenceGuideSectionState extends ConsumerState<OffenceGuideSection> {
  static const _previewCount = 3;
  bool _showAll = false;

  ({String? caseType, String? caseId}) get _key =>
      (caseType: widget.caseType, caseId: widget.caseId);

  Future<void> _choose(Offence? current) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = AppLocalizations.of(context);
    final choice = await showOffencePicker(
      context,
      caseType: widget.caseType!,
      canClear: current != null,
    );
    if (choice == null || !mounted) return;
    try {
      await ref
          .read(advocateDiscoveryRepositoryProvider)
          .setCaseOffence(caseId: widget.caseId!, offenceId: choice.offenceId);
      if (!mounted) return;
      ref.invalidate(offenceGuideProvider(_key));
      messenger?.showSnackBar(SnackBar(content: Text(l10n.offenceSaved)));
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(describeFailure(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.caseType;
    if (type == null || type.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return ref
        .watch(offenceGuideProvider(_key))
        .when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              l10n.offenceLoadFailed,
              style: AppTypography.caption(color: AppColors.oxfordMuted),
            ),
          ),
          data: (guide) => guide.known == null && guide.possible.isEmpty
              ? const SizedBox.shrink()
              : _content(guide, l10n),
        );
  }

  Widget _content(OffenceGuide guide, AppLocalizations l10n) {
    final known = guide.known;
    final shown = known != null
        ? [known]
        : guide.possible.take(_showAll ? guide.possible.length : _previewCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(
          known != null ? l10n.offenceKnownTitle : l10n.offencePossibleTitle,
          style: AppTypography.label(),
        ),
        if (known == null) ...[
          const SizedBox(height: 4),
          Text(
            l10n.offencePossibleNote,
            style: AppTypography.caption(color: AppColors.oxfordSoft),
          ),
        ],
        const SizedBox(height: 8),
        for (final offence in shown) _OffenceCard(offence: offence),
        if (known == null && !_showAll && guide.possible.length > shown.length)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => setState(() => _showAll = true),
            child: Text(l10n.offenceShowAll(guide.possible.length)),
          ),
        Text(
          l10n.offenceDisclaimer,
          style: AppTypography.caption(color: AppColors.oxfordMuted),
        ),
        if (widget.canEdit && widget.caseId != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _choose(known),
            icon: const Icon(Icons.gavel_rounded),
            label: Text(
              known != null
                  ? l10n.offenceChangeAction
                  : l10n.offenceChooseAction,
            ),
          ),
        ],
      ],
    );
  }
}

class _OffenceCard extends StatelessWidget {
  const _OffenceCard({required this.offence});

  final Offence offence;

  Future<void> _openSource(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failed = AppLocalizations.of(context).lawsLinkFailed;
    var launched = false;
    try {
      launched = await launchUrl(
        Uri.parse(offence.sourceUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      launched = false;
    }
    if (!launched) messenger?.showSnackBar(SnackBar(content: Text(failed)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      decoration: BoxDecoration(
        color: AppColors.parchment,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            offence.titleFor(language),
            style: AppTypography.uiBody(
              fontWeight: FontWeight.w600,
              color: AppColors.oxford,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            offence.descriptionFor(language),
            style: AppTypography.uiBody(
              fontSize: 14,
              color: AppColors.oxfordSoft,
            ),
          ),
          const SizedBox(height: 8),
          Text(l10n.offencePunishmentLabel, style: AppTypography.label()),
          Text(
            offence.punishmentFor(language),
            style: AppTypography.uiBody(fontSize: 14, color: AppColors.oxford),
          ),
          _sourceLink(context, l10n),
          Text(
            l10n.offenceCheckedOn(offence.sourceAsOf),
            style: AppTypography.caption(color: AppColors.oxfordMuted),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _sourceLink(BuildContext context, AppLocalizations l10n) =>
      TextButton.icon(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: EdgeInsets.zero,
          alignment: Alignment.centerLeft,
        ),
        onPressed: () => _openSource(context),
        icon: const Icon(Icons.open_in_new, size: 18),
        label: Text(
          l10n.offenceLawReference(offence.lawTitle, offence.section),
        ),
      );
}
