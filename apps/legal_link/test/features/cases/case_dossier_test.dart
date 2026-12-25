import 'package:flutter_test/flutter_test.dart';
import 'package:legal_link/features/cases/data/sources/case_dossier.dart';
import 'package:legal_link/features/cases/domain/entities/case_export.dart';

/// XSS + Bangla-conjunct regression suite for the Case Dossier generators
/// (mirrors the billing_xss_test.dart contract: every dynamic value is
/// HtmlEscape-escaped, Bangla Unicode survives intact).
void main() {
  const scriptPayload = '<script>alert(1)</script>';
  const imgOnerrorPayload = '"><img src=x onerror=alert(1)>';
  const jsHrefPayload = '<a href="javascript:alert(1)">click</a>';
  const banglaConjuncts = 'যুক্তাক্ষর ৪২০ নারী ও শিশু';

  CaseExportBundle hostileBundle({
    String caseNumber = scriptPayload,
    String? description = imgOnerrorPayload,
    String district = banglaConjuncts,
    String court = jsHrefPayload,
    String advocateName = scriptPayload,
    String hearingNotes = imgOnerrorPayload,
    String statuteTitle = '<script>alert(2)</script>',
  }) => CaseExportBundle(
    caseId: 'case-xss-1',
    caseNumber: caseNumber,
    caseNumberNormalized: caseNumber,
    caseType: 'women_child',
    state: 'active',
    district: district,
    court: court,
    description: description,
    advocateName: advocateName,
    advocateHistory: [
      CaseExportHistoryEntry(
        action: 'removed',
        feeStatus: 'all_paid',
        paidInvoiceCount: 1,
        paidTotal: 2300,
      ),
    ],
    hearings: [
      CaseExportHearing(
        hearingDate: DateTime.utc(2026, 12, 1),
        court: court,
        outcomeNotes: hearingNotes,
        nextHearingDate: DateTime.utc(2026, 12, 15),
      ),
    ],
    documents: [
      CaseExportDocument(
        docType: scriptPayload,
        mimeType: 'application/pdf',
        sizeBytes: 1024,
        status: imgOnerrorPayload,
      ),
    ],
    invoicesSummary: const CaseExportInvoicesSummary(
      paidCount: 1,
      paidTotal: 2300,
      feeClearanceStatus: 'all_paid',
    ),
    statutes: [
      CaseExportStatute(
        actId: 24,
        title: statuteTitle,
        year: 2013,
        sourceUrl: 'https://bdlaws.minlaw.gov.bd/act-print-24.html',
      ),
    ],
    generatedAt: DateTime.utc(2026, 12, 25, 10, 30),
  );

  void expectNoActiveHtmlConstructs(String html) {
    // Hostile tags must never appear raw. `<a>` IS legitimate here: the
    // dossier links official statute sources — every such link is
    // pattern-gated below.
    expect(
      RegExp(
        r'<(?:script|img|iframe|svg|object|embed)',
        caseSensitive: false,
      ).hasMatch(html),
      isFalse,
      reason: 'Active hostile HTML tag survived escaping',
    );
    expect(
      RegExp(r'<[^>]*\bon\w+\s*=', caseSensitive: false).hasMatch(html),
      isFalse,
      reason: 'Inline event handler attribute survived escaping',
    );
    // Every anchor href must be an official bdlaws print URL. HtmlEscape
    // encodes '/' as '&#47;' inside attributes; browsers decode entities
    // before URL parsing, so normalize before matching.
    final anchors = RegExp(
      r'<a\s[^>]*href="([^"]*)"',
      caseSensitive: false,
    ).allMatches(html);
    for (final m in anchors) {
      final href = m.group(1)!.replaceAll('&#47;', '/');
      expect(
        href,
        matches(r'^https://bdlaws\.minlaw\.gov\.bd/act-print-[0-9]+\.html$'),
        reason: 'Non-official statute link survived: $href',
      );
    }
  }

  const allSections = {
    CaseExportSection.hearingHistory,
    CaseExportSection.feeClearance,
    CaseExportSection.advocateHistory,
    CaseExportSection.documentsList,
    CaseExportSection.applicableStatutes,
  };

  group('caseDossier HTML escaping', () {
    test('escapes every injected field and preserves Bangla conjuncts', () {
      final html = CaseDossier.html(hostileBundle(), allSections);

      expectNoActiveHtmlConstructs(html);
      expect(html, contains('&lt;script&gt;alert(1)&lt;&#47;script&gt;'));
      expect(html, contains('&lt;img src=x onerror=alert(1)&gt;'));
      expect(html, contains('&lt;a href=&quot;javascript:alert(1)&quot;'));
      // Bangla Unicode intact (conjuncts, Bengali digits, space text).
      expect(html, contains('যুক্তাক্ষর'));
      expect(html, contains('৪২০'));
      expect(html, contains('নারী ও শিশু'));
      expect(html, contains('<meta charset="utf-8">'));
    });

    test('only embeds bdlaws-pattern URLs as links', () {
      final bundle = hostileBundle(statuteTitle: 'safe')
          .withStatuteUrl('https://evil.example.com/act-print-1.html');
      final html = CaseDossier.html(bundle, allSections);
      expect(html, isNot(contains('href="https://evil.example.com')));
      expect(html, contains('safe'));
    });

    test('a javascript: statute URL is never embedded as a link', () {
      final bundle = hostileBundle(statuteTitle: 'safe')
          .withStatuteUrl('javascript:alert(1)');
      final html = CaseDossier.html(bundle, allSections);
      expect(html, isNot(contains('href="javascript:')));
      expect(html, isNot(contains("href='javascript:")));
      expect(html, contains('safe'));
      expectNoActiveHtmlConstructs(html);
    });

    test('section toggles remove their blocks entirely', () {
      final html = CaseDossier.html(hostileBundle(), const {
        CaseExportSection.hearingHistory,
      });
      expect(html, contains('Hearing Timeline'));
      expect(html, isNot(contains('Fee Clearance')));
      expect(html, isNot(contains('Applicable Laws')));
      expect(html, isNot(contains('Advocate Handover')));
      expect(html, isNot(contains('Document Checklist')));
      expectNoActiveHtmlConstructs(html);
    });
  });

  group('caseDossier plain-text summary', () {
    test(
      'keeps Bangla conjuncts intact; plain text carries payloads as data',
      () {
        final text = CaseDossier.text(hostileBundle(), allSections);
        expect(text, contains('যুক্তাক্ষর'));
        expect(text, contains('৪২০'));
        expect(text, contains('নারী ও শিশু'));
        // A .txt is never parsed as markup: hostile input stays inert data.
        expect(text, contains('<script>alert(1)</script>'));
        expect(text, contains('ALL FEES PAID'));
        expect(text, contains('not a certified court'));
        expect(text, contains('নথিভুক্ত আদালত রেকর্ড নয়'));
      },
    );
  });

  group('filename sanitization', () {
    test('blocks path traversal and illegal characters', () {
      expect(
        CaseDossier.sanitizeExportFileName('../../etc/passwd'),
        isNot(contains('..')),
      );
      expect(
        CaseDossier.sanitizeExportFileName('a/b\\c:d*e?f"g<h>i|j'),
        matches(RegExp(r'^[^/\\:*?"<>|]+$')),
      );
      expect(CaseDossier.sanitizeExportFileName(''), 'case');
      expect(CaseDossier.sanitizeExportFileName('   '), 'case');
      expect(CaseDossier.sanitizeExportFileName('..'), 'case');
    });

    test('dossier filename is deterministic and traversal-safe', () {
      final bundle = hostileBundle(caseNumber: '../../../etc/passwd');
      final base = CaseDossier.dossierFileName(bundle);
      expect(base, isNot(contains('..')));
      expect(base, isNot(contains('/')));
      expect(base, isNot(contains('\\')));
      expect(base, startsWith('legallink_case_'));
      expect(base, endsWith('_20261225'));
      // The sheet appends the extension — final names match the spec.
      expect('$base.html', endsWith('.html'));
      expect('$base.txt', endsWith('.txt'));
    });
  });
}

// ---------------------------------------------------------------------------
// Test-only bundle mutator (entities are immutable by design).
// ---------------------------------------------------------------------------

extension on CaseExportBundle {
  CaseExportBundle withStatuteUrl(String url) => CaseExportBundle(
    caseId: caseId,
    caseNumber: caseNumber,
    caseNumberNormalized: caseNumberNormalized,
    caseType: caseType,
    state: state,
    district: district,
    court: court,
    description: description,
    advocateName: advocateName,
    hearings: hearings,
    documents: documents,
    invoicesSummary: invoicesSummary,
    statutes: [
      CaseExportStatute(actId: 1, title: 'safe', year: 2020, sourceUrl: url),
    ],
    generatedAt: generatedAt,
  );
}
