import '../../domain/entities/client_case.dart';

/// Wire DTO for `cases` rows in the client directory workflow.
class ClientCaseDto {
  const ClientCaseDto({
    required this.id,
    required this.caseType,
    this.caseNumber,
    this.district,
    this.court,
    this.state = 'created',
  });

  final String id;
  final String caseType;
  final String? caseNumber;
  final String? district;
  final String? court;
  final String state;

  factory ClientCaseDto.fromJson(Map<String, dynamic> json) {
    return ClientCaseDto(
      id: json['id'] as String,
      caseType: (json['case_type'] as String?) ?? '',
      caseNumber: json['case_number'] as String?,
      district: json['district'] as String?,
      court: json['court'] as String?,
      state: (json['state'] as String?) ?? 'created',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'case_number': caseNumber,
    'case_type': caseType,
    'district': district,
    'court': court,
    'state': state,
  };

  ClientCaseBrief toEntity({int pendingRequestCount = 0}) => ClientCaseBrief(
    id: id,
    caseType: caseType,
    caseNumber: caseNumber,
    district: district,
    court: court,
    state: state,
    pendingRequestCount: pendingRequestCount,
  );
}
