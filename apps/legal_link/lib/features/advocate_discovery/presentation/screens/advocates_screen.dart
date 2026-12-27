import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../core/widgets/nav_app_bar_controls.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/advocate_search_filter.dart';
import '../providers/advocate_discovery_providers.dart';
import '../widgets/advocate_card.dart';
import '../widgets/advocate_filter_sheet.dart';
import '../widgets/case_type_labels.dart';

/// Find an Advocate directory (`/advocates`). Accepts optional
/// `?type=&district=&court=` presets (Find Specialist Advocate
/// navigation from `/cases/:caseId`). Verified results only; neutral
/// ranking explainer (no win-rate, ADR-014).
class AdvocatesScreen extends ConsumerStatefulWidget {
  const AdvocatesScreen({
    this.initialType,
    this.initialDistrict,
    this.initialCourt,
    this.requiredType,
    super.key,
  });

  final String? initialType;
  final String? initialDistrict;
  final String? initialCourt;
  final String? requiredType;

  @override
  ConsumerState<AdvocatesScreen> createState() => _AdvocatesScreenState();
}

class _AdvocatesScreenState extends ConsumerState<AdvocatesScreen> {
  late final TextEditingController _search = TextEditingController();
  late AdvocateSearchFilter _filter = AdvocateSearchFilter(
    type: widget.requiredType ?? _nullIfBlank(widget.initialType),
    district: _nullIfBlank(widget.initialDistrict),
    court: _nullIfBlank(widget.initialCourt),
  );

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(advocateSearchProvider.notifier).search(_filter);
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(advocateSearchProvider);
    // Threaded request context: /cases/:caseId sends ?requestCaseId=… so
    // the Request Advocate sheet can pre-select the originating case.
    // (Named requestCaseId on purpose — router.dart's live-mode UUID guard
    // scans any route's ?caseId= and would bounce non-UUID values.)
    final routedCaseId = GoRouterState.of(context)
        .uri
        .queryParameters['requestCaseId'];
    return BackToHomePopScope(
      fallbackRoute: '/home',
      child: Scaffold(
        backgroundColor: AppColors.parchment,
        appBar: AppBar(
          backgroundColor: AppColors.parchment,
          automaticallyImplyLeading: false,
          leading: const CaseNavLeadingButton(fallbackRoute: '/home'),
          title: Text(
            l10n.advocateDirectoryTitle,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
          actions: const [GoHomeActionButton(homeRoute: '/home')],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  _searchBar(l10n),
                  _filterRow(l10n, state),
                  _rankingExplainer(l10n),
                  Expanded(child: _results(l10n, state, routedCaseId)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _searchBar(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
    child: MinTapTarget(
      child: TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        onSubmitted: _applyQuery,
        decoration: InputDecoration(
          hintText: l10n.searchAdvocateHint,
          prefixIcon: const Icon(Icons.search_rounded),
          border: const OutlineInputBorder(),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 14,
          ),
        ),
      ),
    ),
  );

  Widget _filterRow(AppLocalizations l10n, AdvocateSearchState state) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Row(
          children: [
            Expanded(child: _activeFilterChips(l10n)),
            AppButton.secondary(
              label: l10n.filtersAction,
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => _openFilters(l10n),
            ),
          ],
        ),
      );

  Widget _activeFilterChips(AppLocalizations l10n) {
    final chips = <Widget>[];
    if (_filter.type != null) {
      chips.add(_chip(caseTypeLabel(_filter.type!, l10n)));
    }
    if (_filter.district != null) chips.add(_chip(_filter.district!));
    if (_filter.court != null) chips.add(_chip(_filter.court!));
    if (_filter.minYears != null) {
      chips.add(_chip('${_filter.minYears}+ ${l10n.yearsUnit}'));
    }
    if (_filter.lang != null) chips.add(_chip(_filter.lang!.toUpperCase()));
    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 8, children: chips);
  }

  Widget _chip(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: AppColors.brassWash,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: AppTypography.badgeText(fontSize: 12, color: AppColors.brass),
    ),
  );

  Widget _rankingExplainer(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
    child: Text(
      l10n.rankingExplainer,
      style: AppTypography.caption(color: AppColors.oxfordMuted),
    ),
  );

