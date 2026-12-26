import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/widgets/nav_app_bar_controls.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../../cases/domain/case_messages.dart';
import '../../domain/case_files.dart';

typedef _FilePage = ({CaseConversation thread, List<SharedCaseFile> files});

class CaseFilesScreen extends ConsumerStatefulWidget {
  const CaseFilesScreen({
    required this.caseId,
    this.checklistItemId,
    this.checklistLabel,
    this.onShared,
    super.key,
  });

  final String caseId;
  final String? checklistItemId, checklistLabel;
  final Future<void> Function()? onShared;

  @override
  ConsumerState<CaseFilesScreen> createState() => _CaseFilesScreenState();
}

class _CaseFilesScreenState extends ConsumerState<CaseFilesScreen> {
  late Future<_FilePage?> _page = _load();
  int _offset = 0;
  bool _busy = false;
  ({SelectedCaseFile file, String id, CaseConversation thread})? _pending;

  Future<_FilePage?> _load() async {
    final files = ref.read(caseFilesProvider);
    final thread = await ref
        .read(caseMessagesRepositoryProvider)
        ?.open(widget.caseId);
    if (files == null || thread == null) return null;
    return (
      thread: thread,
      files: await files.list(
        thread,
        offset: _offset,
        checklistItemId: widget.checklistItemId,
      ),
    );
  }

  void _reload([int offset = 0]) => setState(() {
    _offset = offset;
    _page = _load();
  });

