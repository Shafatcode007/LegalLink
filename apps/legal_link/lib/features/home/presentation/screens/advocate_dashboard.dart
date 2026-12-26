import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/config.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../../auth/domain/app_user.dart';
import '../../../onboarding/domain/onboarding_providers.dart';
import '../../domain/advocate_work.dart';
import '../widgets/advocate_registration_card.dart';
import '../widgets/work_cases.dart';
import '../../../advocate_requests/presentation/widgets/incoming_requests_tile.dart';
import '../widgets/dashboard_notices.dart';

class AdvocateDashboard extends ConsumerStatefulWidget {
  const AdvocateDashboard({
    super.key,
    required this.user,
    required this.account,
  });
  final AppUser user;
  final Widget account;
  @override
  ConsumerState<AdvocateDashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<AdvocateDashboard>
    with WidgetsBindingObserver {
  String get id => widget.user.id;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _refresh();
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    ref.invalidate(workCasesProvider(id));
    ref.invalidate(workAlertsProvider(id));
  }

  Future<void> _pullToRefresh() async {
    _refresh();
    try {
      await ref.read(workCasesProvider(id).future);
    } catch (_) {
      // The cases section renders its own error state with Retry.
    }
  }

  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final app = ref.watch(advocateApplicationProvider(id));
    final verified = app.value?.isVerified == true;
    final canAcceptSos = verified || !AppConfig.useSupabaseAuth;
    final alerts = verified ? ref.watch(workAlertsProvider(id)) : null;
    final cases = ref.watch(workCasesProvider(id));
    return Scaffold(
      appBar: AppBar(
        title: Text(l.practiceTitle),
        actions: [
          IconButton(
            tooltip: l.refreshAction,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () {
              _refresh();
              ref.invalidate(advocateApplicationProvider(id));
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: _scrollable(
          LayoutBuilder(
            builder: (_, constraints) => _workspace(
              l,
              constraints.maxWidth >= 860,
              canAcceptSos,
              alerts,
              cases,
            ),
          ),
        ),
      ),
    );
  }

  Widget _scrollable(Widget child) => RefreshIndicator(
    onRefresh: _pullToRefresh,
    child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: child,
        ),
      ),
    ),
  );

  Widget _workspace(
    AppLocalizations l,
    bool wide,
    bool canAcceptSos,
    AsyncValue<int>? alerts,
    AsyncValue<List<WorkCase>> cases,
  ) {
    final notices = DashboardNotices(userId: id);
    final registration = AdvocateRegistrationCard(userId: id);
    final work = _cases(l, canAcceptSos, cases);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _identity(l),
        const SizedBox(height: 20),
        _requests(l, wide, canAcceptSos, alerts),
        const SizedBox(height: 24),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: work),
              const SizedBox(width: 24),
              _sidebar(notices, registration),
            ],
          )
        else ...[
          notices,
          const SizedBox(height: 16),
          if (!canAcceptSos) ...[registration, const SizedBox(height: 16)],
          work,
          const SizedBox(height: 16),
          if (canAcceptSos) ...[registration, const SizedBox(height: 12)],
          widget.account,
        ],
      ],
    );
  }

  Widget _sidebar(Widget notices, Widget registration) => SizedBox(
    width: 320,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        notices,
        const SizedBox(height: 12),
        registration,
        const SizedBox(height: 12),
        widget.account,
      ],
    ),
  );

  Widget _identity(AppLocalizations l) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        l.advocateRole,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: AppColors.brass),
      ),
      const SizedBox(height: 4),
      Text(
        widget.user.fullName,
        style: Theme.of(context).textTheme.headlineMedium,
      ),
    ],
  );

  Widget _requests(
    AppLocalizations l,
    bool wide,
    bool canAcceptSos,
    AsyncValue<int>? alerts,
  ) {
    final requests = IncomingRequestsTile(
      onOpen: () => _open('/advocate/requests'),
    );
    final sos = _sosTile(l, canAcceptSos, alerts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.workRequestsHeading,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: requests),
              const SizedBox(width: 12),
              Expanded(child: sos),
            ],
          )
        else ...[
          requests,
          const SizedBox(height: 8),
          sos,
        ],
      ],
    );
  }

  Widget _sosTile(
    AppLocalizations l,
    bool canAcceptSos,
    AsyncValue<int>? alerts,
  ) => Card(
    margin: EdgeInsets.zero,
    child: ListTile(
      minTileHeight: 64,
      leading: const Icon(Icons.campaign_outlined, color: AppColors.burgundy),
      title: Text(l.openSosInboxAction),
      subtitle: !canAcceptSos
          ? Text(l.workSosVerificationNeeded)
          : alerts?.hasError == true
          ? Text(l.workAlertsError)
          : null,
      trailing: switch (alerts?.value) {
        final int count when count > 0 => Badge.count(
          count: count,
          backgroundColor: AppColors.burgundy,
        ),
        _ => Icon(
          canAcceptSos ? Icons.chevron_right : Icons.lock_outline,
          size: 20,
        ),
      },
      onTap: canAcceptSos ? () => _open('/sos/inbox') : null,
    ),
  );

  Widget _cases(
    AppLocalizations l,
    bool canAcceptSos,
    AsyncValue<List<WorkCase>> cases,
  ) => cases.when(
    loading: () => const LegalSkeletonLoader(
      width: double.infinity,
      height: 150,
      borderRadius: 16,
    ),
    error: (_, _) => Column(
      children: [
        Text(l.workError),
        TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => _open('/cases'),
          icon: const Icon(Icons.folder_open),
          label: Text(l.workAll),
        ),
        AppButton.secondary(label: l.retryAction, onPressed: _refresh),
      ],
    ),
    data: (rows) => WorkCases(rows: rows, open: _open, canAccept: canAcceptSos),
  );
}
