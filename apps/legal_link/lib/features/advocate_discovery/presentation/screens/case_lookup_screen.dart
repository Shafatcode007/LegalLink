import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../core/widgets/nav_app_bar_controls.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/case_lookup.dart';
import '../../domain/use_cases/lookup_case_by_number.dart';
import '../providers/advocate_discovery_providers.dart';
import '../widgets/case_lookup_result_views.dart';

/// Find Case Details by Case Number (`/cases/lookup`) — the 3-tier
/// privacy-safe client workflow (PRD §18 / TRD §20): own case → public
/// cause-list snapshot → honest not-found with an editable suggested type.
/// Live-only lookups: errors and offline states render an error card with
/// Retry and NEVER a fake not_found.
class CaseLookupScreen extends ConsumerStatefulWidget {
  const CaseLookupScreen({super.key});

  @override
  ConsumerState<CaseLookupScreen> createState() => _CaseLookupScreenState();
}

class _CaseLookupScreenState extends ConsumerState<CaseLookupScreen> {
  final _caseNumber = TextEditingController(text: '');
  final _district = TextEditingController();
  final _court = TextEditingController();

  CaseLookupQuery? _query;
  String? _inlineError;
  String? _addingRecordId;

  @override
  void dispose() {
    _caseNumber.dispose();
    _district.dispose();
    _court.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = AppLocalizations.of(context);
    final raw = _caseNumber.text.trim();
    if (raw.length < LookupCaseByNumber.minLength) {
      setState(() => _inlineError = l10n.caseNumberTooShort);
      return;
    }
    setState(() {
      _inlineError = null;
      _query = CaseLookupQuery(
        caseNumber: raw,
        district: _blankToNull(_district.text),
        court: _blankToNull(_court.text),
      );
    });
  }

  Future<void> _addRecord(PublicCaseRecord record) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final router = GoRouter.maybeOf(context);
    final l10n = AppLocalizations.of(context);
    setState(() => _addingRecordId = record.id);
    try {
      final brief = await ref.read(createClientCaseFromRecordProvider)(
        publicRecordId: record.id,
      );
      if (!mounted) return;
      messenger?.showSnackBar(SnackBar(content: Text(l10n.recordAddedToCases)));
      router?.push('/cases/${Uri.encodeComponent(brief.id)}');
    } catch (e) {
      if (mounted) {
        messenger?.showSnackBar(SnackBar(content: Text(describeFailure(e))));
      }
    } finally {
      if (mounted) setState(() => _addingRecordId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return BackToHomePopScope(
      fallbackRoute: '/cases',
      child: Scaffold(
        backgroundColor: AppColors.parchment,
        appBar: AppBar(
          backgroundColor: AppColors.parchment,
          automaticallyImplyLeading: false,
          leading: const CaseNavLeadingButton(fallbackRoute: '/cases'),
          title: Text(
            l10n.caseLookupTitle,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
          actions: const [GoHomeActionButton(homeRoute: '/home')],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [..._searchForm(l10n), _resultsSection()],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Intro + the three search inputs + the single Brass CTA.
  List<Widget> _searchForm(AppLocalizations l10n) => [
    Text(
      l10n.caseLookupIntro,
      style: AppTypography.uiBody(color: AppColors.oxfordSoft),
    ),
    const SizedBox(height: 8),
    Text(
      l10n.caseLookupScopeNotice,
      style: AppTypography.caption(color: AppColors.oxfordMuted),
    ),
    const SizedBox(height: 20),
    _searchField(
      l10n.caseNumberSearchLabel,
      _caseNumber,
      hint: l10n.caseNumberHint,
      maxLength: LookupCaseByNumber.maxLength,
      errorText: _inlineError,
    ),
    _searchField(
      '${l10n.districtLabel} (${l10n.optionalTag})',
      _district,
      maxLength: 60,
    ),
    _searchField(
      '${l10n.courtLabel} (${l10n.optionalTag})',
      _court,
      maxLength: 120,
    ),
    const SizedBox(height: 4),
    AppButton.primary(
      label: l10n.searchCaseAction,
      icon: const Icon(Icons.search_rounded),
      isFullWidth: true,
      onPressed: _submit,
    ),
  ];

  Widget _resultsSection() {
    final query = _query;
    if (query == null) return const SizedBox.shrink();
    final asyncValue = ref.watch(caseLookupProvider(query));
    return asyncValue.when(
      loading: () => const _ResultsSkeleton(),
      error: (e, _) => CaseLookupErrorCard(
        message: describeFailure(e),
        onRetry: () => ref.invalidate(caseLookupProvider(query)),
      ),
      data: (result) => switch (result.source) {
        CaseLookupSource.ownCase => OwnCaseResultView(
          result: result,
          onOpen: () =>
              GoRouter.of(context)
                  .push('/cases/${Uri.encodeComponent(result.ownCaseId!)}'),
        ),
        CaseLookupSource.publicRecord => PublicRecordResultView(
          result: result,
          onAdd: _addRecord,
          addingRecordId: _addingRecordId,
        ),
        CaseLookupSource.notFound => NotFoundResultView(
          result: result,
          query: query,
        ),
      },
    );
  }

  Widget _searchField(
    String label,
    TextEditingController controller, {
    String? hint,
    int maxLength = 200,
    String? errorText,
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
              maxLength: maxLength,
              decoration: InputDecoration(
                hintText: hint,
                border: const OutlineInputBorder(),
                isDense: true,
                errorText: errorText,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultsSkeleton extends StatelessWidget {
  const _ResultsSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(height: 20),
      LegalSkeletonLoader(
        width: double.infinity,
        height: 120,
        borderRadius: 16,
      ),
      SizedBox(height: 12),
      LegalSkeletonLoader(width: double.infinity, height: 56, borderRadius: 12),
    ],
  );
}

String? _blankToNull(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
