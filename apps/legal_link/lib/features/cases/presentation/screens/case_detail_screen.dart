import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/app_mode.dart';
import '../../../../shared/shared.dart';
import '../../../auth/domain/user_role.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../domain/entities/case_detail.dart';
import 'notices.dart';
import 'billing.dart';
import '../../domain/hearing_outbox.dart';
import '../notifiers/case_detail_notifier.dart';
import '../widgets/case_header_card.dart';
import '../widgets/hearing_timeline_tile.dart';

/// Responsive Case Detail & Chronological Hearing Timeline screen (Sprint 4 S4-1..S4-5).
class CaseDetailScreen extends ConsumerStatefulWidget {
  const CaseDetailScreen({
    super.key,
    required this.caseId,
    this.isAdvocateOverride,
  });

  final String caseId;
  final bool? isAdvocateOverride;

  @override
  ConsumerState<CaseDetailScreen> createState() => _CaseDetailScreenState();
}

class _CaseDetailScreenState extends ConsumerState<CaseDetailScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(_loadCase);
  }

  bool get _isAdvocate {
    if (widget.isAdvocateOverride != null) return widget.isAdvocateOverride!;
    return ref.read(authControllerProvider).user?.role == UserRole.advocate;
  }

  void _loadCase() {
    if (!mounted) return;
    ref
        .read(caseDetailProvider.notifier)
        .load(widget.caseId, clientReadOnly: !_isAdvocate);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(pendingProvider, (previous, next) {
      if ((previous?.value?.count ?? 0) > 0 &&
          next.value?.count == 0 &&
          _isAdvocate) {
        _loadCase();
      }
    });
    final state = ref.watch(caseDetailProvider);
    final auth = ref.watch(authControllerProvider);
    final mode = ref.watch(appModeProvider);
    final isAdvocate =
        widget.isAdvocateOverride ?? (auth.user?.role == UserRole.advocate);

    return Scaffold(
      backgroundColor: AppColors.parchment,
      appBar: _buildAppBar(isAdvocate),
      body: SafeArea(
        child: _buildBody(
          context,
          state: state,
          isAdvocate: isAdvocate,
          showOfflineToggle: mode == AppMode.demo,
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(bool isAdvocate) {
    return AppBar(
      backgroundColor: AppColors.parchment,
      surfaceTintColor: Colors.transparent,
      title: Text(
        'মামলার বিবরণ ও সময়রেখা',
        style: AppTypography.displayHeading(fontSize: 20),
      ),
      actions: [
        if (!isAdvocate)
          IconButton(
            tooltip: 'প্রাথমিক প্রশ্নোত্তর',
            onPressed: () => _navigate(
              context,
              '/triage?caseId=${Uri.encodeComponent(widget.caseId)}',
            ),
            icon: const Icon(Icons.question_answer_outlined),
          ),
        MinTapTarget(
          child: IconButton(
            tooltip: 'রিফ্রেশ করুন',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.brass),
            onPressed: () => ref
                .read(caseDetailProvider.notifier)
                .load(widget.caseId, clientReadOnly: !isAdvocate),
          ),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(color: AppColors.stone, height: 1),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required CaseDetailState state,
    required bool isAdvocate,
    required bool showOfflineToggle,
  }) {
    if (state.isLoading && state.caseDetail == null) {
      return const Center(
        child: GavelBreathingRingLoader(message: 'মামলার তথ্য লোড হচ্ছে…'),
      );
    }
    if (state.errorMessage != null && state.caseDetail == null) {
      return _buildErrorState(state.errorMessage!, isAdvocate);
    }
    final detail = state.caseDetail;
    if (detail == null) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide =
            constraints.maxWidth >= 600 &&
            MediaQuery.textScalerOf(context).scale(1) <= 1.3;
        return isWide
            ? _buildWideLayout(
                context,
                detail,
                state,
                isAdvocate,
                showOfflineToggle,
              )
            : _buildMobileLayout(
                context,
                detail,
                state,
                isAdvocate,
                showOfflineToggle,
              );
      },
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    CaseDetail detail,
    CaseDetailState state,
    bool isAdvocate,
    bool showOfflineToggle,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeaderCard(
                context,
                detail,
                state,
                isAdvocate,
                showOfflineToggle,
              ),
              const SizedBox(height: 24),
              _buildTimelineSection(detail),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWideLayout(
    BuildContext context,
    CaseDetail detail,
    CaseDetailState state,
    bool isAdvocate,
    bool showOfflineToggle,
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
                width: (MediaQuery.sizeOf(context).width * .4)
                    .clamp(210.0, 360.0)
                    .toDouble(),
                child: _buildHeaderCard(
                  context,
                  detail,
                  state,
                  isAdvocate,
                  showOfflineToggle,
                ),
              ),
              const SizedBox(width: 28),
              Expanded(child: _buildTimelineSection(detail)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard(
    BuildContext context,
    CaseDetail detail,
    CaseDetailState state,
    bool isAdvocate,
    bool showOfflineToggle,
  ) {
    final notifier = ref.read(caseDetailProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CaseHeaderCard(
          detail: detail,
          state: state,
          isAdvocate: isAdvocate,
          showOfflineToggle: showOfflineToggle,
          onToggleOffline: (offline) =>
              notifier.toggleOfflineMode(offline, clientReadOnly: !isAdvocate),
          onOpenChecklist: () => _navigate(
            context,
            '/cases/${Uri.encodeComponent(widget.caseId)}/checklist',
          ),
          onLogHearing: isAdvocate
              ? () => _navigate(
                  context,
                  '/cases/${Uri.encodeComponent(widget.caseId)}/hearings/new',
                )
              : null,
          onRequestUpdate: isAdvocate ? null : notifier.requestUpdate,
        ),
        if (isAdvocate) const _QueueBadge(),
        serviceLinks(context, detail, isAdvocate),
      ],
    );
  }

  Widget _buildTimelineSection(CaseDetail detail) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'শুনানির সময়রেখা (Case Timeline)',
          style: AppTypography.displayHeading(fontSize: 20),
        ),
        const Divider(color: AppColors.stone, height: 22),
        if (detail.hearings.isEmpty)
          _buildEmptyTimeline()
        else
          for (var i = 0; i < detail.hearings.length; i++)
            HearingTimelineTile(
              entry: detail.hearings[i],
              isLast: i == detail.hearings.length - 1,
            ),
      ],
    );
  }

  Widget _buildEmptyTimeline() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.parchmentElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.stone),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.calendar_today_outlined,
            size: 52,
            color: AppColors.stoneText,
          ),
          const SizedBox(height: 12),
          Text(
            'আপনার মামলা শুরু হয়েছে',
            style: AppTypography.displayHeading(fontSize: 20),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'প্রথম শুনানির তারিখ এখানে দেখা যাবে।',
            style: AppTypography.banglaBody(
              fontSize: 16,
              color: AppColors.oxfordSoft,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String message, bool isAdvocate) {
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
              'মামলার তথ্য লোড করা যায়নি',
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
                  .read(caseDetailProvider.notifier)
                  .load(
                    widget.caseId,
                    clientReadOnly: !isAdvocate,
                    forceOffline: false,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  void _navigate(BuildContext context, String path) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(path);
    }
  }

  Widget serviceLinks(
    BuildContext context,
    CaseDetail detail,
    bool isAdvocate,
  ) => Card(
    child: Column(
      children: [
        ListTile(
          leading: const Icon(Icons.article_outlined),
          title: const Text('আইনি নোটিশ'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => Notices(detail, isAdvocate)),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.receipt_long_outlined),
          title: const Text('বিল ও পরিশোধ'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => Bills(detail.id, isAdvocate)),
          ),
        ),
      ],
    ),
  );
}

class _QueueBadge extends ConsumerWidget {
  const _QueueBadge();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(pendingProvider).value;
    if (status == null || status.count == 0) {
      return const SizedBox.shrink();
    }
    return SyncBadge(
      status: status.syncing ? SyncStatus.syncing : SyncStatus.queued,
      pendingCount: status.count,
      isBanner: true,
      customMessage: status.blocked
          ? 'সিঙ্ক ব্যর্থ। আবার চেষ্টা করুন (${status.count})'
          : 'সিঙ্ক বাকি: ${status.count}',
      onTap: () => ref.read(outboxProvider)?.flush(),
    );
  }
}
