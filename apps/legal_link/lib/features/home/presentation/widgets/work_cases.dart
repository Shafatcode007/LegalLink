import 'package:flutter/material.dart';

import '../../../../app/config.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/shared.dart';
import '../../domain/advocate_work.dart';

enum _View { all, active, today, reviews, bills }

class WorkCases extends StatefulWidget {
  const WorkCases({
    super.key,
    required this.rows,
    required this.open,
    required this.canAccept,
  });
  final List<WorkCase> rows;
  final ValueChanged<String> open;
  final bool canAccept;
  @override
  State<WorkCases> createState() => _WorkCasesState();
}

class _WorkCasesState extends State<WorkCases> {
  _View view = _View.all;
  int _count(WorkCase row, _View filter) => switch (filter) {
    _View.all => 1,
    _View.active => row.closed ? 0 : 1,
    _View.today => row.today ? 1 : 0,
    _View.reviews => row.reviews,
    _View.bills => row.outstanding,
  };
  Widget _empty(AppLocalizations l) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Icon(
            Icons.folder_open_rounded,
            size: 40,
            color: AppColors.brass,
          ),
          const SizedBox(height: 12),
          Text(l.workNoCases, style: Theme.of(context).textTheme.titleMedium),
          if (widget.canAccept) ...[
            const SizedBox(height: 8),
            Text(l.workNoCasesHint, textAlign: TextAlign.center),
          ],
          const SizedBox(height: 12),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => widget.open('/advocate/requests'),
            child: Text(l.workNoCasesAction, textAlign: TextAlign.center),
          ),
        ],
      ),
    ),
  );
  Widget _filters(Map<_View, String> labels) => Wrap(
    spacing: 8,
    runSpacing: 6,
    children: [
      for (final entry in labels.entries)
        ChoiceChip(
          selectedColor: AppColors.brassWash,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          label: Text(
            '${entry.value} · ${widget.rows.fold<int>(0, (n, row) => n + _count(row, entry.key))}',
          ),
          selected: view == entry.key,
          onSelected: (_) => setState(() => view = entry.key),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final labels = {
      _View.all: l.workAll,
      _View.active: l.workActive,
      _View.today: l.workToday,
      _View.reviews: l.workReviews,
      _View.bills: l.workBills,
    };
    final visible = widget.rows.where((row) => _count(row, view) > 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.workCases, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        _filters(labels),
        const SizedBox(height: 12),
        if (widget.rows.isEmpty)
          _empty(l)
        else ...[
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(l.workEmpty),
            ),
          for (final row in visible) _CaseCard(row: row, open: widget.open),
        ],
      ],
    );
  }
}

class _CaseCard extends StatelessWidget {
  const _CaseCard({required this.row, required this.open});
  final WorkCase row;
  final ValueChanged<String> open;
  String _type(AppLocalizations l) => switch (row.type) {
    'criminal' => l.specializationCriminal,
    'bail' => l.specializationBail,
    'family' => l.specializationFamily,
    'property' => l.specializationProperty,
    'labor' => l.specializationLabor,
    'women_child' => l.specializationWomenChild,
    _ => row.type,
  };
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final id = Uri.encodeComponent(row.id);
    final date = DateTime.tryParse(row.nextDate ?? '');
    final name = row.clientName?.trim() ?? '';
    final number = row.number.trim();
    final title = [
      number.isEmpty ? l.noCaseNumberLabel : number,
      if (name.isNotEmpty) name,
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!AppConfig.useSupabaseAuth) Text(l.workDemo),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            Text(
              [
                _type(l),
                if (row.court.isNotEmpty) row.court,
                if (row.closed) l.workClosed,
              ].join(' · '),
            ),
            if (!row.closed &&
                date != null &&
                row.nextDate!.compareTo(dhakaDate(DateTime.now())) >= 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '${l.workNext} · ${MaterialLocalizations.of(context).formatMediumDate(date)}',
                  style: const TextStyle(
                    color: AppColors.brass,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const Divider(height: 24),
            _actions(l, id),
          ],
        ),
      ),
    );
  }

  Widget _actions(AppLocalizations l, String id) {
    Widget action(IconData icon, String label, String path) => TextButton.icon(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      onPressed: () => open(path),
      icon: Icon(icon),
      label: Text(label),
    );
    return Wrap(
      spacing: 6,
      children: [
        if (!row.closed)
          action(Icons.edit_note, l.workNote, '/cases/$id/hearings/new'),
        action(Icons.timeline, l.workTimeline, '/cases/$id'),
        action(
          Icons.chat_bubble_outline,
          l.caseMessagesTitle,
          '/cases/$id/messages',
        ),
        action(
          Icons.folder_copy_outlined,
          l.caseFilesTitle,
          '/cases/$id/files',
        ),
        action(
          Icons.fact_check_outlined,
          row.reviews == 0
              ? l.workDocuments
              : '${l.workDocuments} (${row.reviews})',
          '/cases/$id/checklist',
        ),
        action(
          Icons.receipt_long_outlined,
          row.outstanding == 0
              ? l.workInvoices
              : '${l.workInvoices} (${row.outstanding})',
          '/invoices?caseId=$id',
        ),
      ],
    );
  }
}
