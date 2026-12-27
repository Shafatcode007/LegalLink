import 'package:riverpod/riverpod.dart';

class NoticeAudienceChanged implements Exception {
  const NoticeAudienceChanged();
}

enum NoticeAudience { individual, clients, advocates }

class DirectoryMember {
  const DirectoryMember(this.id, this.name, this.verification);
  final String id, name;
  final String? verification;
}

class AdvocateContact {
  const AdvocateContact({this.phone, this.email});

  final String? phone;
  final String? email;
}

typedef DirectoryProfile = ({
  String? phone,
  String? email,
  String language,
  DateTime createdAt,
  bool deactivated,
});

enum AdminCaseState { created, active, closed, archived }

typedef AdminCase = ({
  String id,
  String? number,
  String type,
  String? court,
  AdminCaseState state,
  DateTime updatedAt,
  DateTime? nextHearing,
  String? client,
  String? advocate,
  bool assigned,
});

class WorkspaceNotice {
  const WorkspaceNotice(
    this.title,
    this.body,
    this.audience,
    this.createdAt,
    this.recipientCount,
  );
  final String title, body;
  final NoticeAudience audience;
  final DateTime createdAt;
  final int recipientCount;
}

class NoticeDraft {
  const NoticeDraft(
    this.id,
    this.audience,
    this.recipientId,
    this.title,
    this.body,
    this.expectedCount,
  );
  final String id, title, body;
  final NoticeAudience audience;
  final String? recipientId;
  final int expectedCount;
}

abstract interface class AdminWorkspace {
  static const pageSize = 25;
  Future<List<DirectoryMember>> directory({
    required bool advocates,
    required String search,
    required String? verification,
    required int page,
  });
  Future<List<AdminCase>> cases(int page);
  Future<void> archiveCase(String id);
  Future<void> deactivateAccount(String id);
  Future<DirectoryProfile?> directoryProfile(String profileId);
  Future<AdvocateContact?> advocateContact(String advocateId);
  Future<int> pendingCount();
  Future<int> audienceCount(NoticeAudience audience);
  Future<int> send(NoticeDraft draft);
  Future<List<WorkspaceNotice>> notices({
    required bool sent,
    required int page,
  });
}

final adminWorkspaceProvider = Provider<AdminWorkspace?>((ref) => null);

final adminPendingCountProvider = FutureProvider.autoDispose<int?>(
  (ref) async => ref.watch(adminWorkspaceProvider)?.pendingCount(),
  retry: (_, _) => null,
);
