/// Pure Dart domain entities for Case Detail & Hearing Timeline (Sprint 4 S4-1..S4-5).
///
/// Mirrors `cases` and `hearings` tables (`docs/database_schema.md` §2.4 & §2.6).
enum CaseLifecycleState {
  created('created'),
  active('active'),
  closed('closed'),
  archived('archived');

  const CaseLifecycleState(this.wireValue);

  final String wireValue;

  static CaseLifecycleState fromWire(String? raw) {
    for (final value in CaseLifecycleState.values) {
      if (value.wireValue == raw) return value;
    }
    return CaseLifecycleState.active;
  }
}

enum HearingDisplayState { completed, adjourned, upcoming, draft }

class HearingEntry {
  const HearingEntry({
    required this.id,
    required this.caseId,
    required this.hearingDate,
    required this.enteredBy,
    this.court,
    this.outcomeNotes,
    this.nextHearingDate,
    this.version = 1,
    this.supersedesId,
    this.isAmended = false,
    this.publishedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String caseId;
  final DateTime hearingDate;
  final String? court;
  final String? outcomeNotes;
  final DateTime? nextHearingDate;
  final String enteredBy;
  final int version;
  final String? supersedesId;
  final bool isAmended;
  final DateTime? publishedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isPublished => publishedAt != null;

  HearingDisplayState displayState(DateTime now) {
    if (!isPublished) return HearingDisplayState.draft;
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(hearingDate.year, hearingDate.month, hearingDate.day);
    if (date.isAfter(today)) return HearingDisplayState.upcoming;
    if (nextHearingDate != null && nextHearingDate!.isAfter(date)) {
      return HearingDisplayState.adjourned;
    }
    return HearingDisplayState.completed;
  }

  HearingEntry copyWith({
    String? id,
    String? caseId,
    DateTime? hearingDate,
    String? court,
    String? outcomeNotes,
    DateTime? nextHearingDate,
    String? enteredBy,
    int? version,
    String? supersedesId,
    bool? isAmended,
    DateTime? publishedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return HearingEntry(
      id: id ?? this.id,
      caseId: caseId ?? this.caseId,
      hearingDate: hearingDate ?? this.hearingDate,
      court: court ?? this.court,
      outcomeNotes: outcomeNotes ?? this.outcomeNotes,
      nextHearingDate: nextHearingDate ?? this.nextHearingDate,
      enteredBy: enteredBy ?? this.enteredBy,
      version: version ?? this.version,
      supersedesId: supersedesId ?? this.supersedesId,
      isAmended: isAmended ?? this.isAmended,
      publishedAt: publishedAt ?? this.publishedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class CaseDetail {
  const CaseDetail({
    required this.id,
    required this.clientId,
    required this.caseType,
    this.caseNumber,
    this.advocateId,
    this.advocateName,
    this.advocateVerified = false,
    this.court,
    this.district,
    this.state = CaseLifecycleState.active,
    this.hearings = const [],
    this.updatedAt,
  });

  final String id;
  final String? caseNumber;
  final String clientId;
  final String? advocateId;
  final String? advocateName;
  final bool advocateVerified;
  final String caseType;
  final String? court;
  final String? district;
  final CaseLifecycleState state;
  final List<HearingEntry> hearings;
  final DateTime? updatedAt;

  String get displayTitle =>
      (caseNumber != null && caseNumber!.isNotEmpty) ? caseNumber! : id;

  CaseDetail copyWith({
    String? caseNumber,
    String? advocateId,
    String? advocateName,
    bool? advocateVerified,
    String? caseType,
    String? court,
    String? district,
    CaseLifecycleState? state,
    List<HearingEntry>? hearings,
    DateTime? updatedAt,
    bool clearAdvocate = false,
  }) {
    return CaseDetail(
      id: id,
      clientId: clientId,
      caseNumber: caseNumber ?? this.caseNumber,
      advocateId: clearAdvocate ? null : (advocateId ?? this.advocateId),
      advocateName: clearAdvocate ? null : (advocateName ?? this.advocateName),
      advocateVerified: clearAdvocate
          ? false
          : (advocateVerified ?? this.advocateVerified),
      caseType: caseType ?? this.caseType,
      court: court ?? this.court,
      district: district ?? this.district,
      state: state ?? this.state,
      hearings: hearings ?? this.hearings,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class CaseDetailResult {
  const CaseDetailResult({
    required this.caseDetail,
    required this.fromCache,
    this.cachedAt,
  });

  final CaseDetail caseDetail;
  final bool fromCache;
  final DateTime? cachedAt;
}
