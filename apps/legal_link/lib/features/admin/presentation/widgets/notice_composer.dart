import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../domain/admin_workspace.dart';

Future<void> showNoticeComposer(
  BuildContext context,
  AdminWorkspace repo,
  NoticeAudience audience, {
  DirectoryMember? member,
  String initialTitle = '',
  String initialBody = '',
}) async {
  final sent = await showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _NoticeComposer(
      repo: repo,
      audience: audience,
      member: member,
      initialTitle: initialTitle,
      initialBody: initialBody,
    ),
  );
  if (sent != null && context.mounted) {
    final l = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${l.adminSentSuccess} · ${l.adminRecipients} $sent'),
      ),
    );
  }
}

class _NoticeComposer extends StatefulWidget {
  const _NoticeComposer({
    required this.repo,
    required this.audience,
    required this.member,
    required this.initialTitle,
    required this.initialBody,
  });
  final AdminWorkspace repo;
  final NoticeAudience audience;
  final DirectoryMember? member;
  final String initialTitle;
  final String initialBody;
  @override
  State<_NoticeComposer> createState() => _ComposerState();
}

class _ComposerState extends State<_NoticeComposer> {
  late final title = TextEditingController(text: widget.initialTitle);
  late final body = TextEditingController(text: widget.initialBody);
  NoticeDraft? draft;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Text(draft == null ? l.adminNoticeSend : l.adminNoticePreview),
        scrollable: true,
        content: SizedBox(width: 440, child: _content(l)),
        actions: _actions(l),
      ),
    );
  }

  Widget _content(AppLocalizations l) {
    final recipient = switch (widget.audience) {
      NoticeAudience.clients => l.adminAllClients,
      NoticeAudience.advocates => l.adminAllAdvocates,
      NoticeAudience.individual =>
        widget.member!.name.isEmpty ? l.adminUnnamed : widget.member!.name,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(recipient, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        if (draft case final preview?) ...[
          Text('${l.adminRecipients} · ${preview.expectedCount}'),
          const SizedBox(height: 12),
          Text(preview.title, style: Theme.of(context).textTheme.titleLarge),
          Text(preview.body),
        ] else ...[
          TextField(
            controller: title,
            maxLength: 120,
            enabled: !busy,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l.adminNoticeTitle),
          ),
          TextField(
            controller: body,
            maxLength: 2000,
            minLines: 3,
            maxLines: 6,
            enabled: !busy,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l.adminNoticeBody),
          ),
        ],
        if (error case final message?) ...[
          const SizedBox(height: 12),
          Semantics(liveRegion: true, child: Text(message)),
        ],
      ],
    );
  }

  List<Widget> _actions(AppLocalizations l) => [
    AppButton.secondary(
      label: draft == null ? l.cancelAction : l.workspaceBack,
      onPressed: busy ? null : _back,
    ),
    AppButton.primary(
      label: draft == null ? l.adminNoticePreview : l.adminNoticeSend,
      isLoading: busy,
      onPressed: busy || title.text.trim().isEmpty || body.text.trim().isEmpty
          ? null
          : () => draft == null ? _preview(l) : _send(l),
    ),
  ];

  void _back() {
    if (draft == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        draft = null;
        error = null;
      });
    }
  }

  Future<void> _preview(AppLocalizations l) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final count = widget.member == null
          ? await widget.repo.audienceCount(widget.audience)
          : 1;
      if (!mounted) return;
      setState(() {
        if (count == 0) {
          error = l.adminEmpty;
          return;
        }
        draft = NoticeDraft(
          const Uuid().v4(),
          widget.audience,
          widget.member?.id,
          title.text.trim(),
          body.text.trim(),
          count,
        );
      });
    } catch (_) {
      if (mounted) setState(() => error = l.adminLoadError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _send(AppLocalizations l) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final delivered = await widget.repo.send(draft!);
      if (mounted) Navigator.pop(context, delivered);
    } on NoticeAudienceChanged {
      if (mounted) {
        setState(() {
          draft = null;
          error = l.adminAudienceChanged;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = l.adminSendError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
