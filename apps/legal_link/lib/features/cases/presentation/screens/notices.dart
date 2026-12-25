import 'package:legal_link/shared/widgets/conflict_sheet.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/app_mode.dart';
import '../../../advocate_discovery/domain/entities/legal_statute.dart';
import '../../../advocate_discovery/presentation/widgets/applicable_laws_section.dart';
import '../../../triage/domain/entities/summary.dart';
import '../../../triage/presentation/providers/ai_service_provider.dart';
import '../../domain/case_services.dart';
import '../../domain/notice_alerts.dart';
import '../../domain/entities/case_detail.dart';

class Notices extends ConsumerStatefulWidget {
  const Notices(this.detail, this.advocate, {super.key});
  final CaseDetail detail;
  final bool advocate;
  @override
  ConsumerState<Notices> createState() => _NoticesState();
}

class _NoticesState extends ConsumerState<Notices> {
  CaseServices get service => ref.read(servicesProvider);
  final notes = TextEditingController();
  StreamSubscription<String>? alerts;
  @override
  void initState() {
    super.initState();
    if (!widget.advocate) {
      alerts = ref.read(noticeAlertsProvider)?.changes.listen((id) {
        if (mounted && id == widget.detail.id) {
          setState(() {
            rows = load();
          });
        }
      });
    }
  }

  Future<void> enableAlerts() async {
    final ok = await ref.read(noticeAlertsProvider)?.enable();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok == true
                ? 'নোটিফিকেশন চালু হয়েছে।'
                : 'নোটিফিকেশন চালু করা যায়নি। অনুমতি যাচাই করুন।',
          ),
        ),
      );
    }
  }

  bool busy = false;
  late Future<List<CaseRow>> rows = load();
  Future<List<CaseRow>> load() =>
      service.notices(widget.detail.id, widget.advocate);
  @override
  void dispose() {
    alerts?.cancel();
    notes.dispose();
    super.dispose();
  }

  Future<void> generate() async {
    final input = redactNotes(notes.text.trim());
    if (input.isEmpty || busy) {
      return;
    }
    setState(() => busy = true);
    try {
      final draft = await ref
          .read(aiServiceProvider)
          .summarize(
            SummaryInput(rawNotes: input, caseType: widget.detail.caseType),
          );
      if (!mounted) {
        return;
      }
      final row = await service.draft(widget.detail.id, input, draft);
      if (!mounted) {
        return;
      }
      notes.clear();
      await edit(row, fallback: draft.fallbackUsed, citations: draft.citations);
    } on SavedOffline {
      if (mounted) {
        notes.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('খসড়া সংরক্ষিত। সিঙ্কের পর পিন দিয়ে প্রকাশ করুন।'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('খসড়া সংরক্ষণ করা যায়নি।')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> edit(
    CaseRow row, {
    bool fallback = false,
    List<LegalStatuteRef> citations = const [],
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            NoticeEditor(row, widget.detail.id, fallback, citations: citations),
      ),
    );
    if (mounted) {
      setState(() {
        rows = load();
      });
    }
  }

  AppBar noticeBar() => AppBar(
    title: const Text('আইনি নোটিশ'),
    actions: [
      if (!widget.advocate &&
          ref.watch(noticeAlertsProvider)?.available == true)
        IconButton(
          tooltip: "নোটিফিকেশন চালু করুন",
          onPressed: enableAlerts,
          icon: const Icon(Icons.notifications_outlined),
        ),
      IconButton(
        tooltip: 'রিফ্রেশ',
        onPressed: () => setState(() {
          rows = load();
        }),
        icon: const Icon(Icons.refresh),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: noticeBar(),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (widget.advocate) ...[
              TextField(
                controller: notes,
                minLines: 4,
                maxLines: 10,
                enabled: !busy,
                decoration: const InputDecoration(
                  labelText: 'শুনানির নোট',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: busy ? null : generate,
                icon: const Icon(Icons.edit_note),
                label: Text(busy ? 'অপেক্ষা করুন…' : 'খসড়া তৈরি করুন'),
              ),
              const Divider(height: 36),
            ],
            noticeList(),
          ],
        ),
      ),
    ),
  );
  Widget notice(CaseRow row) {
    final draft = row['state'] == 'draft';
    final expired =
        DateTime.tryParse(row['expires_at'] ?? '')?.isBefore(DateTime.now()) ??
        false;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        title: Text(draft ? (expired ? 'মেয়াদ শেষ' : 'খসড়া') : 'প্রকাশিত'),
        subtitle: SelectableText(row[draft ? 'draft_bn' : 'final_bn'] ?? ''),
        trailing: draft && !expired
            ? IconButton(
                tooltip: 'সম্পাদনা',
                onPressed: busy ? null : () => edit(row),
                icon: const Icon(Icons.edit),
              )
            : null,
      ),
    );
  }

  Widget noticeList() => FutureBuilder<List<CaseRow>>(
    future: rows,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text('নোটিশ লোড হয়নি। রিফ্রেশ করুন।');
      }
      if (!snapshot.hasData) {
        return const LinearProgressIndicator();
      }
      final visible = snapshot.requireData.where(
        (r) =>
            r['state'] == 'published' ||
            widget.advocate && r['state'] == 'draft',
      );
      if (visible.isEmpty) {
        return const Text('কোনো নোটিশ নেই।');
      }
      return Column(children: [for (final r in visible) notice(r)]);
    },
  );
}

