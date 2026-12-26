import 'package:riverpod/riverpod.dart';

class CaseConversation {
  const CaseConversation({
    required this.caseId,
    required this.clientId,
    required this.advocateId,
    required this.viewerId,
    required this.caseNumber,
    required this.canSend,
  });

  final String caseId, clientId, advocateId, viewerId;
  final String? caseNumber;
  final bool canSend;

  bool matches(CaseConversation other) =>
      caseId == other.caseId &&
      clientId == other.clientId &&
      advocateId == other.advocateId &&
      viewerId == other.viewerId;
}

class CaseMessage {
  const CaseMessage({
    required this.id,
    required this.senderId,
    required this.body,
    required this.createdAt,
  });

  final int id;
  final String senderId, body;
  final DateTime createdAt;
}

abstract interface class CaseMessagesRepository {
  static const pageSize = 40;
  static const maxMessageLength = 2000;

  Future<CaseConversation?> open(String caseId);
  Future<List<CaseMessage>> list(CaseConversation thread, {int? beforeId});
  Future<void> send(CaseConversation thread, String requestId, String body);
}

final caseMessagesRepositoryProvider = Provider<CaseMessagesRepository?>(
  (_) => null,
);
