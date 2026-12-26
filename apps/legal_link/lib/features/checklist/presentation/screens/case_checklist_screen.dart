import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/app_mode.dart';
import '../../../../core/widgets/nav_app_bar_controls.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../../auth/domain/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../documents/presentation/screens/case_files_screen.dart';
import '../../domain/entities/checklist_item.dart';
import '../notifiers/checklist_notifier.dart';
import '../widgets/checklist_header_summary.dart';
import '../widgets/checklist_item_tile.dart';
import '../widgets/checklist_reject_dialog.dart';

/// Responsive Case Document Checklist screen (Sprint 3 B1, B2, B3, B5).
///
/// Renders `suggested_pending_advocate -> approved` transitions, the Forest
/// "Approved by your lawyer" badge vs neutral "Suggested" styling, and the
/// permanent client disclaimer banner on both Web and Android.
class CaseChecklistScreen extends ConsumerStatefulWidget {
  const CaseChecklistScreen({
    super.key,
    required this.caseId,
    this.initialAdvocateView,
    this.hasAssignedAdvocate = true,
  });

  final String caseId;
  final bool? initialAdvocateView;
  final bool hasAssignedAdvocate;

  @override
  ConsumerState<CaseChecklistScreen> createState() =>
      _CaseChecklistScreenState();
}

class _CaseChecklistScreenState extends ConsumerState<CaseChecklistScreen> {
  bool? _advocateViewOverride;

  @override
  void initState() {
    super.initState();
    _advocateViewOverride = widget.initialAdvocateView;
    Future.microtask(_loadIfNeeded);
  }

  void _loadIfNeeded() {
    if (!mounted) return;
    final state = ref.read(checklistProvider);
    if (ref.read(appModeProvider) != AppMode.demo ||
        state.caseId != widget.caseId ||
        state.items.isEmpty) {
      ref
          .read(checklistProvider.notifier)
          .load(widget.caseId, hasAssignedAdvocate: widget.hasAssignedAdvocate);
    }
  }

  bool _resolveIsAdvocateView(UserRole? role) {
    if (_advocateViewOverride != null) return _advocateViewOverride!;
    return role == UserRole.advocate;
  }

  bool _canToggleRole(AppMode mode) => mode == AppMode.demo;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(checklistProvider);
    final auth = ref.watch(authControllerProvider);
    final mode = ref.watch(appModeProvider);
    final isAdvocate = _resolveIsAdvocateView(auth.user?.role);