class NoticeEditor extends ConsumerStatefulWidget {
  const NoticeEditor(
    this.row,
    this.caseId,
    this.fallback, {
    this.citations = const [],
    super.key,
  });
  final CaseRow row;
  final String caseId;
  final bool fallback;

  /// PR #84: grounded statute citations shown while the advocate reviews
  /// the draft pre-PIN (empty for legacy/template summaries).
  final List<LegalStatuteRef> citations;
  @override
  ConsumerState<NoticeEditor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<NoticeEditor> {
  late final editor = TextEditingController(text: widget.row['draft_bn']);
  final pin = TextEditingController();
  bool showKeys = false;
  CaseServices get service => ref.read(servicesProvider);
  Timer? timer;
  int remaining = 0;
  bool busy = true;
  String message = '';
  late CaseRow base = widget.row;

  @override
  void initState() {
    super.initState();
    refreshLock();
  }

  @override
  void dispose() {
    timer?.cancel();
    editor.dispose();
    pin.dispose();
    super.dispose();
  }

  Future<void> refreshLock({bool rejected = false}) async {
    try {
      final status = await service.pinStatus();
      if (!mounted) {
        return;
      }
      final until = status.until;
      void tick() {
        if (!mounted) {
          return;
        }
        final seconds =
            ((until?.difference(DateTime.now()).inMilliseconds ?? 0) / 1000)
                .ceil();
        setState(() => remaining = seconds > 0 ? seconds : 0);
        if (remaining == 0) {
          timer?.cancel();
        }
      }

      timer?.cancel();
      tick();
      if (remaining > 0) {
        timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
      }
      setState(() {
        busy = false;
        message = rejected && remaining == 0
            ? 'পিন সঠিক নয়। বাকি চেষ্টা: ${(5 - status.failures).clamp(0, 5)}'
            : '';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          message = 'পিনের অবস্থা জানা যায়নি। আবার খুলুন।';
          busy = true;
        });
      }
    }
  }

