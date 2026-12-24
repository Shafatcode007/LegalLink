import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:legal_link/features/cases/data/repositories/case_services.dart';
import 'package:legal_link/features/cases/domain/case_services.dart';
import 'package:legal_link/features/cases/presentation/screens/billing.dart';

/// BB-F7-010 — Adversarial XSS Audit & Regression Suite for HtmlWidget Invoices.
///
/// Audit findings on `apps/legal_link/lib/features/cases/presentation/screens/billing.dart`:
/// - Single `HtmlWidget` call site in `lib/`: `billing.dart:217` (`HtmlWidget(invoiceHtml(current))`).
/// - All string fields interpolated into `invoiceHtml()` (`invoice_no`, `state`,
///   `due_date`, `invoice_items[*].description`) pass through `const HtmlEscape().convert(...)`
///   (`HtmlEscapeMode.unknown`, escaping `&`, `<`, `>`, `"`, `'`, `/`).
/// - All numeric fields (`amount_bdt`, `subtotal_bdt`, `vat_bdt`, `total_bdt`,
///   `paid_bdt`, `balance`) pass through `paisa()` (`^\d{1,10}(\.\d{1,2})?$`),
///   which throws `FormatException` on any non-numeric or HTML payload.
/// - Counterparty / payment fields (`advocate_name`, `client_name`, `txn_id`,
///   `payments`) are not interpolated into `invoiceHtml()` at all.
/// - `flutter_widget_from_html_core` renders a rich-HTML subset; HTML escaping
///   in `invoiceHtml()` is the primary defense-in-depth control.
void main() {
  const scriptPayload = '<script>alert(1)</script>';
  const imgOnerrorPayload = '<img src=x onerror=alert(1)>';
  const jsHrefPayload = '<a href="javascript:alert(1)">click</a>';
  const attrBreakoutPayload = '" onmouseover="alert(1)" data-x=\'1\'';

  CaseRow hostileInvoice({
    String invoiceNo = scriptPayload,
    String state = imgOnerrorPayload,
    String? dueDate = jsHrefPayload,
    List<Map<String, dynamic>>? items,
  }) => <String, dynamic>{
    'id': 'inv-xss-1',
    'case_id': 'case-xss-1',
    'invoice_no': invoiceNo,
    'state': state,
    'due_date': dueDate,
    'subtotal_bdt': '2000',
    'vat_bdt': '300',
    'total_bdt': '2300',
    'paid_bdt': '0',
    'advocate_name': '<script>alert("advocate")</script>',
    'client_name': '<img src=x onerror=alert("client")>',
    'txn_id': '<a href="javascript:alert(\'txn\')">txn</a>',
    'payments': [
      {
        'txn_id': jsHrefPayload,
        'method': imgOnerrorPayload,
        'dispute_note': scriptPayload,
      },
    ],
    'invoice_items':
        items ??
        [
          {'description': scriptPayload, 'amount_bdt': '500'},
          {'description': imgOnerrorPayload, 'amount_bdt': '700'},
          {'description': jsHrefPayload, 'amount_bdt': '800'},
        ],
  };

  void expectNoActiveHtmlConstructs(String html) {
    expect(
      RegExp(
        r'<(?:script|img|a\b|iframe|svg|object|embed)',
        caseSensitive: false,
      ).hasMatch(html),
      isFalse,
      reason: 'Active hostile HTML tag survived escaping in: $html',
    );
    expect(
      RegExp(r'<[^>]*\bon\w+\s*=', caseSensitive: false).hasMatch(html),
      isFalse,
      reason: 'Inline event handler attribute survived escaping in: $html',
    );
    expect(
      RegExp(
        r'href\s*=\s*["\x27]?\s*javascript:',
        caseSensitive: false,
      ).hasMatch(html),
      isFalse,
      reason: 'Active javascript: href survived escaping in: $html',
    );
  }

  List<InlineSpan> collectSpans(InlineSpan root) {
    final out = <InlineSpan>[root];
    if (root is TextSpan && root.children != null) {
      for (final child in root.children!) {
        out.addAll(collectSpans(child));
      }
    }
    return out;
  }

  group('BB-F7-010: invoiceHtml() unit XSS escaping audit', () {
    test(
      'escapes <script>, <img onerror>, and javascript: href in line items',
      () {
        final html = invoiceHtml(
          hostileInvoice(
            invoiceNo: 'INV-2026-XSS',
            state: 'sent',
            dueDate: '2026-12-31',
          ),
        );

        expectNoActiveHtmlConstructs(html);
        expect(html, contains('&lt;script&gt;alert(1)&lt;&#47;script&gt;'));
        expect(html, contains('&lt;img src=x onerror=alert(1)&gt;'));
        expect(
          html,
          contains(
            '&lt;a href=&quot;javascript:alert(1)&quot;&gt;click&lt;&#47;a&gt;',
          ),
        );
      },
    );

    test(
      'escapes hostile payloads in invoice_no, state, due_date, and Bangla mix',
      () {
        final html = invoiceHtml(
          hostileInvoice(
            invoiceNo: 'INV $scriptPayload',
            state: 'sent $imgOnerrorPayload',
            dueDate: '2026-12-31 $jsHrefPayload',
            items: [
              {
                'description': 'শুনানি ফি $attrBreakoutPayload & <script>',
                'amount_bdt': '2000',
              },
            ],
          ),
        );

        expectNoActiveHtmlConstructs(html);
        expect(html, contains('&quot; onmouseover=&quot;alert(1)&quot;'));
        expect(html, contains('&#39;1&#39;'));
        expect(html, contains('&amp; &lt;script&gt;'));
      },
    );

    test(
      'does not interpolate unrendered advocate/client/txn_id/payments fields',
      () {
        final html = invoiceHtml(
          hostileInvoice(
            invoiceNo: 'INV-CLEAN-001',
            state: 'sent',
            dueDate: null,
            items: [
              {'description': 'শুনানি ফি', 'amount_bdt': '2000'},
            ],
          ),
        );

        expectNoActiveHtmlConstructs(html);
        expect(html, isNot(contains('advocate')));
        expect(html, isNot(contains('client')));
        expect(html, isNot(contains('txn')));
        expect(html, isNot(contains('alert(')));
        expect(html, contains('—'));
      },
    );

    test(
      'rejects hostile HTML payloads injected into numeric amount fields',
      () {
        for (final field in [
          'subtotal_bdt',
          'vat_bdt',
          'total_bdt',
          'paid_bdt',
        ]) {
          final bad = hostileInvoice(
            invoiceNo: 'INV-1',
            state: 'sent',
            dueDate: '2026-12-31',
            items: [
              {'description': 'ok', 'amount_bdt': '2000'},
            ],
          )..[field] = scriptPayload;
          expect(
            () => invoiceHtml(bad),
            throwsFormatException,
            reason: '$field must reject hostile non-numeric input',
          );
        }

        final badItem = hostileInvoice(
          invoiceNo: 'INV-1',
          state: 'sent',
          dueDate: '2026-12-31',
          items: [
            {'description': 'ok', 'amount_bdt': '2000$imgOnerrorPayload'},
          ],
        );
        expect(() => invoiceHtml(badItem), throwsFormatException);
      },
    );
  });

  group('BB-F7-010: InvoiceScreen HtmlWidget adversarial rendering', () {
    testWidgets(
      'renders hostile payloads as literal text with zero active script, img, or javascript: nodes',
      (tester) async {
        final bill = hostileInvoice();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [servicesProvider.overrideWithValue(DemoServices())],
            child: MaterialApp(home: InvoiceScreen(bill, false)),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final htmlFinder = find.byType(HtmlWidget);
        expect(htmlFinder, findsOneWidget);

        // 1. Verify raw HTML handed to HtmlWidget has zero unescaped tags/handlers.
        final htmlWidget = tester.widget<HtmlWidget>(htmlFinder);
        expectNoActiveHtmlConstructs(htmlWidget.html);

        // 2. Verify zero Image widgets were spawned from <img onerror=...>.
        expect(
          find.descendant(of: htmlFinder, matching: find.byType(Image)),
          findsNothing,
        );

        // 3. Walk rendered RichText spans: confirm literal text and zero link recognizers.
        final richTexts = tester.widgetList<RichText>(
          find.descendant(of: htmlFinder, matching: find.byType(RichText)),
        );
        final allText = StringBuffer();
        final recognizers = <GestureRecognizer>[];
        for (final rt in richTexts) {
          allText.writeln(rt.text.toPlainText());
          for (final span in collectSpans(rt.text)) {
            if (span is TextSpan && span.recognizer != null) {
              recognizers.add(span.recognizer!);
            }
          }
        }
        final rendered = allText.toString();
        expect(rendered, contains(scriptPayload));
        expect(rendered, contains(imgOnerrorPayload));
        expect(rendered, contains(jsHrefPayload));
        expect(
          recognizers,
          isEmpty,
          reason: 'Escaped <a href="javascript:..."> must not produce interactive GestureRecognizers',
        );
      },
    );

    testWidgets(
      'Bills list renders hostile invoice_no and state as inert Text',
      (tester) async {
        final repo = _HostileBillsServices(hostileInvoice());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [servicesProvider.overrideWithValue(repo)],
            child: const MaterialApp(home: Bills('case-xss-1', false)),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text(scriptPayload), findsOneWidget);
        expect(find.textContaining(imgOnerrorPayload), findsOneWidget);
        expect(find.byType(HtmlWidget), findsNothing);
      },
    );
  });
}

class _HostileBillsServices extends DemoServices {
  _HostileBillsServices(this._bill);
  final CaseRow _bill;

  @override
  Future<List<CaseRow>> invoices(String id) async => [_bill];
}
