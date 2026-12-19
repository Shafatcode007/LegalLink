import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

import '../../domain/case_services.dart';

String invoiceHtml(CaseRow bill) {
  String escape(Object? value) => const HtmlEscape().convert(value.toString());
  String line(Object? label, Object? amount) =>
      '<p>${escape(label)} · ৳${money(paisa(amount))}</p>';
  return '<h2>${escape(bill["invoice_no"])}</h2><p>${escape(bill["state"])}</p>'
      '<p>পরিশোধের তারিখ · ${escape(bill["due_date"] ?? "—")}</p><hr>'
      '${[for (final item in bill["invoice_items"]) line(item["description"], item["amount_bdt"])].join()}'
      '<hr>${line("উপমোট", bill["subtotal_bdt"])}${line("ভ্যাট", bill["vat_bdt"])}'
      '${line("মোট", bill["total_bdt"])}${line("পরিশোধিত", bill["paid_bdt"])}'
      '<h3>বাকি · ৳${money(balance(bill))}</h3>';
}

class Bills extends ConsumerStatefulWidget {
  const Bills(this.id, this.advocate, {super.key});
  final String id;
  final bool advocate;
  @override
  ConsumerState<Bills> createState() => _BillsState();
}

class _BillsState extends ConsumerState<Bills> {
  Future<List<CaseRow>> fetch() =>
      ref.read(servicesProvider).invoices(widget.id);
  late Future<List<CaseRow>> bills = fetch();
  void refresh() => setState(() {
    bills = fetch();
  });
  Future<void> open(CaseRow bill) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => InvoiceScreen(bill, widget.advocate)),
    );
    if (mounted) {
      refresh();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('বিল ও পরিশোধ'),
      actions: [
        IconButton(
          tooltip: 'রিফ্রেশ',
          onPressed: refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<List<CaseRow>>(
      future: bills,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: refresh,
              child: const Text('আবার চেষ্টা করুন'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.requireData.isEmpty) {
          return const Center(child: Text('কোনো বিল নেই।'));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final b in snapshot.requireData)
              Card(
                child: ListTile(
                  title: Text(b['invoice_no']),
                  subtitle: Text('${b["state"]} · বাকি ৳${money(balance(b))}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => open(b),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class InvoiceScreen extends ConsumerStatefulWidget {
  const InvoiceScreen(this.bill, this.advocate, {super.key});
  final CaseRow bill;
  final bool advocate;
  @override
  ConsumerState<InvoiceScreen> createState() => _InvoiceState();
}

class _InvoiceState extends ConsumerState<InvoiceScreen> {
  late CaseRow current = widget.bill;
  final amount = TextEditingController();
  final txn = TextEditingController();
  String method = 'cash';
  String error = '';
  bool busy = false;
  bool uncertain = false;
  @override
  void dispose() {
    amount.dispose();
    txn.dispose();
    super.dispose();
  }

  Future<CaseRow> reloadBill() async {
    final bills = await ref.read(servicesProvider).invoices(current['case_id']);
    return bills.singleWhere((b) => b['id'] == current['id']);
  }

  Future<void> resolveConflict() async {
    error = 'বিল পরিবর্তিত হয়েছে। আবার খুলুন।';
    try {
      final fresh = await reloadBill();
      if (!mounted) {
        return;
      }
      final keep = await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        builder: (context) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'আগের বকেয়া ৳${money(balance(current))} · আপনার এন্ট্রি ৳${amount.text}',
              ),
              Text(
                'বর্তমান বকেয়া ৳${money(balance(fresh))} · ${fresh["state"]}',
              ),
              if (balance(fresh) > 0 && fresh['state'] != 'void')
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('আমারটি রাখুন · Keep mine'),
                ),
              OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('সার্ভারেরটি নিন · Use theirs'),
              ),
            ],
          ),
        ),
      );
      if (!mounted || keep == null) {
        return;
      }
      current = fresh;
      if (!keep) {
        amount.clear();
        txn.clear();
      }
      error = keep ? 'অঙ্ক যাচাই করে পুনরায় নিশ্চিত করুন।' : '';
    } catch (_) {
      return;
    }
  }

  Future<void> record() async {
    if (busy || uncertain) {
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final value = paisa(amount.text);
      paymentUpdate(current, value);
      await ref
          .read(servicesProvider)
          .pay(current, value, method, txn.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('পরিশোধ নথিভুক্ত হয়েছে।')),
        );
        Navigator.pop(context);
      }
    } on FormatException {
      error = 'বকেয়ার মধ্যে সঠিক অঙ্ক দিন।';
    } on SavedOffline {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('সিঙ্ক বাকি। পুনরায় পরিশোধ করবেন না।')),
        );
        Navigator.pop(context);
      }
    } on PaymentConflict {
      await resolveConflict();
    } on PaymentUnconfirmed {
      uncertain = true;
      error = 'পরিশোধ হয়ে থাকতে পারে। পুনরায় জমা দেবেন না। হিসাব যাচাই করুন।';
    } catch (_) {
      error = 'বিল আবার খুলে যাচাই করুন।';
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('বিলের বিবরণ')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: HtmlWidget(invoiceHtml(current)),
              ),
            ),
            if (widget.advocate &&
                [
                  'sent',
                  'partially_paid',
                  'overdue',
                ].contains(current['state'])) ...[
              ...paymentFields(),
            ],
          ],
        ),
      ),
    ),
  );
  List<Widget> paymentFields() => [
    TextField(
      controller: amount,
      enabled: !busy && !uncertain,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(labelText: 'পরিশোধের পরিমাণ (৳)'),
    ),
    DropdownButtonFormField<String>(
      initialValue: method,
      items: [
        for (final m in ['cash', 'bkash', 'nagad', 'bank'])
          DropdownMenuItem(value: m, child: Text(m)),
      ],
      onChanged: busy || uncertain ? null : (m) => setState(() => method = m!),
    ),
    TextField(
      controller: txn,
      enabled: !busy && !uncertain,
      decoration: const InputDecoration(labelText: 'লেনদেন নম্বর (ঐচ্ছিক)'),
    ),
    if (error.isNotEmpty) Text(error),
    FilledButton(
      onPressed: busy || uncertain ? null : record,
      child: const Text('পরিশোধ নথিভুক্ত করুন'),
    ),
  ];
}
