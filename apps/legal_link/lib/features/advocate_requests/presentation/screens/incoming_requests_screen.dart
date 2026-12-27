import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../app/config.dart';
import '../../../../core/widgets/nav_app_bar_controls.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../advocate_discovery/domain/entities/advocate_request.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../onboarding/domain/onboarding_providers.dart';
import '../../../onboarding/presentation/verification_status_text.dart';
import '../providers/advocate_requests_providers.dart';
import '../widgets/dhaka_timestamp.dart';
import '../widgets/incoming_request_card.dart';

/// Advocate Inbox: `/advocate/requests`. Segmented Pending/Accepted/
/// Rejected/Cancelled tabs over `list_advocate_incoming_requests`; Accept
/// and Reject call their RPCs LIVE ONLY (never outbox-queued). Unverified
/// advocates get a calm banner and disabled actions; cache-served (offline)
/// lists show a staleness note and also disable actions.
class IncomingRequestsScreen extends ConsumerStatefulWidget {
  const IncomingRequestsScreen({super.key});

  @override
  ConsumerState<IncomingRequestsScreen> createState() =>
      _IncomingRequestsScreenState();
}

class _IncomingRequestsScreenState
    extends ConsumerState<IncomingRequestsScreen> {
  static const _tabOrder = [
    AdvocateRequestStatus.pending,
    AdvocateRequestStatus.accepted,
    AdvocateRequestStatus.rejected,
    AdvocateRequestStatus.cancelled,
  ];

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(incomingRequestsProvider.notifier).load();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(incomingRequestsProvider);
    final actingAllowed = _actingAllowed();
    return BackToHomePopScope(
      fallbackRoute: '/home',
      child: Scaffold(
        backgroundColor: AppColors.parchment,
        appBar: AppBar(
          backgroundColor: AppColors.parchment,
          automaticallyImplyLeading: false,
          leading: const CaseNavLeadingButton(fallbackRoute: '/home'),
          title: Text(
            l10n.incomingRequestsTitle,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
          actions: const [GoHomeActionButton(homeRoute: '/home')],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                    ),
                    child: SingleChildScrollView(
                      child: _banners(state, actingAllowed, l10n),
                    ),
                  ),
                  _tabs(state),
                  Expanded(child: _content(state, actingAllowed)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _banners(
    IncomingRequestsState state,
    bool actingAllowed,
    AppLocalizations l10n,
  ) {
    return Column(
      children: [
        if (!actingAllowed) ...[
          if (_verificationStatus(l10n) case final String status)
            _infoBanner(status),
          _infoBanner(l10n.incomingUnverifiedBanner),
        ],
        if (state.fromCache)
          _infoBanner(
            '${l10n.showingCachedData} · ${l10n.lastUpdated(formatDhakaTimestamp(state.cachedAt))}\n${l10n.incomingOfflineHint}',
          ),
        if (state.errorMessage != null)
          _errorBanner(
            state.errorMessage == 'advocate_specialty_mismatch'
                ? l10n.requestSpecialtyMismatch
                : state.errorMessage!,
          ),
        if (state.acceptedCaseId != null) _successBanner(state, l10n),
      ],
    );
  }

  /// Mirrors the server's `is_verified_advocate()` gate: a loaded
  /// verification state always wins (banner + disabled actions when not
  /// verified). When application data is unavailable (loading/error, demo
  /// default), fall back to app mode so demo builds stay usable.
  bool _actingAllowed() {
    final uid = ref.watch(authControllerProvider.select((s) => s.user?.id));
    if (uid == null) return false;
    final app = ref.watch(advocateApplicationProvider(uid));
    final verified = app.value?.isVerified;
    if (verified != null) return verified;
    return !AppConfig.useSupabaseAuth;
  }

  String? _verificationStatus(AppLocalizations l10n) {
    final uid = ref.watch(authControllerProvider.select((s) => s.user?.id));
    if (uid == null) return null;
    final app = ref.watch(advocateApplicationProvider(uid));
    return app.hasValue ? verificationStatusText(l10n, app.value) : null;
  }

  Widget _infoBanner(String text) => Container(
    width: double.infinity,
    margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.brassWash,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, color: AppColors.brass),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: AppTypography.uiBody(fontSize: 14))),
      ],
    ),
  );

  Widget _errorBanner(String message) => Container(
    width: double.infinity,
    margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.burgundyWash,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton.secondary(
            label: AppLocalizations.of(context).loadFailedRetry,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.read(incomingRequestsProvider.notifier).load(),
          ),
        ),
      ],
    ),
  );

  Widget _successBanner(IncomingRequestsState state, AppLocalizations l10n) {
    final caseId = state.acceptedCaseId!;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.brassWash,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.acceptSuccess, style: AppTypography.uiBody(fontSize: 14)),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton.primary(
              label: l10n.openCaseAction,
              icon: const Icon(Icons.folder_open_rounded),
              onPressed: () {
                ref.read(incomingRequestsProvider.notifier).clearSuccess();
                context.push('/cases/${Uri.encodeComponent(caseId)}');
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabs(IncomingRequestsState state) {
    final l10n = AppLocalizations.of(context);
    String label(AdvocateRequestStatus s) => switch (s) {
      AdvocateRequestStatus.pending => l10n.statusPending,
      AdvocateRequestStatus.accepted => l10n.statusAccepted,
      AdvocateRequestStatus.rejected => l10n.statusRejected,
      AdvocateRequestStatus.cancelled => l10n.statusCancelled,
      AdvocateRequestStatus.expired => l10n.statusExpired,
    };
    // Horizontally scrolling chip row (ui_ux.md §3.8 precedent): stays
    // safe at 360 px where a segmented control would overflow.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        children: [
          for (final s in _tabOrder) ...[
            ChoiceChip(
              label: Text(label(s)),
              selected: state.status == s,
              onSelected: (_) =>
                  ref.read(incomingRequestsProvider.notifier).selectStatus(s),
              backgroundColor: AppColors.parchment,
              selectedColor: AppColors.brassWash,
              checkmarkColor: AppColors.brass,
              labelStyle: AppTypography.badgeText(
                color: state.status == s ? AppColors.brass : AppColors.oxford,
              ),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _content(IncomingRequestsState state, bool actingAllowed) {
    if (state.isLoading && state.requests.isEmpty) return _skeletons();
    if (state.errorMessage != null && state.requests.isEmpty) {
      return _centeredEmpty(
        icon: Icons.cloud_off_rounded,
        title: state.errorMessage!,
        action: AppButton.primary(
          label: AppLocalizations.of(context).loadFailedRetry,
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => ref.read(incomingRequestsProvider.notifier).load(),
        ),
      );
    }
    if (state.requests.isEmpty) return _emptyForTab(state.status);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      itemCount: state.requests.length,
      itemBuilder: (context, index) {
        final request = state.requests[index];
        return IncomingRequestCard(
          request: request,
          canAct: state.canAct && actingAllowed,
          isActing: state.isActing,
          onAccept: () => _confirmAccept(request),
          onReject: () => _showRejectDialog(request),
          onOpenCase: (caseId) =>
              context.push('/cases/${Uri.encodeComponent(caseId)}'),
        );
      },
    );
  }

  Widget _skeletons() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
    children: [
      for (var i = 0; i < 3; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: LegalSkeletonLoader(
            width: double.infinity,
            height: 168,
            borderRadius: 16,
          ),
        ),
    ],
  );

  Widget _emptyForTab(AdvocateRequestStatus status) {
    final l10n = AppLocalizations.of(context);
    return switch (status) {
      AdvocateRequestStatus.pending => _centeredEmpty(
        icon: Icons.gavel_rounded,
        title: l10n.incomingEmptyPending,
        subtitle: l10n.incomingEmptyPendingHint,
      ),
      AdvocateRequestStatus.accepted => _centeredEmpty(
        icon: Icons.inbox_rounded,
        title: l10n.incomingEmptyAccepted,
      ),
      AdvocateRequestStatus.rejected => _centeredEmpty(
        icon: Icons.inbox_rounded,
        title: l10n.incomingEmptyRejected,
      ),
      _ => _centeredEmpty(
        icon: Icons.inbox_rounded,
        title: l10n.incomingEmptyCancelled,
      ),
    };
  }

  Widget _centeredEmpty({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? action,
  }) => Center(
    // Scrollable so tall wrapped Bangla copy at textScale 2.0 on narrow
    // screens can never overflow (ui_ux.md §8.8 text-scaling rule).
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: AppColors.stone),
          const SizedBox(height: 16),
          Text(title, style: AppTypography.displayHeading()),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: AppTypography.uiBody(color: AppColors.oxfordSoft),
              textAlign: TextAlign.center,
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action],
        ],
      ),
    ),
  );

  Future<void> _confirmAccept(AdvocateRequest request) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.acceptConfirmTitle),
        content: Text(l10n.acceptConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancelAction),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              l10n.acceptConfirmAccept,
              style: const TextStyle(color: AppColors.brass),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(incomingRequestsProvider.notifier).accept(request.id);
  }

  Future<void> _showRejectDialog(AdvocateRequest request) async {
    if (!mounted) return;
    // Capture l10n from THIS context: nested Material app stacks (test
    // harnesses) can otherwise resolve the dialog subtree in another locale.
    final l10n = AppLocalizations.of(context);
    final outcome = await showDialog<_RejectOutcome>(
      context: context,
      builder: (_) => _RejectReasonDialog(l10n: l10n),
    );
    if (outcome == null || !outcome.submitted || !mounted) return;
    await ref
        .read(incomingRequestsProvider.notifier)
        .reject(request.id, reason: outcome.reason);
  }
}

