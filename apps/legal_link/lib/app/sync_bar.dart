import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/cases/domain/hearing_outbox.dart';
import '../shared/widgets/conflict_sheet.dart';
import '../shared/widgets/min_tap_target.dart';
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
            child: Semantics(
              liveRegion: true,
              child: MinTapTarget(
                minHeight: 48,
                minWidth: 48,
                child: InkWell(
                  onTap: state.syncing ? null : () => review(queue),
                  child: SyncBadge(
                    status: state.syncing
                        ? SyncStatus.syncing
                        : SyncStatus.queued,
                    pendingCount: state.count,
                    isBanner: true,
                    customMessage: _bannerMessage(state, queue.consentRevoked),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _bannerMessage(Pending state, bool consentRevoked) {
    if (consentRevoked) {
      return 'সম্মতি প্রত্যাহার — সিঙ্ক স্থগিত (${state.count}) · দেখুন';
    }
    if (state.count >= 50) {
      return 'সতর্কতা: সারি ${state.count}/100 · ${state.blocked ? "সিঙ্ক আটকে আছে" : "শীঘ্রই সিঙ্ক করুন"}';
    }
    if (state.blocked) return 'সিঙ্ক আটকে আছে · ${state.count} · দেখুন';
    return 'সিঙ্ক বাকি: ${state.count}';
  }

  Future<void> review(HearingOutbox q) async {
    final context = navigator.currentState?.overlay?.context;
    if (context == null || q.rows.isEmpty || q.status.syncing) {
      return;
    }
    final head = q.rows.first;
    final remote = q.conflict;
    final blocked = q.status.blocked;
    final consentRevoked = q.consentRevoked;
    final choice = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) =>
          sheet(context, head, remote, blocked, consentRevoked),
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
    bool consentRevoked,
  ) {
    final payment = head['target'] == 'payments';
    final local = head['payload'] ?? head;
    return ConflictSheet(
      conflict: remote != null,
      consentRevoked: consentRevoked,
      canDiscard: blocked || consentRevoked,
      canKeep:
          !consentRevoked &&
          (remote == null ||
              !payment ||
              !['paid', 'void'].contains(remote['state'])),
      details: [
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
      ],
    );
  }
}