    return Scaffold(
      backgroundColor: AppColors.parchment,
      appBar: _buildAppBar(),
      body: SafeArea(
        child: _buildBody(
          context,
          state: state,
          isAdvocate: isAdvocate,
          showToggle: _canToggleRole(mode),
          advocateId: auth.user?.id ?? 'adv-demo',
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final hasRouter =
        GoRouter.maybeOf(context) != null &&
        Localizations.of<AppLocalizations>(context, AppLocalizations) != null;
    return AppBar(
      backgroundColor: AppColors.parchment,
      surfaceTintColor: Colors.transparent,
      leading: hasRouter
          ? CaseNavLeadingButton(
              fallbackRoute: '/cases/${Uri.encodeComponent(widget.caseId)}',
            )
          : null,
      actions: [if (hasRouter) const GoHomeActionButton(homeRoute: '/home')],
      title: Text(
        'মামলার নথির চেকলিস্ট',
        style: AppTypography.displayHeading(fontSize: 20),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(color: AppColors.stone, height: 1),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required ChecklistState state,
    required bool isAdvocate,
    required bool showToggle,
    required String advocateId,
  }) {
    if (state.isLoading && state.items.isEmpty) {
      return const Center(
        child: GavelBreathingRingLoader(message: 'নথির তালিকা লোড হচ্ছে…'),
      );
    }
    if (state.errorMessage != null && state.items.isEmpty) {
      return _buildErrorState(state.errorMessage!);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 780;
        return isWide
            ? _buildWideLayout(
                context,
                state,
                isAdvocate,
                showToggle,
                advocateId,
              )
            : _buildMobileLayout(
                context,
                state,
                isAdvocate,
                showToggle,
                advocateId,
              );
      },
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    ChecklistState state,
    bool isAdvocate,
    bool showToggle,
    String advocateId,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context, state, isAdvocate, showToggle, advocateId),
              const SizedBox(height: 16),
              if (!isAdvocate) ...[
                AiDisclaimerBanner(
                  showNoAdvocateWarning: !state.hasAssignedAdvocate,
                ),
                const SizedBox(height: 20),
              ],
              _buildChecklistSections(context, state, isAdvocate, advocateId),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWideLayout(
    BuildContext context,
    ChecklistState state,
    bool isAdvocate,
    bool showToggle,
    String advocateId,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 360,
                child: _buildWideLeftRail(
                  context,
                  state,
                  isAdvocate,
                  showToggle,
                  advocateId,
                ),
              ),
              const SizedBox(width: 28),
              Expanded(
                child: _buildChecklistSections(
                  context,
                  state,
                  isAdvocate,
                  advocateId,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWideLeftRail(
    BuildContext context,
    ChecklistState state,
    bool isAdvocate,
    bool showToggle,
    String advocateId,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(context, state, isAdvocate, showToggle, advocateId),
        if (!isAdvocate) ...[
          const SizedBox(height: 16),
          AiDisclaimerBanner(showNoAdvocateWarning: !state.hasAssignedAdvocate),
        ],
      ],
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ChecklistState state,
    bool isAdvocate,
    bool showToggle,
    String advocateId,
  ) {
    final notifier = ref.read(checklistProvider.notifier);
    return ChecklistHeaderSummary(
      caseId: widget.caseId,
      state: state,
      isAdvocateView: isAdvocate,
      showRoleToggle: showToggle,
      onRoleToggle: (value) => setState(() => _advocateViewOverride = value),
      onApproveAll: () => notifier.approveAllPending(advocateId: advocateId),
      onOpenTriage: () => _openTriage(context),
    );
  }

  Widget _buildChecklistSections(
    BuildContext context,
    ChecklistState state,
    bool isAdvocate,
    String advocateId,
  ) {
    if (state.items.isEmpty) {
      return _buildEmptyState(context);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFilterBar(state),
        const SizedBox(height: 16),
        _buildImportanceGroups(context, state, isAdvocate, advocateId),
      ],
    );
  }

  Widget _buildImportanceGroups(
    BuildContext context,
    ChecklistState state,
    bool isAdvocate,
    String advocateId,
  ) {
    final high = state.itemsForImportance(ChecklistImportance.high);
    final medium = state.itemsForImportance(ChecklistImportance.medium);
    final low = state.itemsForImportance(ChecklistImportance.low);
    if (high.isEmpty && medium.isEmpty && low.isEmpty) {
      return _buildEmptyFilterCard();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildGroup(
          context,
          title: 'অত্যন্ত প্রয়োজনীয় (Critical)',
          items: high,
          state: state,
          isAdvocate: isAdvocate,
          advocateId: advocateId,
        ),
        _buildGroup(
          context,
          title: 'প্রয়োজনীয় (Required)',
          items: medium,
          state: state,
          isAdvocate: isAdvocate,
          advocateId: advocateId,
        ),
        _buildGroup(
          context,
          title: 'বিকল্প (Optional)',
          items: low,
          state: state,
          isAdvocate: isAdvocate,
          advocateId: advocateId,
        ),
      ],
    );
  }

  Widget _buildFilterBar(ChecklistState state) {
    final notifier = ref.read(checklistProvider.notifier);
    final filters = [
      (ChecklistFilter.all, 'সব (${state.totalCount})'),
      (ChecklistFilter.suggested, 'প্রস্তাবিত (${state.suggestedCount})'),
      (ChecklistFilter.approved, 'অনুমোদিত (${state.approvedCount})'),
      (ChecklistFilter.uploaded, 'আপলোড (${state.uploadedCount})'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in filters)
          MinTapTarget(
            minHeight: 48,
            minWidth: 48,
            child: ChoiceChip(
              label: Text(entry.$2, style: AppTypography.caption(fontSize: 12)),
              selected: state.filter == entry.$1,
              selectedColor: AppColors.brassWash,
              backgroundColor: AppColors.parchmentElevated,
              side: BorderSide(
                color: state.filter == entry.$1
                    ? AppColors.brass
                    : AppColors.stone,
              ),
              onSelected: (_) => notifier.setFilter(entry.$1),
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyFilterCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.stone),
      ),
      child: Text(
        'এই ফিল্টারে কোনো নথি নেই।',
        style: AppTypography.banglaBody(
          fontSize: 16,
          color: AppColors.oxfordSoft,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildGroup(
    BuildContext context, {
    required String title,
    required List<ChecklistItem> items,
    required ChecklistState state,
    required bool isAdvocate,
    required String advocateId,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();
    final notifier = ref.read(checklistProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.displayHeading(fontSize: 18)),
          const Divider(color: AppColors.stone, height: 18),
          for (final item in items) ...[
            ..._checklistItem(item, state, isAdvocate, advocateId, notifier),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  List<Widget> _checklistItem(
    ChecklistItem item,
    ChecklistState state,
    bool isAdvocate,
    String advocateId,
    ChecklistNotifier notifier,
  ) {
    final live = ref.watch(appModeProvider) == AppMode.live;
    return [
      ChecklistItemTile(
        item: item,
        isAdvocateView: isAdvocate,
        isBusy: state.isUpdating(item.id),
        onApprove: () => notifier.approveItem(item.id, advocateId: advocateId),
        onReject: () => _confirmReject(context, notifier, item),
        onUpload: live
            ? () => _openItemFiles(item, notifier, markUploaded: true)
            : () => notifier.markUploaded(item.id),
      ),
      if (live && (isAdvocate || !item.status.isApproved))
        TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          icon: const Icon(Icons.folder_open_outlined),
          label: Text(AppLocalizations.of(context).caseFilesTitle),
          onPressed: () => _openItemFiles(item, notifier),
        ),
    ];
  }

  void _openItemFiles(
    ChecklistItem item,
    ChecklistNotifier notifier, {
    bool markUploaded = false,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CaseFilesScreen(
          caseId: widget.caseId,
          checklistItemId: item.id,
          checklistLabel: item.itemNameBn,
          onShared: markUploaded ? () => notifier.markUploaded(item.id) : null,
        ),
      ),
    );
  }

  Future<void> _confirmReject(
    BuildContext context,
    ChecklistNotifier notifier,
    ChecklistItem item,
  ) async {
    final reason = await ChecklistRejectDialog.show(
      context,
      itemNameBn: item.itemNameBn,
    );
    if (reason != null && reason.isNotEmpty) {
      await notifier.rejectItem(item.id, reason);
    }
  }

  void _openTriage(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/triage?caseId=${Uri.encodeComponent(widget.caseId)}');
    }
  }

  Widget _buildEmptyState(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stone),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.folder_outlined,
            size: 56,
            color: AppColors.stoneText,
          ),
          const SizedBox(height: 12),
          Text(
            'এখনো কোনো নথির তালিকা নেই',
            style: AppTypography.displayHeading(fontSize: 20),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'প্রাথমিক প্রশ্নোত্তর পূরণ করলে আপনার মামলার জন্য প্রস্তাবিত নথির তালিকা তৈরি হবে।',
            style: AppTypography.banglaBody(
              fontSize: 16,
              color: AppColors.oxfordSoft,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          AppButton.primary(
            label: 'প্রশ্নোত্তর শুরু করুন (Triage Q&A)',
            icon: const Icon(Icons.quiz_outlined),
            onPressed: () => _openTriage(context),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 48,
              color: AppColors.burgundy,
            ),
            const SizedBox(height: 12),
            Text(
              'নথির তালিকা লোড করা যায়নি',
              style: AppTypography.displayHeading(fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: AppTypography.caption(color: AppColors.oxfordMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            AppButton.primary(
              label: 'আবার চেষ্টা করুন (Retry)',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => ref
                  .read(checklistProvider.notifier)
                  .load(
                    widget.caseId,
                    hasAssignedAdvocate: widget.hasAssignedAdvocate,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