  Future<bool> checkVersion() async {
    final all = await service.notices(widget.caseId, true);
    final latest = all
        .where((r) => r['id'] == base['id'] && r['state'] == 'draft')
        .firstOrNull;
    if (latest == null) {
      throw StateError('এই খসড়া আর প্রকাশ করা যাবে না।');
    }
    if (latest['updated_at'] == base['updated_at']) {
      return true;
    }
    if (!mounted) {
      return false;
    }
    final keep = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => ConflictSheet(
        details: [
          Text('আমার লেখা\n${editor.text}'),
          const Divider(),
          Text('সার্ভারের লেখা\n${latest["draft_bn"]}'),
        ],
      ),
    );
    if (keep != null && mounted) {
      base = latest;
      if (!keep) {
        editor.text = latest['draft_bn'];
      }
    }
    return false;
  }

  Future<void> publish() async {
    if (busy || remaining > 0) {
      return;
    }
    final code = pin.text;
    final text = editor.text.trim();
    if (text.isEmpty || code.length != 4) {
      setState(() => message = 'নোটিশ ও ৪ সংখ্যার পিন দিন।');
      return;
    }
    pin.clear();
    setState(() {
      busy = true;
      message = '';
    });
    try {
      if (!await checkVersion()) {
        if (mounted) {
          setState(() {
            busy = false;
            message = 'লেখা যাচাই করে পুনরায় পিন দিন।';
          });
        }
        return;
      }
      if (!mounted) {
        return;
      }
      final ok = await service.publish(base['id'], code, text);
      if (!mounted) {
        return;
      }
      await finishPublish(ok);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          message = e is StateError
              ? e.message
              : 'প্রকাশ করা যায়নি। নোটিশের অবস্থা যাচাই করুন।';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('নোটিশ সম্পাদনা')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (widget.fallback)
          const Text('AI অনুপলব্ধ। নোট যাচাই করে সম্পাদনা করুন।'),
        TextField(
          controller: editor,
          minLines: 6,
          maxLines: null,
          enabled: !busy,
          decoration: const InputDecoration(
            labelText: 'চূড়ান্ত লেখা',
            border: OutlineInputBorder(),
          ),
        ),
        if (widget.citations.isNotEmpty) ...[
          const SizedBox(height: 12),
          ApplicableLawsList(laws: widget.citations),
        ],
        if (ref.watch(appModeProvider) == AppMode.demo)
          const Text('Demo PIN · 1234'),
        if (remaining > 0)
          Text(
            'পিন লক হয়েছে · ${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, "0")}',
          )
        else
          pinField(),
        if (showKeys && remaining == 0) _PinPad(pin, busy),
        if (message.isNotEmpty) Text(message),
        FilledButton(
          onPressed: busy || remaining > 0 ? null : publish,
          child: const Text('প্রকাশ করুন'),
        ),
      ],
    ),
  );
  Widget pinField() => TextField(
    controller: pin,
    obscureText: true,
    enableSuggestions: false,
    autocorrect: false,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    maxLength: 4,
    enabled: !busy,
    decoration: InputDecoration(
      labelText: '৪ সংখ্যার পিন',
      suffixIcon: IconButton(
        icon: const Icon(Icons.dialpad),
        tooltip: 'পিন প্যাড',
        onPressed: busy ? null : () => setState(() => showKeys = !showKeys),
      ),
    ),
  );

  Future<void> finishPublish(bool ok) async {
    if (!ok) {
      await refreshLock(rejected: true);
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('নোটিশ প্রকাশিত হয়েছে।')));
    Navigator.pop(context);
  }
}

class _PinPad extends StatelessWidget {
  const _PinPad(this.pin, this.busy);
  final TextEditingController pin;
  final bool busy;
  void press(String key) {
    final value = pin.text;
    if (key == 'clear') {
      pin.clear();
    } else if (key == 'delete') {
      if (value.isNotEmpty) {
        pin.text = value.substring(0, value.length - 1);
      }
    } else if (value.length < 4) {
      pin.text = value + key;
    }
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Table(
        children: [
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
            ['clear', '0', 'delete'],
          ])
            TableRow(
              children: [
                for (final key in row)
                  SizedBox(
                    height: 52,
                    child: TextButton(
                      onPressed: busy ? null : () => press(key),
                      child: switch (key) {
                        'clear' => const Icon(
                          Icons.clear,
                          semanticLabel: 'সব মুছুন',
                        ),
                        'delete' => const Icon(
                          Icons.backspace_outlined,
                          semanticLabel: 'শেষ সংখ্যা মুছুন',
                        ),
                        _ => Text(key),
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}
