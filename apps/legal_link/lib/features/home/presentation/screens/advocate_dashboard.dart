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
import '../../../../features/advocate_requests/presentation/widgets/incoming_requests_tile.dart';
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

  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final work = _work(l);
    final account = Column(
      children: [
        AdvocateRegistrationCard(userId: id),
        const SizedBox(height: 16),
        widget.account,
      ],
    );
    return _layout(l, work, account);
  }

  Widget _layout(AppLocalizations l, Widget work, Widget account) {
    return Scaffold(
      appBar: AppBar(
        title: Text(l.practiceTitle),
        actions: [
          IconButton(
            tooltip: l.adminInbox,
            onPressed: () => _open('/platform-notices'),
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: l.refreshAction,
            onPressed: () {
              _refresh();
              ref.invalidate(advocateApplicationProvider(id));
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: LayoutBuilder(
                builder: (_, size) => size.maxWidth >= 880
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: work),
                          const SizedBox(width: 24),
                          SizedBox(width: 340, child: account),
                        ],
                      )
                    : Column(
                        children: [work, const SizedBox(height: 20), account],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _work(AppLocalizations l) {
    final app = ref.watch(advocateApplicationProvider(id));
    final verified = app.value?.isVerified == true;
    final enabled = verified || !AppConfig.useSupabaseAuth;
    final alerts = verified ? ref.watch(workAlertsProvider(id)) : null;
    final cases = ref.watch(workCasesProvider(id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(l, enabled, app.hasValue, alerts),
        const SizedBox(height: 16),
        DashboardNotices(userId: id),
        const SizedBox(height: 16),
        // Additive inbox entry (PR follow-up): never touches the SOS
        // inbox count, verification card or case filter pills above/below.
        IncomingRequestsTile(onOpen: () => _open('/advocate/requests')),
        const SizedBox(height: 24),
        cases.when(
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
              AppButton.secondary(label: l.refreshAction, onPressed: _refresh),
            ],
          ),
          data: (rows) =>
              WorkCases(rows: rows, open: _open, canAccept: enabled),
        ),
      ],
    );
  }

  Widget _header(
    AppLocalizations l,
    bool enabled,
    bool loaded,
    AsyncValue<int>? alerts,
  ) => Material(
    color: AppColors.oxford,
    borderRadius: BorderRadius.circular(18),
    child: Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.advocateRole,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: AppColors.brassWash),
          ),
          Text(
            widget.user.fullName,
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 18),
          if (enabled)
            _inbox(l, alerts)
          else if (loaded)
            Text(l.workLocked, style: const TextStyle(color: Colors.white)),
          if (alerts?.hasError == true)
            Text(
              l.workAlertsError,
              style: const TextStyle(color: Colors.white),
            ),
        ],
      ),
    ),
  );
  Widget _inbox(AppLocalizations l, AsyncValue<int>? alerts) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.parchmentElevated,
      foregroundColor: AppColors.oxford,
      minimumSize: const Size(48, 54),
    ),
    onPressed: () => _open('/sos/inbox'),
    child: Row(
      children: [
        const Icon(Icons.campaign_outlined, color: AppColors.burgundy),
        const SizedBox(width: 12),
        Expanded(child: Text(l.openSosInboxAction)),
        if (alerts?.value case final int count)
          Badge.count(count: count, backgroundColor: AppColors.burgundy),
        const Icon(Icons.chevron_right),
      ],
    ),
  );
}