  Widget _results(
    AppLocalizations l10n,
    AdvocateSearchState state,
    String? routedCaseId,
  ) {
    if (widget.requiredType != null) {
      if (state.filter.type != widget.requiredType || state.isLoading) {
        return _skeletons();
      }
      if (state.errorMessage != null) return _error(l10n, state.errorMessage!);
    }
    if (state.isLoading && state.advocates.isEmpty) {
      return _skeletons();
    }
    if (state.errorMessage != null && state.advocates.isEmpty) {
      return _error(l10n, state.errorMessage!);
    }
    if (state.advocates.isEmpty) {
      return _empty(l10n);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        if (state.fromCache) _staleness(l10n, state.cachedAt),
        for (final advocate in state.advocates)
          if (widget.requiredType == null ||
              advocate.specializations.contains(widget.requiredType))
            AdvocateCard(
              advocate: advocate,
              onTap: () =>
                  context.push(advocateProfilePath(advocate.id, routedCaseId)),
            ),
      ],
    );
  }

  Widget _staleness(AppLocalizations l10n, DateTime? cachedAt) {
    final when = cachedAt == null
        ? ''
        : ' — ${l10n.lastUpdated(_formatTime(cachedAt))}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        '${l10n.showingCachedData}$when',
        style: AppTypography.caption(color: AppColors.stoneText),
      ),
    );
  }

  String _formatTime(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  Widget _skeletons() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: [
      for (var i = 0; i < 3; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: LegalSkeletonLoader(
            width: double.infinity,
            height: 148,
            borderRadius: 16,
          ),
        ),
    ],
  );

  Widget _empty(AppLocalizations l10n) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.gavel_rounded, size: 64, color: AppColors.stone),
          const SizedBox(height: 16),
          Text(l10n.noAdvocatesFound, style: AppTypography.displayHeading()),
          const SizedBox(height: 8),
          Text(
            l10n.noAdvocatesBody,
            style: AppTypography.uiBody(color: AppColors.oxfordSoft),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          AppButton.secondary(
            label: l10n.clearFiltersAction,
            icon: const Icon(Icons.filter_alt_off_outlined),
            onPressed: _clearFilters,
          ),
        ],
      ),
    ),
  );

  Widget _error(AppLocalizations l10n, String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_rounded, size: 56, color: AppColors.stone),
          const SizedBox(height: 16),
          Text(message, style: AppTypography.uiBody()),
          const SizedBox(height: 16),
          AppButton.primary(
            label: l10n.loadFailedRetry,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () =>
                ref.read(advocateSearchProvider.notifier).search(_filter),
          ),
        ],
      ),
    ),
  );

  void _openFilters(AppLocalizations l10n) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.parchmentElevated,
      builder: (_) => AdvocateFilterSheet(
        initial: _filter,
        requiredType: widget.requiredType,
        onApply: (filter) {
          setState(() => _filter = filter.copyWith(type: widget.requiredType));
          ref.read(advocateSearchProvider.notifier).search(_filter);
        },
      ),
    );
  }

  void _applyQuery(String value) {
    final query = value.trim().isEmpty ? null : value.trim();
    setState(() {
      _filter = _filter.copyWith(query: query, clearQuery: query == null);
    });
    ref.read(advocateSearchProvider.notifier).search(_filter);
  }

  void _clearFilters() {
    _search.clear();
    setState(() => _filter = AdvocateSearchFilter(type: widget.requiredType));
    ref.read(advocateSearchProvider.notifier).search(_filter);
  }

  static String? _nullIfBlank(String? value) =>
      (value == null || value.trim().isEmpty) ? null : value.trim();
}

/// Loads the actual case category before opening case-specific discovery.
class CaseAdvocatesScreen extends ConsumerWidget {
  const CaseAdvocatesScreen({required this.caseId, super.key});

  final String caseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final cases = ref.watch(unassignedClientCasesProvider);
    final item = cases.asData?.value
        .where((item) => item.id == caseId)
        .firstOrNull;
    if (item != null) {
      return AdvocatesScreen(
        key: ValueKey((item.id, item.caseType)),
        requiredType: item.caseType,
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.advocateDirectoryTitle)),
      body: Center(
        child: cases.isLoading
            ? const LegalSkeletonLoader(width: 280, height: 96)
            : cases.hasError
            ? AppButton.secondary(
                label: l.retryAction,
                onPressed: () => ref.invalidate(unassignedClientCasesProvider),
              )
            : Text(l.caseReplacementUnavailable),
      ),
    );
  }
}

/// Profile path preserving the threaded `requestCaseId` context.
///
/// Pure builder (unit-tested without driving router pushes — container-
/// level push is a no-op inside widget tests). Named `requestCaseId` on
/// purpose: router.dart's live-mode UUID guard scans any route's
/// `queryParameters['caseId']` and would bounce non-UUID values to /home.
String advocateProfilePath(String id, String? caseId) {
  final base = '/advocates/$id';
  if (caseId == null || caseId.isEmpty) return base;
  return '$base?requestCaseId=${Uri.encodeComponent(caseId)}';
}
