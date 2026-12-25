/// Direct advocate request lifecycle entity + status enum.
/// Mirrors `public.advocate_requests` (migration 20261225000002).
enum AdvocateRequestStatus {
  pending('pending'),
  accepted('accepted'),
  rejected('rejected'),
  cancelled('cancelled'),
  expired('expired');

  const AdvocateRequestStatus(this.wireValue);

  final String wireValue;

  static AdvocateRequestStatus fromWire(String? raw) {
    for (final value in AdvocateRequestStatus.values) {
      if (value.wireValue == raw) return value;
    }
    return AdvocateRequestStatus.pending;
  }
}

class AdvocateRequest {
  const AdvocateRequest({
    required this.id,
    required this.caseId,
    required this.clientId,
    required this.advocateId,
    this.advocateName,
    this.message,
    this.status = AdvocateRequestStatus.pending,
    this.rejectionReason,
    this.respondedAt,
    this.createdAt,
    this.caseNumber,
    this.caseType,
    this.caseDistrict,
    this.caseCourt,
    this.clientName,
    this.caseDescription,
    this.updatedAt,
  });

  final String id;
  final String caseId;
  final String clientId;
  final String advocateId;
  final String? advocateName;
  final String? message;
  final AdvocateRequestStatus status;
  final String? rejectionReason;
  final DateTime? respondedAt;
  final DateTime? createdAt;

  /// Embedded from the `cases` row (client is always the case owner, so
  /// `cases_read` admits it — TRD §6.3 select embedding). On the advocate
  /// side these arrive from `list_advocate_incoming_requests` instead.
  final String? caseNumber;
  final String? caseType;
  final String? caseDistrict;
  final String? caseCourt;

  /// Advocate-side preview projection (safe columns only — never phone,
  /// email, NID or documents). Null while the row predates the preview RPC
  /// or after lost-race redaction.
  final String? clientName;
  final String? caseDescription;
  final DateTime? updatedAt;

  bool get isPending => status == AdvocateRequestStatus.pending;
  bool get isAccepted => status == AdvocateRequestStatus.accepted;
  bool get isRejected => status == AdvocateRequestStatus.rejected;
  bool get isCancelled => status == AdvocateRequestStatus.cancelled;

  /// The case can be re-requested to another advocate after these states.
  bool get allowsReRequest =>
      isRejected || isCancelled || status == AdvocateRequestStatus.expired;

  /// Pre-filter for the Find Specialist / Choose Another navigation.
  String get reRequestQuery {
    final params = <String, String>{
      if (caseType != null && caseType!.isNotEmpty) 'type': caseType!,
      if (caseDistrict != null && caseDistrict!.isNotEmpty)
        'district': caseDistrict!,
      if (caseCourt != null && caseCourt!.isNotEmpty) 'court': caseCourt!,
    };
    if (params.isEmpty) return '';
    final uri = Uri(queryParameters: params);
    return uri.hasQuery ? uri.query : '';
  }

  AdvocateRequest copyWith({
    String? advocateName,
    String? message,
    AdvocateRequestStatus? status,
    String? rejectionReason,
    DateTime? respondedAt,
    DateTime? createdAt,
    String? caseNumber,
    String? caseType,
    String? caseDistrict,
    String? caseCourt,
    String? clientName,
    String? caseDescription,
    DateTime? updatedAt,
  }) {
    return AdvocateRequest(
      id: id,
      caseId: caseId,
      clientId: clientId,
      advocateId: advocateId,
      advocateName: advocateName ?? this.advocateName,
      message: message ?? this.message,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      respondedAt: respondedAt ?? this.respondedAt,
      createdAt: createdAt ?? this.createdAt,
      caseNumber: caseNumber ?? this.caseNumber,
      caseType: caseType ?? this.caseType,
      caseDistrict: caseDistrict ?? this.caseDistrict,
      caseCourt: caseCourt ?? this.caseCourt,
      clientName: clientName ?? this.clientName,
      caseDescription: caseDescription ?? this.caseDescription,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
