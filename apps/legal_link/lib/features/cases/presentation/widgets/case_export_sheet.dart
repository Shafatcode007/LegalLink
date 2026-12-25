import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/sources/case_dossier.dart';
import '../../domain/entities/case_export.dart';
import '../providers/case_management_providers.dart';

/// Bottom sheet: toggle optional dossier sections, then Download HTML /
/// Share Text / Copy Summary. Export logging is best-effort and never
/// blocks the user's file.
class CaseExportSheet extends ConsumerStatefulWidget {
  const CaseExportSheet({required this.caseId, super.key});

  final String caseId;

  static Future<void> show(BuildContext context, String caseId) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.parchmentElevated,
      builder: (_) => CaseExportSheet(caseId: caseId),
    );
  }

  @override
  ConsumerState<CaseExportSheet> createState() => _CaseExportSheetState();
}

class _CaseExportSheetState extends ConsumerState<CaseExportSheet> {
  final _selected = <CaseExportSection>{
    CaseExportSection.hearingHistory,
    CaseExportSection.feeClearance,
    CaseExportSection.advocateHistory,
    CaseExportSection.documentsList,
    CaseExportSection.applicableStatutes,
  };
  bool _busy = false;

  void _toggle(CaseExportSection section, bool on) {
    setState(() {
      if (on) {
        _selected.add(section);
      } else {
        _selected.remove(section);
      }
    });
  }

  Future<void> _downloadHtml() => _run(
    logFormat: 'html',
    build: (bundle, sections) => CaseDossier.html(bundle, sections),
    fileNameSuffix: '.html',
    mimeType: 'text/html',
  );

  Future<void> _shareText() => _runText(logFormat: 'txt', share: true);

  Future<void> _copyText() => _runText(logFormat: 'txt', share: false);

  Future<void> _run({
    required String logFormat,
    required String Function(CaseExportBundle, Set<CaseExportSection>) build,
    required String fileNameSuffix,
    required String mimeType,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final bundle = await ref.read(getCaseExportBundleProvider)(widget.caseId);
      if (!mounted) return;
      final bytes = Uint8List.fromList(utf8.encode(build(bundle, _selected)));
      await ref
          .read(caseFileDeliveryProvider)
          .deliverFile(
            fileName: '${CaseDossier.dossierFileName(bundle)}$fileNameSuffix',
            mimeType: mimeType,
            bytes: bytes,
          );
      await _finish(messenger, logFormat, l10n.exportSuccessHtml);
    } catch (_) {
      _fail(l10n, messenger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runText({
    required String logFormat,
    required bool share,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final bundle = await ref.read(getCaseExportBundleProvider)(widget.caseId);
      if (!mounted) return;
      final text = CaseDossier.text(bundle, _selected);
      final delivery = ref.read(caseFileDeliveryProvider);
      if (share) {
        await delivery.shareText(text);
      } else {
        await delivery.copyToClipboard(text);
      }
      await _finish(
        messenger,
        logFormat,
        share ? l10n.exportSuccessShared : l10n.exportSuccessCopied,
      );
    } catch (_) {
      _fail(l10n, messenger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish(
    ScaffoldMessengerState? messenger,
    String logFormat,
    String successLabel,
  ) async {
    if (!mounted) return;
    // Best-effort logging: a failed log must never undo the download.
    try {
      await ref.read(recordCaseExportProvider)(
        widget.caseId,
        format: logFormat,
        sections: [for (final s in _selected) s.wireValue],
      );
    } catch (_) {}
    if (!mounted) return;
    messenger?.showSnackBar(SnackBar(content: Text(successLabel)));
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  void _fail(AppLocalizations l10n, ScaffoldMessengerState? messenger) {
    if (mounted) {
      messenger?.showSnackBar(SnackBar(content: Text(l10n.exportFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bundleAsync = ref.watch(caseExportBundleProvider(widget.caseId));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.exportSheetTitle,
              style: AppTypography.displayHeading(fontSize: 18),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.exportPrintHint,
              style: AppTypography.caption(color: AppColors.oxfordMuted),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: bundleAsync.when(
                loading: () => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    l10n.exportLoading,
                    style: AppTypography.caption(color: AppColors.oxfordMuted),
                  ),
                ),
                error: (e, _) => Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.exportFailed,
                        style: AppTypography.uiBody(fontSize: 13),
                      ),
                    ),
                    AppButton.secondary(
                      label: l10n.loadFailedRetry,
                      onPressed: () => ref.invalidate(
                        caseExportBundleProvider(widget.caseId),
                      ),
                    ),
                  ],
                ),
                data: (_) => _sectionToggles(l10n),
              ),
            ),
            const SizedBox(height: 16),
            AppButton.primary(
              label: l10n.exportDownloadHtml,
              icon: const Icon(Icons.download_rounded),
              isFullWidth: true,
              isLoading: _busy,
              onPressed: _busy ? null : _downloadHtml,
            ),
            const SizedBox(height: 8),
            AppButton.secondary(
              label: l10n.exportShareText,
              icon: const Icon(Icons.ios_share_rounded),
              isFullWidth: true,
              isLoading: _busy,
              onPressed: _busy ? null : _shareText,
            ),
            const SizedBox(height: 8),
            AppButton.secondary(
              label: l10n.exportCopySummary,
              icon: const Icon(Icons.copy_all_rounded),
              isFullWidth: true,
              isLoading: _busy,
              onPressed: _busy ? null : _copyText,
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionToggles(AppLocalizations l10n) {
    String label(CaseExportSection s) => switch (s) {
      CaseExportSection.hearingHistory => l10n.exportSectionHearings,
      CaseExportSection.feeClearance => l10n.exportSectionFeeClearance,
      CaseExportSection.advocateHistory => l10n.exportSectionAdvocateHistory,
      CaseExportSection.documentsList => l10n.exportSectionDocuments,
      CaseExportSection.applicableStatutes => l10n.exportSectionStatutes,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.exportSectionsLabel, style: AppTypography.label()),
        for (final section in CaseExportSection.values)
          CheckboxListTile(
            value: _selected.contains(section),
            onChanged: (value) => _toggle(section, value ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: Text(
              label(section),
              style: AppTypography.uiBody(fontSize: 14),
            ),
          ),
      ],
    );
  }
}
