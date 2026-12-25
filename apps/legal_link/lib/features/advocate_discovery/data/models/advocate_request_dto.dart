import '../../domain/entities/advocate_request.dart';

/// Wire DTO for `public.advocate_requests` rows with the embedded `cases`
/// projection (case_number/case_type/district/court) used by the request
/// status strip and pre-filtered re-requests.
class AdvocateRequestDto {
  const AdvocateRequestDto({
    required this.id,
    required this.caseId,
    required this.clientId,
    required this.advocateId,
    this.advocateName,
    this.message,
    this.status = 'pending',
    this.rejectionReason,
    this.respondedAt,
    this.createdAt,
    this.caseNumber,
    this.caseType,
    this.caseDistrict,
    this.caseCourt,
  });

  final String id;
  final String caseId;
  final String clientId;
  final String advocateId;
  final String? advocateName;
  final String? message;
  final String status;
  final String? rejectionReason;
  final DateTime? respondedAt;
  final DateTime? createdAt;
  final String? caseNumber;
  final String? caseType;
  final String? caseDistrict;
  final String? caseCourt;

  factory AdvocateRequestDto.fromJson(Map<String, dynamic> json) {
    final embedded = json['cases'];
    final caseRow = embedded is Map
        ? Map<String, dynamic>.from(embedded)
        : const <String, dynamic>{};
    return AdvocateRequestDto(
      id: json['id'] as String,
      caseId: json['case_id'] as String,
      clientId: json['client_id'] as String,
      advocateId: json['advocate_id'] as String,
      advocateName: json['advocate_name'] as String?,
      message: json['message'] as String?,
      status: (json['status'] as String?) ?? 'pending',
      rejectionReason: json['rejection_reason'] as String?,
      respondedAt: DateTime.tryParse(json['responded_at'] as String? ?? ''),
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      caseNumber: caseRow['case_number'] as String?,
      caseType: caseRow['case_type'] as String?,
      caseDistrict: caseRow['district'] as String?,
      caseCourt: caseRow['court'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'case_id': caseId,
    'client_id': clientId,
    'advocate_id': advocateId,
    if (advocateName != null) 'advocate_name': advocateName,
    'message': message,
    'status': status,
    'rejection_reason': rejectionReason,
    'responded_at': respondedAt?.toIso8601String(),
    'created_at': createdAt?.toIso8601String(),
    'cases': {
      'case_number': caseNumber,
      'case_type': caseType,
      'district': caseDistrict,
      'court': caseCourt,
    },
  };

  AdvocateRequest toEntity() => AdvocateRequest(
    id: id,
    caseId: caseId,
    clientId: clientId,
    advocateId: advocateId,
    advocateName: advocateName,
    message: message,
    status: AdvocateRequestStatus.fromWire(status),
    rejectionReason: rejectionReason,
    respondedAt: respondedAt,
    createdAt: createdAt,
    caseNumber: caseNumber,
    caseType: caseType,
    caseDistrict: caseDistrict,
    caseCourt: caseCourt,
  );
}
