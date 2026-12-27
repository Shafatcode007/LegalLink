import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:legal_link/shared/shared.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/client_case.dart';
import '../../domain/entities/public_advocate.dart';
import '../providers/advocate_discovery_providers.dart';
import 'case_draft_form.dart';
import 'case_type_labels.dart';

/// Request Advocate sheet: pick an existing unassigned case OR create a
/// new one (optional case number), add an optional message, and submit
/// through `request_advocate` / `request_advocate_with_new_case`.
///
/// [preselectedCaseId] threads the originating `/cases/:caseId` context
/// through the directory → profile chain; it wins when eligible, otherwise
/// a lone eligible case auto-selects so the send button is never dead on
/// arrival without explanation.
class RequestAdvocateSheet extends ConsumerStatefulWidget {
  const RequestAdvocateSheet({
    required this.advocate,
    this.preselectedCaseId,
    super.key,
  });

  final PublicAdvocate advocate;
  final String? preselectedCaseId;

  @override
  ConsumerState<RequestAdvocateSheet> createState() =>
      _RequestAdvocateSheetState();
}

class _RequestAdvocateSheetState extends ConsumerState<RequestAdvocateSheet> {
  static const _modeExisting = 'existing';
  static const _modeNew = 'new';

  String _mode = _modeExisting;
  String? _selectedCaseId;
  ClientCaseDraft? _draft;
  bool _submitting = false;
  String? _error;
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  /// Explicit tap > threaded preselection > single-eligible auto-select.
  String? _resolveSelection(List<ClientCaseBrief> list) {
    final explicit = _selectedCaseId;
    if (explicit != null && list.any((c) => c.id == explicit)) {
      return explicit;
    }
    final pre = widget.preselectedCaseId;
    if (pre != null) return list.any((c) => c.id == pre) ? pre : null;
    if (list.length == 1) return list.single.id;
    return null;
  }

