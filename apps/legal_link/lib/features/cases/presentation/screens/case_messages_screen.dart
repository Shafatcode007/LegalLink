import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/widgets/nav_app_bar_controls.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../domain/case_messages.dart';

class CaseMessagesScreen extends ConsumerStatefulWidget {
  const CaseMessagesScreen({super.key, required this.caseId});

  final String caseId;

  @override
  ConsumerState<CaseMessagesScreen> createState() => _CaseMessagesScreenState();
}

class _CaseMessagesScreenState extends ConsumerState<CaseMessagesScreen> {
  final _draft = TextEditingController();
  late final Timer _poll;
  CaseConversation? _thread;
  List<CaseMessage> _messages = [];
  bool _initial = true, _refreshing = false, _loadError = false;
  bool _loadingOlder = false, _hasOlder = false, _olderError = false;
  bool _sending = false, _sendError = false;
  String? _requestId;

  @override
  void initState() {
    super.initState();
    unawaited(Future.microtask(_refresh));
    _poll = Timer.periodic(const Duration(seconds: 8), (_) {
      if (ModalRoute.of(context)?.isCurrent ?? false) unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _poll.cancel();
    _draft.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted || _refreshing) return;
    _refreshing = true;
    try {
      final repo = ref.read(caseMessagesRepositoryProvider);
      final thread = await repo?.open(widget.caseId);
      final recent = thread == null
          ? <CaseMessage>[]
          : await repo!.list(thread);
      if (!mounted) return;
      setState(() => _updateThread(thread, recent));
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
    } finally {
      _refreshing = false;
      if (mounted && _initial) setState(() => _initial = false);
    }
  }

  void _updateThread(CaseConversation? thread, List<CaseMessage> recent) {
    final same = thread != null && (_thread?.matches(thread) ?? false);
    if (!same) {
      _messages = [];
      _draft.clear();
      _requestId = null;
      _sendError = false;
      _olderError = false;
      _hasOlder = recent.length == CaseMessagesRepository.pageSize;
    }
    _thread = thread;
    _loadError = false;
    _mergeMessages(recent);
  }

  void _mergeMessages(List<CaseMessage> rows) {
    _messages = {
      for (final message in _messages) message.id: message,
      for (final message in rows) message.id: message,
    }.values.toList()..sort((a, b) => b.id.compareTo(a.id));
  }

  Future<void> _older(CaseConversation thread) async {
    if (_loadingOlder || _messages.isEmpty) return;
    setState(() {
      _loadingOlder = true;
      _olderError = false;
    });
    try {
      final rows = await ref
          .read(caseMessagesRepositoryProvider)!
          .list(thread, beforeId: _messages.last.id);
      if (!mounted || !(_thread?.matches(thread) ?? false)) return;
      setState(() {
        _mergeMessages(rows);
        _hasOlder = rows.length == CaseMessagesRepository.pageSize;
      });
    } catch (_) {
      if (mounted && (_thread?.matches(thread) ?? false)) {
        setState(() => _olderError = true);
      }
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  Future<void> _send(CaseConversation thread) async {
    final body = _draft.text.trim();
    if (_sending ||
        body.isEmpty ||
        body.runes.length > CaseMessagesRepository.maxMessageLength) {
      return;
    }
    final id = _requestId ??= const Uuid().v4();
    setState(() {
      _sending = true;
      _sendError = false;
    });
    try {
      await ref.read(caseMessagesRepositoryProvider)!.send(thread, id, body);
      if (!mounted || !(_thread?.matches(thread) ?? false)) return;
      _draft.clear();
      _requestId = null;
    } catch (_) {
      if (mounted && (_thread?.matches(thread) ?? false)) {
        setState(() => _sendError = true);
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        await _refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final caseRoute = '/cases/${Uri.encodeComponent(widget.caseId)}';
    return BackToHomePopScope(
      fallbackRoute: caseRoute,
      child: Scaffold(
        backgroundColor: AppColors.parchment,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: CaseNavLeadingButton(fallbackRoute: caseRoute),
          title: Text(l.caseMessagesTitle),
          actions: [
            MinTapTarget(
              child: IconButton(
                tooltip: l.refreshAction,
                icon: const Icon(Icons.refresh),
                onPressed: _refresh,
              ),
            ),
            const GoHomeActionButton(homeRoute: '/home'),
          ],
        ),
        body: SafeArea(child: _body(l)),
      ),
    );
  }

  Widget _body(AppLocalizations l) {
    if (_initial) return Center(child: Text(l.caseMessagesLoading));
    if (_loadError) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.caseMessagesLoadError),
            AppButton.secondary(label: l.retryAction, onPressed: _refresh),
          ],
        ),
      );
    }
    final thread = _thread;
    if (thread == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(l.caseMessagesUnavailable, textAlign: TextAlign.center),
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          children: [
            if (thread.caseNumber case final number?
                when number.trim().isNotEmpty)
              Padding(padding: const EdgeInsets.all(8), child: Text(number)),
            Expanded(child: _messageList(l, thread)),
            if (thread.canSend)
              _composer(l, thread)
            else
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l.caseMessagesClosed),
              ),
          ],
        ),
      ),
    );
  }

  Widget _messageList(AppLocalizations l, CaseConversation thread) {
    if (_messages.isEmpty) return Center(child: Text(l.caseMessagesEmpty));
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.all(16),
      itemCount: _messages.length + (_hasOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _messages.length) {
          return Center(
            child: AppButton.secondary(
              label: _olderError ? l.retryAction : l.caseMessagesOlder,
              isLoading: _loadingOlder,
              onPressed: _loadingOlder ? null : () => _older(thread),
            ),
          );
        }
        final message = _messages[index];
        final own = message.senderId == thread.viewerId;
        return _MessageBubble(
          message: message,
          own: own,
          label: own
              ? l.caseMessageYou
              : (thread.viewerId == thread.clientId
                    ? l.advocateRole
                    : l.clientRole),
        );
      },
    );
  }

  Widget _composer(AppLocalizations l, CaseConversation thread) {
    final length = _draft.text.trim().runes.length;
    final tooLong = length > CaseMessagesRepository.maxMessageLength;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _draft,
            enabled: !_sending,
            minLines: 1,
            maxLines: 4,
            maxLength: CaseMessagesRepository.maxMessageLength,
            decoration: InputDecoration(
              labelText: l.caseMessageField,
              errorText: tooLong ? l.caseMessageTooLong : null,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {
              _requestId = null;
              _sendError = false;
            }),
          ),
          if (_sendError)
            Semantics(liveRegion: true, child: Text(l.caseMessageSendError)),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AppButton.primary(
              label: l.caseMessageSend,
              icon: const Icon(Icons.send_outlined),
              isLoading: _sending,
              onPressed: _sending || length == 0 || tooLong
                  ? null
                  : () => _send(thread),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.own,
    required this.label,
  });

  final CaseMessage message;
  final bool own;
  final String label;

  @override
  Widget build(BuildContext context) {
    final time = message.createdAt.toLocal();
    final material = MaterialLocalizations.of(context);
    return Align(
      alignment: own
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Card(
          color: own ? AppColors.brassWash : AppColors.parchmentElevated,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.caption(color: AppColors.oxfordMuted),
                ),
                SelectableText(message.body),
                const SizedBox(height: 4),
                Text(
                  '${material.formatShortDate(time)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(time))}',
                  style: AppTypography.caption(color: AppColors.oxfordMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
