import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/offence.dart';
import '../providers/advocate_discovery_providers.dart';

/// The picker's answer; a null [offenceId] clears the recorded section.
typedef OffenceChoice = ({String? offenceId});

/// Lets the user pick the law section written in their case papers. Returns
/// null when dismissed.
Future<OffenceChoice?> showOffencePicker(
  BuildContext context, {
  required String caseType,
  required bool canClear,
}) => showModalBottomSheet<OffenceChoice>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.parchment,
  builder: (_) => FractionallySizedBox(
    heightFactor: 0.9,
    child: _OffencePicker(caseType: caseType, canClear: canClear),
  ),
);

class _OffencePicker extends ConsumerStatefulWidget {
  const _OffencePicker({required this.caseType, required this.canClear});

  final String caseType;
  final bool canClear;

  @override
  ConsumerState<_OffencePicker> createState() => _OffencePickerState();
}

class _OffencePickerState extends ConsumerState<_OffencePicker> {
  static const _everything = (caseType: null, caseId: null);
  String _query = '';

  /// Matches for the case's own type come first. Bail entries describe a
  /// procedure, not an offence, so they are never a case's law section.
  List<Offence> _visible(OffenceGuide guide) {
    final matches = guide.possible.where(
      (o) => o.caseType != 'bail' && o.matches(_query),
    );
    return [
      ...matches.where((o) => o.caseType == widget.caseType),
      ...matches.where((o) => o.caseType != widget.caseType),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _header(l10n)),
          ref
              .watch(offenceGuideProvider(_everything))
              .when(
                loading: () => const SliverToBoxAdapter(
                  child: LegalSkeletonLoader(
                    width: double.infinity,
                    height: 120,
                    borderRadius: 12,
                  ),
                ),
                error: (e, _) =>
                    SliverToBoxAdapter(child: Text(describeFailure(e))),
                data: (guide) => _results(_visible(guide), l10n),
              ),
        ],
      ),
    );
  }

  Widget _header(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        l10n.offencePickerTitle,
        style: AppTypography.displayHeading(fontSize: 20),
      ),
      const SizedBox(height: 4),
      Text(
        l10n.offencePickerHelp,
        style: AppTypography.uiBody(fontSize: 14, color: AppColors.oxfordSoft),
      ),
      const SizedBox(height: 12),
      TextField(
        decoration: InputDecoration(
          labelText: l10n.offenceSearchHint,
          prefixIcon: const Icon(Icons.search_rounded),
          border: const OutlineInputBorder(),
        ),
        onChanged: (value) => setState(() => _query = value),
      ),
      if (widget.canClear)
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.pop(context, (offenceId: null)),
          child: Text(l10n.offenceClearAction),
        ),
      const SizedBox(height: 8),
    ],
  );

  Widget _results(List<Offence> offences, AppLocalizations l10n) {
    if (offences.isEmpty) {
      return SliverToBoxAdapter(child: Text(l10n.offenceNoMatch));
    }
    final language = Localizations.localeOf(context).languageCode;
    return SliverList.builder(
      itemCount: offences.length,
      itemBuilder: (context, index) {
        final offence = offences[index];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(offence.titleFor(language)),
          subtitle: Text(
            l10n.offenceLawReference(offence.lawTitle, offence.section),
          ),
          onTap: () => Navigator.pop(context, (offenceId: offence.id)),
        );
      },
    );
  }
}
