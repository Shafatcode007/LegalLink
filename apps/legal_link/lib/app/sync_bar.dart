import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/cases/domain/hearing_outbox.dart';
import '../shared/widgets/sync_badge.dart';

class SyncBar extends ConsumerWidget {
  const SyncBar(this.navigator, this.child, {super.key});
  final GlobalKey<NavigatorState> navigator;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pendingProvider).value;
    final queue = ref.watch(outboxProvider);
    if (state == null || queue == null || state.count == 0) {
      return Column(children: [Expanded(child: child)]);
    }
    return Column(
      children: [
        Expanded(child: child),
        Material(
          child: SafeArea(
            top: false,
            child: InkWell(
              onTap: state.syncing ? null : () => review(queue),
              child: SyncBadge(
                status: state.syncing ? SyncStatus.syncing : SyncStatus.queued,
                pendingCount: state.count,
                isBanner: true,
                customMessage: state.blocked
                    ? 'সিঙ্ক আটকে আছে · ${state.count} · দেখুন'
                    : 'সিঙ্ক বাকি: ${state.count}',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> review(HearingOutbox q) async {
    final context = navigator.currentContext;
    if (context == null || q.rows.isEmpty || q.status.syncing) {
      return;
    }
    final head = q.rows.first;
    final remote = q.conflict;
    final blocked = q.status.blocked;
    final choice = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => sheet(context, head, remote, blocked),
    );
    if (choice != null &&
        !q.status.syncing &&
        q.rows.isNotEmpty &&
        q.status.blocked == blocked &&
        identical(q.conflict, remote) &&
        q.rows.first['id'] == head['id']) {
      await q.resolve(choice);
    }
  }

  Widget sheet(
    BuildContext context,
    Map<String, dynamic> head,
    Map<String, dynamic>? remote,
    bool blocked,
  ) {
    final payment = head['target'] == 'payments';
    final local = head['payload'] ?? head;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            remote == null ? 'সিঙ্ক বাকি' : 'পরিবর্তনের সংঘর্ষ (Conflict)',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text('${head["target"] ?? "hearing"} · ${head["case_id"]}'),
          Text(
            'আমার সংস্করণ: ${local["p_amount_bdt"] ?? local["status"] ?? local["draft_bn"] ?? local["outcome_notes"] ?? "Update"}',
          ),
          if (remote != null)
            Text(
              payment
                  ? 'সার্ভারে পরিশোধিত: ৳${remote["paid_bdt"]} / ${remote["total_bdt"]}'
                  : 'সার্ভারের সংস্করণ: ${remote["status"]}',
            ),
          if (payment)
            const Text(
              'আগে পরিশোধটি জমা হয়েছে কি না যাচাই করুন। পুনরায় পাঠালে আবার যোগ হবে।',
            ),
          ...actions(context, remote, payment, blocked),
        ],
      ),
    );
  }

  List<Widget> actions(
    BuildContext context,
    Map<String, dynamic>? remote,
    bool payment,
    bool blocked,
  ) => [
    if (remote == null ||
        !payment ||
        !['paid', 'void'].contains(remote['state']))
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: Text(
          remote == null
              ? 'আবার চেষ্টা করুন'
              : 'আমার সংস্করণ রাখুন (Keep mine)',
        ),
      ),
    if (blocked)
      OutlinedButton(
        onPressed: () => Navigator.pop(context, false),
        child: Text(
          remote == null
              ? 'স্থানীয় এন্ট্রি বাদ দিন'
              : 'তাদের সংস্করণ নিন (Use theirs)',
        ),
      ),
  ];
}
