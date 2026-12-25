import 'dart:convert';

import 'case_services.dart';
import 'entities/case_export.dart';

/// Pure, deterministic generators for the Case Details export feature.
///
/// Security model (mirrors `invoiceHtml` / billing_xss_test.dart):
/// - EVERY dynamic value passes through `const HtmlEscape().convert(...)`.
/// - Statute URLs are only embedded into `href` after matching the
///   official bdlaws print pattern (the DB CHECK constraint is the first
///   gate; this is defense-in-depth).
/// - Bangla conjuncts (যুক্তাক্ষর) survive because the dossier is UTF-8
///   HTML with an explicit charset meta + Bengali-safe font stack, and
///   the TXT summary is plain UTF-8 — no Helvetica `pdf` font path that
///   would break conjuncts.
abstract final class CaseDossier {
  static final _statuteUrlPattern = RegExp(
    r'^https://bdlaws\.minlaw\.gov\.bd/act-print-[0-9]+\.html$',
  );

  static String escape(Object? value) =>
      const HtmlEscape().convert(value?.toString() ?? '');

  /// Strips path traversal + Windows/URL-illegal characters, collapses
  /// whitespace, caps length; empty/blank input falls back to `case`.
  static String sanitizeExportFileName(String raw) {
    var cleaned = raw.replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1F]'), '_');
    cleaned = cleaned.replaceAll(RegExp(r'\.{2,}'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    cleaned = cleaned.replaceAll(RegExp(r'^[_.]+|[_.]+$'), '');
    if (cleaned.length > 60) cleaned = cleaned.substring(0, 60).trim();
    return cleaned.isEmpty ? 'case' : cleaned;
  }

  static String dossierFileName(CaseExportBundle bundle) {
    final base = sanitizeExportFileName(
      (bundle.caseNumberNormalized ?? bundle.caseNumber ?? '').isNotEmpty
          ? (bundle.caseNumberNormalized ?? bundle.caseNumber!)
          : bundle.caseId,
    );
    final stamp = _dateStamp(bundle.generatedAt ?? DateTime.now());
    return 'legallink_case_${base}_$stamp';
  }

  /// Self-contained, print-ready A4 HTML dossier.
  static String html(CaseExportBundle bundle, Set<CaseExportSection> sections) {
    final b = bundle;
    final parts = <String>[
      '<!DOCTYPE html>',
      '<html lang="bn">',
      '<head>',
      '<meta charset="utf-8">',
      '<meta name="viewport" content="width=device-width, initial-scale=1">',
      '<title>LegalLink — ${escape(b.caseNumber ?? b.caseId)}</title>',
      '<style>${_css()}</style>',
      '</head>',
      '<body>',
      _header(b),
      _caseFacts(b),
      if (sections.contains(CaseExportSection.feeClearance)) _feeClearance(b),
      if (sections.contains(CaseExportSection.advocateHistory))
        _advocateHistory(b),
      if (sections.contains(CaseExportSection.hearingHistory)) _hearings(b),
      if (sections.contains(CaseExportSection.documentsList)) _documents(b),
      if (sections.contains(CaseExportSection.applicableStatutes)) _statutes(b),
      _disclaimer(),
      '<footer>LegalLink — ${escape(b.appAttribution)} · ${escape(_fmtDateTime(b.generatedAt))}</footer>',
      '</body>',
      '</html>',
    ];
    return parts.join('\n');
  }

  /// Plain-text handover summary for WhatsApp / Messenger / email.
  static String text(CaseExportBundle bundle, Set<CaseExportSection> sections) {
    final b = bundle;
    return <String>[
      ..._textHeader(b),
      if (sections.contains(CaseExportSection.feeClearance)) ...[
        _feeLine(b),
        '',
      ],
      if (sections.contains(CaseExportSection.advocateHistory))
        ..._textAdvocate(b),
      if (sections.contains(CaseExportSection.hearingHistory))
        ..._textHearings(b),
      if (sections.contains(CaseExportSection.documentsList))
        ..._textDocuments(b),
      if (sections.contains(CaseExportSection.applicableStatutes))
        ..._textStatutes(b),
      ..._textDisclaimer(),
    ].join('\n');
  }

  static List<String> _textHeader(CaseExportBundle b) => [
    'LegalLink — Case Dossier / মামলার তথ্যসূত্র',
    'Generated / তৈরি: ${_fmtDateTime(b.generatedAt)}',
    '=' * 48,
    'Case No / মামলা নং: ${_orDash(b.caseNumberNormalized ?? b.caseNumber)}',
    'Type / ধরন: ${_orDash(b.caseType)}',
    'State / অবস্থা: ${_orDash(b.state)}',
    'Court / আদালত: ${_orDash(b.court)}',
    'District / জেলা: ${_orDash(b.district)}',
    if ((b.description ?? '').isNotEmpty) 'Details / বিবরণ: ${b.description}',
    '',
  ];

  static List<String> _textAdvocate(CaseExportBundle b) => [
    'Advocate / আইনজীবী: ${_orDash(b.advocateName)}',
    for (final h in b.advocateHistory)
      '  - ${_fmtDate(h.createdAt)}: ${h.action} '
          '(${h.feeStatus}, paid ${_bdt(h.paidTotal)} ${h.currency})',
    '',
  ];

  static List<String> _textHearings(CaseExportBundle b) => [
    'Hearings / শুনানি:',
    if (b.hearings.isEmpty) '  (none / নেই)',
    for (final h in b.hearings)
      '  - ${_fmtDate(h.hearingDate)} ${_orDash(h.court)}'
          '${(h.outcomeNotes ?? '').isNotEmpty ? ': ${h.outcomeNotes}' : ''}'
          '${h.nextHearingDate != null ? ' (next: ${_fmtDate(h.nextHearingDate)})' : ''}',
    '',
  ];

  static List<String> _textDocuments(CaseExportBundle b) => [
    'Documents / নথি:',
    if (b.documents.isEmpty) '  (none / নেই)',
    for (final d in b.documents) '  - ${d.docType} (${d.status})',
    '',
  ];

  static List<String> _textStatutes(CaseExportBundle b) {
    if (b.statutes.isEmpty) return const [];
    return [
      'Applicable laws / প্রযোজ্য আইন:',
      for (final s in b.statutes) ...[
        '  - ${s.title}${s.year != null ? ' (${s.year})' : ''}',
        if ((s.sourceUrl ?? '').isNotEmpty &&
            _statuteUrlPattern.hasMatch(s.sourceUrl!))
          '    ${s.sourceUrl}',
      ],
      '',
    ];
  }

  static List<String> _textDisclaimer() => [
    '=' * 48,
    'Verification disclaimer / যাচাইয়ের ঘোষণা:',
    'EN: This dossier is a client-shared summary, not a certified court',
    'record. Verify every fact with the court record and the current',
    'advocate before relying on it. Not legal advice.',
    'BN: এটি ক্লায়েন্ট-শেয়ার সারাংশ, নথিভুক্ত আদালত রেকর্ড নয়। যেকোনো',
    'তথ্যের আগে আদালতের রেকর্ড ও বর্তমান আইনজীবীর কাছে যাচাই করুন।',
    'এটি আইনি পরামর্শ নয়।',
  ];

  // ------------------------------------------------------------------
  // HTML sections
  // ------------------------------------------------------------------

  static String _header(CaseExportBundle b) =>
      '<header>'
      '<h1>LegalLink — Case Dossier / মামলার তথ্যসূত্র</h1>'
      '<p class="meta">Generated / তৈরি: ${escape(_fmtDateTime(b.generatedAt))}'
      ' · ${escape(b.appAttribution)}</p>'
      '</header>';

  static String _caseFacts(CaseExportBundle b) {
    final rows = <String, String>{
      'Case No / মামলা নং': _orDash(b.caseNumberNormalized ?? b.caseNumber),
      'Type / ধরন': _orDash(b.caseType),
      'State / অবস্থা': _orDash(b.state),
      'Court / আদালত': _orDash(b.court),
      'District / জেলা': _orDash(b.district),
      'Filed / তৈরি তারিখ': _orDash(_fmtDate(b.createdAt)),
      'Updated / হালনাগাদ': _orDash(_fmtDate(b.updatedAt)),
      if ((b.description ?? '').isNotEmpty) 'Details / বিবরণ': b.description!,
    };
    final body = rows.entries
        .map(
          (e) =>
              '<tr><th>${escape(e.key)}</th><td>${escape(e.value)}</td></tr>',
        )
        .join();
    return '<section><h2>Case Facts / মামলার তথ্য</h2>'
        '<table>$body</table></section>';
  }

  static String _feeClearance(CaseExportBundle b) {
    final s = b.invoicesSummary;
    final badge = switch (s.feeClearanceStatus) {
      'all_paid' => ('fees-paid', 'ALL FEES PAID / সকল ফি পরিশোধিত'),
      'no_invoices_issued' => (
        'fees-none',
        'NO INVOICES ISSUED / কোনো বিল ইস্যু হয়নি',
      ),
      'unpaid_fees' => ('fees-unpaid', 'UNPAID FEES REMAIN / বকেয়া ফি রয়েছে'),
      _ => ('fees-none', 'NO ADVOCATE FEES ON RECORD / রেকর্ডে ফি নেই'),
    };
    return '<section><h2>Fee Clearance / ফি ক্লিয়ারেন্স</h2>'
        '<p><span class="badge ${badge.$1}">${escape(badge.$2)}</span></p>'
        '<table>'
        '<tr><th>Paid / পরিশোধিত</th><td>${s.paidCount} · ${escape(_bdt(s.paidTotal))} ${escape(s.currency)}</td></tr>'
        '<tr><th>Unpaid / বকেয়া</th><td>${s.unpaidCount} · ${escape(_bdt(s.unpaidTotal))} ${escape(s.currency)}</td></tr>'
        '</table></section>';
  }

  static String _advocateHistory(CaseExportBundle b) {
    final rows = StringBuffer();
    if (b.advocateHistory.isEmpty) {
      rows.write(
        '<tr><td colspan="4">No handover history / হ্যান্ডওভার ইতিহাস নেই</td></tr>',
      );
    }
    for (final h in b.advocateHistory) {
      rows.write(
        '<tr>'
        '<td>${escape(_fmtDate(h.createdAt))}</td>'
        '<td>${escape(h.action)}</td>'
        '<td>${escape(h.feeStatus)}</td>'
        '<td>${h.paidInvoiceCount} · ${escape(_bdt(h.paidTotal))} ${escape(h.currency)}</td>'
        '</tr>',
      );
    }
    return '<section><h2>Advocate Handover / আইনজীবী হ্যান্ডওভার</h2>'
        '<p>Current advocate / বর্তমান আইনজীবী: ${escape(_orDash(b.advocateName))}</p>'
        '<table><tr><th>Date</th><th>Action</th><th>Fee status</th><th>Paid</th></tr>'
        '$rows</table></section>';
  }

  static String _hearings(CaseExportBundle b) {
    if (b.hearings.isEmpty) {
      return '<section><h2>Hearing Timeline / শুনানির সময়রেখা</h2>'
          '<p>No published hearings / প্রকাশিত শুনানি নেই</p></section>';
    }
    final items = b.hearings
        .map(
          (h) =>
              '<li>'
              '<strong>${escape(_fmtDate(h.hearingDate))}</strong>'
              ' ${escape(_orDash(h.court))}'
              '${(h.outcomeNotes ?? '').isNotEmpty ? ' — ${escape(h.outcomeNotes)}' : ''}'
              '${h.nextHearingDate != null ? ' (next: ${escape(_fmtDate(h.nextHearingDate))})' : ''}'
              '</li>',
        )
        .join();
    return '<section><h2>Hearing Timeline / শুনানির সময়রেখা</h2><ul>$items</ul></section>';
  }

  static String _documents(CaseExportBundle b) {
    if (b.documents.isEmpty) {
      return '<section><h2>Document Checklist / নথির তালিকা</h2>'
          '<p>No documents / নথি নেই</p></section>';
    }
    final rows = b.documents
        .map(
          (d) =>
              '<tr>'
              '<td>${escape(d.docType)}</td>'
              '<td>${escape(_orDash(d.mimeType))}</td>'
              '<td>${escape(_orDash(d.sizeBytes?.toString()))}</td>'
              '<td>${escape(d.status)}</td>'
              '<td>${escape(_fmtDate(d.createdAt))}</td>'
              '</tr>',
        )
        .join();
    return '<section><h2>Document Checklist / নথির তালিকা</h2>'
        '<table><tr><th>Type</th><th>MIME</th><th>Bytes</th><th>Status</th><th>Date</th></tr>'
        '$rows</table></section>';
  }

  static String _statutes(CaseExportBundle b) {
    if (b.statutes.isEmpty) return '';
    final items = b.statutes.map((s) {
      final url =
          (s.sourceUrl ?? '').isNotEmpty &&
              _statuteUrlPattern.hasMatch(s.sourceUrl!)
          ? s.sourceUrl!
          : null;
      final title = '${escape(s.title)}${s.year != null ? ' (${s.year})' : ''}';
      final link = url == null
          ? title
          : '<a href="${escape(url)}" rel="noopener noreferrer">$title</a>';
      return '<li>$link</li>';
    }).join();
    return '<section><h2>Applicable Laws / প্রযোজ্য আইন</h2><ul>$items</ul>'
        '<p class="meta">Links open the official source — verify the latest '
        'consolidated text on bdlaws.minlaw.gov.bd. Not legal advice / '
        'লিঙ্কগুলো অফিসিয়াল উৎস খোলে — হালনাগাদ সমন্বিত পাঠ '
        'bdlaws.minlaw.gov.bd-এ যাচাই করুন। আইনি পরামর্শ নয়।</p>'
        '</section>';
  }

  static String _disclaimer() =>
      '<section class="disclaimer">'
      '<h2>Verification Disclaimer / যাচাইয়ের ঘোষণা</h2>'
      '<p>EN: This dossier is a client-shared summary, not a certified court '
      'record. Verify every fact with the court record and the current '
      'advocate before relying on it. Not legal advice.</p>'
      '<p>BN: এটি ক্লায়েন্ট-শেয়ার সারাংশ, নথিভুক্ত আদালত রেকর্ড নয়। যেকোনো '
      'তথ্যের আগে আদালতের রেকর্ড ও বর্তমান আইনজীবীর কাছে যাচাই করুন। '
      'এটি আইনি পরামর্শ নয়।</p>'
      '</section>';

  static String _css() => '''
:root { color-scheme: light; }
* { box-sizing: border-box; }
body {
  font-family: 'Noto Sans Bengali', 'Nirmala UI', system-ui, sans-serif;
  color: #1A1E28; background: #F0EEE8; margin: 0; padding: 24px;
  line-height: 1.55;
}
header h1 { font-size: 22px; margin: 0 0 4px; }
.meta { color: #6B7280; font-size: 12px; margin: 0 0 16px; }
section { background: #F7F5F1; border: 1px solid #CFC7B6; border-radius: 12px;
  padding: 16px 20px; margin-bottom: 16px; }
h2 { font-size: 16px; margin: 0 0 10px; color: #7F5B12; }
table { border-collapse: collapse; width: 100%; font-size: 14px; }
th, td { border: 1px solid #CFC7B6; padding: 6px 10px; text-align: left;
  vertical-align: top; }
th { background: #EFE7D6; font-weight: 600; }
ul { margin: 0; padding-left: 20px; }
li { margin-bottom: 6px; font-size: 14px; }
.badge { display: inline-block; padding: 4px 12px; border-radius: 999px;
  font-weight: 700; font-size: 13px; }
.fees-paid { background: #E4EEE6; color: #2F4A38; }
.fees-none { background: #EFE7D6; color: #7F5B12; }
.fees-unpaid { background: #F3E2E4; color: #7A2230; }
a { color: #7F5B12; }
.disclaimer { border-color: #7A2230; }
footer { color: #6B7280; font-size: 12px; margin-top: 8px; }
@media print {
  body { background: #fff; padding: 0; }
  section { break-inside: avoid; border-color: #999; }
  .badge { border: 1px solid currentColor; }
}
''';

  // ------------------------------------------------------------------
  // Formatters
  // ------------------------------------------------------------------

  static String _orDash(String? value) =>
      (value == null || value.trim().isEmpty) ? '—' : value;

  static String _feeLine(CaseExportBundle b) {
    final s = b.invoicesSummary;
    final badge = switch (s.feeClearanceStatus) {
      'all_paid' => 'ALL FEES PAID / সকল ফি পরিশোধিত',
      'no_invoices_issued' => 'NO INVOICES ISSUED / কোনো বিল ইস্যু হয়নি',
      'unpaid_fees' => 'UNPAID FEES REMAIN / বকেয়া ফি রয়েছে',
      _ => 'NO ADVOCATE FEES ON RECORD / রেকর্ডে ফি নেই',
    };
    return 'Fee clearance / ফি ক্লিয়ারেন্স: $badge '
        '(paid ${s.paidCount} · ${_bdt(s.paidTotal)} ${s.currency}; '
        'unpaid ${s.unpaidCount} · ${_bdt(s.unpaidTotal)} ${s.currency})';
  }

  static String _bdt(double value) => money(paisa(value));

  static String _dateStamp(DateTime? value) {
    final d = (value ?? DateTime.now()).toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}${two(d.month)}${two(d.day)}';
  }

  static String _fmtDate(DateTime? value) {
    if (value == null) return '—';
    final d = value.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  static String _fmtDateTime(DateTime? value) {
    if (value == null) return '—';
    final d = value.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${_fmtDate(d)} ${two(d.hour)}:${two(d.minute)} UTC';
  }
}