  bool _canSubmit(String? selected) {
    if (_submitting) return false;
    if (_mode == _modeExisting) return selected != null;
    final draft = _draft;
    return draft != null &&
        draft.validationError() == null &&
        widget.advocate.specializations.contains(draft.caseType);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final casesAsync = ref.watch(unassignedClientCasesProvider);
    final available = casesAsync.value ?? const <ClientCaseBrief>[];
    final caseId = widget.preselectedCaseId;
    final list = available
        .where(
          (item) =>
              (caseId == null || item.id == caseId) &&
              widget.advocate.specializations.contains(item.caseType),
        )
        .toList();
    final selected = _resolveSelection(list);
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Column(
        children: [
          _header(l10n),
          Expanded(
            child: _body(l10n, casesAsync, list, selected, scrollController),
          ),
        ],
      ),
    );
  }

  Widget _body(
    AppLocalizations l10n,
    AsyncValue<List<ClientCaseBrief>> casesAsync,
    List<ClientCaseBrief> list,
    String? selected,
    ScrollController scrollController,
  ) {
    final canSubmit = _canSubmit(selected);
    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.all(24),
      children: [
        if (widget.preselectedCaseId == null) ...[
          _modeSelector(l10n),
          const SizedBox(height: 20),
        ],
        if (_mode == _modeExisting)
          _existingCases(l10n, casesAsync, list, selected)
        else
          CaseDraftForm(
            allowedCaseTypes: widget.advocate.specializations,
            onDraftChange: (draft) {
              setState(() => _draft = draft);
            },
          ),
        const SizedBox(height: 20),
        _messageField(l10n),
        const SizedBox(height: 8),
        _pendingBanner(l10n, selected),
        if (_error != null) _errorBanner(l10n),
        const SizedBox(height: 16),
        AppButton.primary(
          label: l10n.sendRequestAction,
          icon: const Icon(Icons.send_rounded),
          isFullWidth: true,
          isLoading: _submitting,
          onPressed: canSubmit ? () => _submit(selected) : null,
        ),
        if (!canSubmit && !_submitting && widget.preselectedCaseId == null)
          _disabledHint(l10n),
      ],
    );
  }

  Widget _disabledHint(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      _mode == _modeExisting
          ? l10n.sendDisabledExistingHint
          : l10n.sendDisabledNewHint,
      style: AppTypography.caption(color: AppColors.oxfordMuted),
      textAlign: TextAlign.center,
    ),
  );

  Widget _header(AppLocalizations l10n) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.stone,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.requestSheetTitle, style: AppTypography.displayHeading()),
        const SizedBox(height: 4),
        Text(
          widget.advocate.fullName,
          style: AppTypography.uiBody(color: AppColors.oxfordSoft),
        ),
      ],
    ),
  );

  Widget _modeSelector(AppLocalizations l10n) => SegmentedButton<String>(
    segments: [
      ButtonSegment(
        value: _modeExisting,
        label: Text(l10n.selectExistingCaseTab),
      ),
      ButtonSegment(value: _modeNew, label: Text(l10n.createNewCaseTab)),
    ],
    selected: {_mode},
    onSelectionChanged: (selection) => setState(() {
      _mode = selection.first;
      _error = null;
    }),
  );

  Widget _existingCases(
    AppLocalizations l10n,
    AsyncValue<List<ClientCaseBrief>> casesAsync,
    List<ClientCaseBrief> list,
    String? selected,
  ) {
    return casesAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: LegalSkeletonLoader(width: double.infinity, height: 96),
      ),
      // A failed query is NEVER rendered as "no open cases" — show the
      // mapped cause plus an explicit retry that re-runs the provider.
      error: (e, _) => _queryError(l10n, e),
      data: (available) {
        if (list.isEmpty &&
            available.any(
              (item) =>
                  widget.preselectedCaseId == null ||
                  item.id == widget.preselectedCaseId,
            )) {
          return _inlineText(l10n.advocateSpecialtyMismatch);
        }
        if (list.isEmpty) {
          return widget.preselectedCaseId == null
              ? _emptyExisting(l10n)
              : _inlineText(l10n.caseReplacementUnavailable);
        }
        return Column(
          children: [
            for (final brief in list) _caseTile(l10n, brief, selected),
          ],
        );
      },
    );
  }

  Widget _queryError(AppLocalizations l10n, Object error) => Column(
    children: [
      _inlineText(describeFailure(error)),
      Align(
        alignment: Alignment.center,
        child: AppButton.secondary(
          label: l10n.loadFailedRetry,
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => ref.invalidate(unassignedClientCasesProvider),
        ),
      ),
    ],
  );

  Widget _emptyExisting(AppLocalizations l10n) => Column(
    children: [
      _inlineText('${l10n.noUnassignedCases}\n${l10n.createNewCaseTabHint}'),
      AppButton.secondary(
        label: l10n.createNewCaseTab,
        icon: const Icon(Icons.add_rounded),
        onPressed: () => setState(() {
          _mode = _modeNew;
          _error = null;
        }),
      ),
    ],
  );

  Widget _caseTile(
    AppLocalizations l10n,
    ClientCaseBrief brief,
    String? selected,
  ) {
    final isSelected = selected == brief.id;
    final title = (brief.caseNumber ?? '').trim().isEmpty
        ? l10n.noCaseNumberLabel
        : brief.caseNumber!;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: isSelected
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppColors.brass, width: 1.5),
            )
          : null,
      child: ListTile(
        leading: Icon(
          isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: isSelected ? AppColors.brass : AppColors.stoneText,
        ),
        title: Text(title, style: AppTypography.uiBody()),
        subtitle: Text(
          [
            caseTypeLabel(brief.caseType, l10n),
            if (brief.district != null) brief.district!,
            if (brief.court != null) brief.court!,
          ].join(' · '),
          style: AppTypography.caption(color: AppColors.oxfordMuted),
        ),
        trailing: brief.pendingRequestCount > 0
            ? _chip(l10n.pendingCount(brief.pendingRequestCount))
            : null,
        onTap: () => setState(() {
          _selectedCaseId = brief.id;
          _error = null;
        }),
      ),
    );
  }

  Widget _chip(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.brassWash,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(label, style: AppTypography.badgeText(color: AppColors.brass)),
  );

  Widget _messageField(AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(l10n.messageToAdvocateLabel, style: AppTypography.label()),
      const SizedBox(height: 8),
      MinTapTarget(
        child: TextField(
          controller: _message,
          maxLines: 3,
          maxLength: ClientCaseDraft.maxMessageLength,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
      ),
    ],
  );

  Widget _pendingBanner(AppLocalizations l10n, String? selected) {
    final requests = ref.watch(clientAdvocateRequestsProvider);
    final hasPending =
        requests.value?.any(
          (r) =>
              r.isPending &&
              r.advocateId == widget.advocate.id &&
              (selected == null || r.caseId == selected),
        ) ??
        false;
    if (!hasPending) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.brassWash,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.hourglass_top_rounded, color: AppColors.brass),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.existingPendingBanner,
              style: AppTypography.uiBody(fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorBanner(AppLocalizations l10n) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.burgundyWash,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline, color: AppColors.burgundy),
        const SizedBox(width: 10),
        Expanded(
          child: Text(_error!, style: AppTypography.uiBody(fontSize: 14)),
        ),
      ],
    ),
  );

  Widget _inlineText(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Text(
      text,
      style: AppTypography.uiBody(color: AppColors.oxfordSoft),
      textAlign: TextAlign.center,
    ),
  );

  Future<void> _submit(String? selected) async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final router = GoRouter.maybeOf(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = AppLocalizations.of(context);
    try {
      final request = await ref.read(submitAdvocateRequestProvider)(
        advocateId: widget.advocate.id,
        caseId: _mode == _modeExisting ? selected : null,
        newCase: _mode == _modeNew ? _draft : null,
        message: _message.text.trim().isEmpty ? null : _message.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger?.showSnackBar(SnackBar(content: Text(l10n.requestSent)));
      if (router != null) {
        router.go('/cases/${Uri.encodeComponent(request.caseId)}');
      }
    } catch (e) {
      if (!mounted) return;
      final message = describeFailure(e);
      final unverified =
          message == describeFailure(StateError('not_verified_advocate'));
      setState(() {
        _submitting = false;
        _error = unverified
            ? l10n.advocateNotFound
            : message == 'advocate_specialty_mismatch'
            ? l10n.advocateSpecialtyMismatch
            : message;
      });
      if (unverified) _dropStaleAdvocate();
    }
  }

  /// Verification was withdrawn after this advocate was listed.
  void _dropStaleAdvocate() {
    ref.invalidate(advocateProfileProvider(widget.advocate.id));
    ref
        .read(advocateSearchProvider.notifier)
        .search(ref.read(advocateSearchProvider).filter);
  }
}
