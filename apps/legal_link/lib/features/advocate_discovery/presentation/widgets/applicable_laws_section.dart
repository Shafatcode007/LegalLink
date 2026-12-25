import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/shared/shared.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/legal_statute.dart';
import '../providers/advocate_discovery_providers.dart';

/// Compact "Applicable Laws / প্রযোজ্য আইনসমূহ" section for the lookup
/// result tiers (PR #83). Decorative by design: while loading or on any
/// error it stays silent (a failed catalog read must never block or
/// degrade the primary lookup result). Metadata-only rows from
/// get_statutes_for_case_type; tapping opens the official bdlaws source
/// via url_launcher with a graceful Bangla failure snackbar.
class ApplicableLawsSection extends ConsumerWidget {
  const ApplicableLawsSection({
    required this.caseType,
    this.limit = 4,
    this.topSpacing = 0,
    super.key,
  });

  /// Wire case type ('bail'…'women_child'); null/empty hides the section
  /// (tier 3 gates on the RPC's suggested-type hint being non-null).
  final String? caseType;
  final int limit;

  /// Spacing ABOVE the header, applied only while visible (stays silent
  /// with the rest of the section when loading/empty/error).
  final double topSpacing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = caseType;
    if (type == null || type.isEmpty) return const SizedBox.shrink();
    final asyncValue = ref.watch(statutesForCaseTypeProvider(type));
    // Decorative section: loading/error stay silent so a failed catalog
    // read never blocks or degrades the primary lookup result.
    return asyncValue.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (laws) => laws.isEmpty
          ? const SizedBox.shrink()
          : ApplicableLawsList(
              laws: laws.take(limit).toList(),
              topSpacing: topSpacing,
            ),
    );
  }
}

/// Reusable statutes renderer (header + tiles + verify disclaimer) for any
/// already-fetched citation list — PR #84 reuses this inside the triage
/// result view and the notice editor, where rows come from the AI response
/// instead of a provider watch. Vertical-stack layout: zero horizontal
/// overflow at textScale 2.0 / 360px.
class ApplicableLawsList extends StatelessWidget {
  const ApplicableLawsList({
    required this.laws,
    this.topSpacing = 0,
    super.key,
  });

  final List<LegalStatuteRef> laws;
  final double topSpacing;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (topSpacing > 0) SizedBox(height: topSpacing),
      Text(
        AppLocalizations.of(context).applicableLawsTitle,
        style: AppTypography.label(),
      ),
      const SizedBox(height: 8),
      for (final law in laws) _LawTile(law: law),
      const _Disclaimer(),
    ],
  );
}

class _LawTile extends StatelessWidget {
  const _LawTile({required this.law});

  final LegalStatuteRef law;

  Future<void> _open(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    var launched = false;
    try {
      launched = await launchUrl(
        Uri.parse(law.sourceUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      launched = false;
    }
    if (!launched && context.mounted) {
      messenger?.showSnackBar(SnackBar(content: Text(l10n.lawsLinkFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final note = law.noteFor(languageCode);
    final amendment = law.amendmentNoteFor(languageCode);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MinTapTarget(
        child: InkWell(
          onTap: () => _open(context),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.parchment,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _body(l10n, languageCode, note, amendment)),
                const SizedBox(width: 8),
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.open_in_new,
                    size: 18,
                    color: AppColors.brass,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Vertical stack only — zero horizontal overflow risk at textScale 2.0
  // on 360px surfaces (same bar as the VerifiedBadge Flexible fix).
  Widget _body(
    AppLocalizations l10n,
    String languageCode,
    String? note,
    String? amendment,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${law.title}, ${law.year}',
        style: AppTypography.uiBody(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.oxford,
        ),
      ),
      if (note != null) ...[
        const SizedBox(height: 4),
        Text(note, style: AppTypography.caption(color: AppColors.oxfordSoft)),
      ],
      if (law.needs2026Review) ...[
        const SizedBox(height: 6),
        _reviewBadge(l10n),
      ],
      if (amendment != null) ...[
        const SizedBox(height: 4),
        Text(
          amendment,
          style: AppTypography.caption(color: AppColors.oxfordMuted),
        ),
      ],
    ],
  );

  Widget _reviewBadge(AppLocalizations l10n) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.burgundyWash,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      l10n.lawReviewBadge,
      style: AppTypography.badgeText(color: AppColors.burgundy),
    ),
  );
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      AppLocalizations.of(context).lawsVerifyDisclaimer,
      style: AppTypography.caption(color: AppColors.oxfordMuted),
    ),
  );
}
