import 'package:riverpod/riverpod.dart';

import '../../triage/domain/entities/summary.dart';

typedef CaseRow = Map<String, dynamic>;
typedef PinStatus = ({int failures, DateTime? until});

final servicesProvider = Provider<CaseServices>(
  (ref) => throw StateError('Missing case services'),
);

abstract interface class CaseServices {
  Future<List<CaseRow>> notices(String id, bool advocate);
  Future<CaseRow> draft(String caseId, String notes, SummaryDraft draft);
  Future<PinStatus> pinStatus();
  Future<bool> publish(String id, String pin, String text);
  Future<List<CaseRow>> invoices(String id);
  Future<void> pay(CaseRow invoice, int amount, String method, String txn);
}

int paisa(Object? value) {
  final parts = value.toString().trim().split('.');
  if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(value.toString().trim())) {
    throw const FormatException('Invalid amount');
  }
  return int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
}

String money(int amount) =>
    '${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}';
int balance(CaseRow invoice) =>
    paisa(invoice['total_bdt']) - paisa(invoice['paid_bdt']);
CaseRow paymentUpdate(CaseRow invoice, int amount) {
  if (!['sent', 'partially_paid', 'overdue'].contains(invoice['state']) ||
      amount <= 0 ||
      amount > balance(invoice)) {
    throw const FormatException('Invalid payment');
  }
  return {
    'paid_bdt': money(paisa(invoice['paid_bdt']) + amount),
    'state': amount == balance(invoice) ? 'paid' : 'partially_paid',
  };
}

String redactNotes(String notes) => notes
    .replaceAll(RegExp(r'\+?(?:৮৮|88)?[0০][1১][0-9০-৯]{9}'), '[PHONE]')
    .replaceAll(RegExp(r'[0-9০-৯]{10,17}'), '[NID]');

class SavedOffline implements Exception {
  const SavedOffline();
}

class PaymentConflict implements Exception {}

class PaymentUnconfirmed implements Exception {}