  Future<void> _upload(CaseConversation thread) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l = AppLocalizations.of(context);
    try {
      if (!(_pending?.thread.matches(thread) ?? false)) _pending = null;
      final picked =
          _pending?.file ?? await ref.read(caseFileDeviceProvider).pick();
      if (picked == null || !mounted) return;
      final id = _pending?.id ?? const Uuid().v4();
      _pending = (file: picked, id: id, thread: thread);
      await ref
          .read(caseFilesProvider)!
          .upload(thread, picked, id, checklistItemId: widget.checklistItemId);
      _pending = null;
      if (!mounted) return;
      _notice(l.caseFileShared);
      _reload();
      await widget.onShared?.call();
    } on ArgumentError {
      _pending = null;
      if (mounted) _notice(l.caseFileInvalid);
    } catch (_) {
      if (mounted) _notice(l.caseFileUploadError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _access(
    CaseConversation thread,
    SharedCaseFile file, {
    required bool preview,
  }) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final repo = ref.read(caseFilesProvider)!;
      if (preview && file.mimeType == 'application/pdf') {
        final url = await repo.previewPdf(thread, file);
        if (mounted) await _showPreview(file, url: url);
      } else {
        final bytes = await repo.download(thread, file);
        if (!mounted) return;
        if (preview) {
          await _showPreview(file, bytes: bytes);
        } else {
          await ref.read(caseFileDeviceProvider).save(file, bytes);
        }
      }
    } catch (_) {
      if (mounted) _notice(l.caseFileReadError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showPreview(SharedCaseFile file, {Uint8List? bytes, Uri? url}) {
    final l = AppLocalizations.of(context);
    return showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(file.name),
        scrollable: true,
        content: bytes != null
            ? Image.memory(bytes, fit: BoxFit.contain)
            : AppButton.primary(
                label: l.caseFileOpenPdf,
                onPressed: () async {
                  try {
                    if (await launchUrl(url!, webOnlyWindowName: '_blank')) {
                      if (dialog.mounted) Navigator.of(dialog).pop();
                      return;
                    }
                  } catch (_) {
                    // Keep the preview dialog open so the user can try again.
                  }
                  if (mounted) _notice(l.caseFileReadError);
                },
              ),
        actions: [
          AppButton.secondary(
            label: l.cancelAction,
            onPressed: () => Navigator.of(dialog).pop(),
          ),
        ],
      ),
    );
  }

  void _notice(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final fallback = '/cases/${Uri.encodeComponent(widget.caseId)}';
    return BackToHomePopScope(
      fallbackRoute: fallback,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: CaseNavLeadingButton(fallbackRoute: fallback),
          title: Text(l.caseFilesTitle),
          actions: [
            IconButton(
              tooltip: l.refreshAction,
              onPressed: _busy ? null : () => _reload(),
              icon: const Icon(Icons.refresh),
            ),
            const GoHomeActionButton(homeRoute: '/home'),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: FutureBuilder<_FilePage?>(
                future: _page,
                builder: (context, snapshot) => _body(l, snapshot),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AppLocalizations l, AsyncSnapshot<_FilePage?> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(child: GavelBreathingRingLoader());
    }
    if (snapshot.hasError) {
      return Center(
        child: AppButton.secondary(
          label: l.caseFileReadError,
          onPressed: () => _reload(),
        ),
      );
    }
    final page = snapshot.data;
    if (page == null) {
      return Center(
        child: Text(l.caseFilesUnavailable, textAlign: TextAlign.center),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (page.thread.caseNumber case final number?
            when number.trim().isNotEmpty)
          Text(number, style: Theme.of(context).textTheme.titleMedium),
        if (widget.checklistLabel case final label?)
          Text(label, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (page.thread.canSend)
          _uploadActions(l, page.thread)
        else
          Text(l.caseFilesReadOnly),
        const SizedBox(height: 16),
        if (page.files.isEmpty) Text(l.caseFilesEmpty),
        for (final file in page.files) _fileTile(l, page.thread, file),
        if (_offset > 0 || page.files.length >= CaseFiles.pageSize)
          _pagination(l, page.files.length),
      ],
    );
  }

  Widget _uploadActions(AppLocalizations l, CaseConversation thread) => Wrap(
    spacing: 12,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      AppButton.primary(
        label: _pending == null ? l.caseFileUpload : l.retryAction,
        icon: const Icon(Icons.upload_file_outlined),
        isLoading: _busy,
        onPressed: _busy ? null : () => _upload(thread),
      ),
      if (_pending != null)
        AppButton.secondary(
          label: l.cancelAction,
          onPressed: _busy ? null : () => setState(() => _pending = null),
        )
      else
        Text(l.caseFileFormats),
    ],
  );

  Widget _fileTile(
    AppLocalizations l,
    CaseConversation thread,
    SharedCaseFile file,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(file.name, style: Theme.of(context).textTheme.titleMedium),
            Text(_fileMetadata(l, thread, file)),
            Wrap(
              spacing: 8,
              children: [
                if (file.canPreview)
                  TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _access(thread, file, preview: true),
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text(l.caseFilePreview),
                  ),
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _access(thread, file, preview: false),
                  icon: const Icon(Icons.download_outlined),
                  label: Text(l.caseFileDownload),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _fileMetadata(
    AppLocalizations l,
    CaseConversation thread,
    SharedCaseFile file,
  ) {
    final sender = file.senderId == thread.viewerId
        ? l.caseMessageYou
        : file.senderId == thread.clientId
        ? l.clientRole
        : l.advocateRole;
    final date = file.createdAt;
    return [
      sender,
      if (date != null)
        MaterialLocalizations.of(context).formatShortDate(date.toLocal()),
      if (file.size case final size?) '${(size / 1024).ceil()} KB',
    ].join(' · ');
  }

  Widget _pagination(AppLocalizations l, int count) => Wrap(
    spacing: 8,
    children: [
      AppButton.secondary(
        label: l.adminPrevious,
        onPressed: _offset == 0 || _busy
            ? null
            : () => _reload(_offset - CaseFiles.pageSize),
      ),
      AppButton.secondary(
        label: l.adminNext,
        onPressed: count < CaseFiles.pageSize || _busy
            ? null
            : () => _reload(_offset + CaseFiles.pageSize),
      ),
    ],
  );
}
