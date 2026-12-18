import 'package:riverpod/riverpod.dart';

abstract interface class NoticeAlerts {
  Stream<String> get changes;
  bool get available;
  Future<bool> enable();
}

final noticeAlertsProvider = Provider<NoticeAlerts?>((ref) => null);