/// Result of the reject dialog: distinguishes "cancelled" (submitted=false)
/// from "submitted with blank reason" (reason=null → server stores null).
class _RejectOutcome {
  const _RejectOutcome.submitted(this.reason) : submitted = true;
  const _RejectOutcome.cancelled() : submitted = false, reason = null;

  final bool submitted;
  final String? reason;
}

class _RejectReasonDialog extends StatefulWidget {
  const _RejectReasonDialog({required this.l10n});

  /// Resolved by the calling screen so the dialog never re-resolves
  /// localizations against a different MaterialApp scope.
  final AppLocalizations l10n;

  @override
  State<_RejectReasonDialog> createState() => _RejectReasonDialogState();
}

class _RejectReasonDialogState extends State<_RejectReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(l10n.rejectConfirmTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.rejectReasonLabel),
          const SizedBox(height: 10),
          MinTapTarget(
            child: TextField(
              controller: _controller,
              maxLength: 500,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: l10n.rejectReasonHint,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop(const _RejectOutcome.cancelled()),
          child: Text(l10n.cancelAction),
        ),
        TextButton(
          onPressed: () {
            final trimmed = _controller.text.trim();
            Navigator.of(
              context,
            ).pop(_RejectOutcome.submitted(trimmed.isEmpty ? null : trimmed));
          },
          child: Text(
            l10n.rejectRequestAction,
            style: const TextStyle(color: AppColors.brass),
          ),
        ),
      ],
    );
  }
}
