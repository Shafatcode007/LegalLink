import 'package:legal_link/features/advocate_discovery/domain/entities/advocate_request.dart';

/// Wire DTO for flat `list_advocate_incoming_requests` rows
/// (snake_case matching Postgres exactly — TRD §6.1). Only the safe preview
/// projection columns exist here; there is deliberately no phone/email/NID
/// field to map.
class IncomingRequestDto {
  const IncomingRequestDto({
    required this.id,
    required this.caseId,
    required this.clientId,
    required this.advocateId,
    this.caseNumber,
    this.caseType = '',
    this.district,
    this.court,
    this.caseDescription,
    this.clientName,
    this.message,
    this.status = 'pending',
    this.rejectionReason,
    this.createdAt,
    this.respondedAt,
    this.updatedAt,
  });

  final String id;
  final String caseId;
  final String clientId;
  final String advocateId;
  final String? caseNumber;
  final String caseType;
  final String? district;
  final String? court;
  final String? caseDescription;
  final String? clientName;
  final String? message;
  final String status;
  final String? rejectionReason;
  final DateTime? createdAt;
  final DateTime? respondedAt;
  final DateTime? updatedAt;

  factory IncomingRequestDto.fromJson(Map<String, dynamic> json) {
    return IncomingRequestDto(
      id: json['id'] as String,
      caseId: json['case_id'] as String,
      clientId: json['client_id'] as String,
      advocateId: json['advocate_id'] as String,
      caseNumber: json['case_number'] as String?,
      caseType: (json['case_type'] as String?) ?? '',
      district: json['district'] as String?,
      court: json['court'] as String?,
      caseDescription: json['case_description'] as String?,
      clientName: json['client_name'] as String?,
      message: json['message'] as String?,
      status: (json['status'] as String?) ?? 'pending',
      rejectionReason: json['rejection_reason'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      respondedAt: DateTime.tryParse(json['responded_at'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
    );
  }

  AdvocateRequest toEntity() => AdvocateRequest(
    id: id,
    caseId: caseId,
    clientId: clientId,
    advocateId: advocateId,
    message: message,
    status: AdvocateRequestStatus.fromWire(status),
    rejectionReason: rejectionReason,
    respondedAt: respondedAt,
    createdAt: createdAt,
    caseNumber: caseNumber,
    caseType: caseType,
    caseDistrict: district,
    caseCourt: court,
    clientName: clientName,
    caseDescription: caseDescription,
    updatedAt: updatedAt,
  );
}
