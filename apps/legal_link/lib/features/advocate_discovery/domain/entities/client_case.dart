/// Client case entities for the Find Advocate workflow.
/// [ClientCaseDraft] feeds `create_client_case`; [ClientCaseBrief] renders
/// the unassigned-case picker and the home request-status strip.
class ClientCaseDraft {
  const ClientCaseDraft({
    required this.caseType,
    this.caseNumber,
    this.district,
    this.court,
    this.description,
  });

  final String caseType;
  final String? caseNumber;
  final String? district;
  final String? court;
  final String? description;

  static const allowedCaseTypes = [
    'bail',
    'criminal',
    'family',
    'property',
    'labor',
    'women_child',
  ];

  static const maxCaseNumberLength = 80;
  static const maxDescriptionLength = 2000;
  static const maxMessageLength = 1000;

  /// Client-side BVA validation mirroring the RPC guards. Returns the
  /// first failing rule code, or null when the draft is submittable.
  String? validationError() {
    if (!allowedCaseTypes.contains(caseType)) return 'invalid_case_type';
    final number = (caseNumber ?? '').trim();
    if (number.isNotEmpty && number.length > maxCaseNumberLength) {
      return 'case_number_too_long';
    }
    final description = (this.description ?? '').trim();
    if (description.isNotEmpty && description.length > maxDescriptionLength) {
      return 'description_too_long';
    }
    return null;
  }

  Map<String, dynamic> toRpcParams() => {
    'p_case_type': caseType,
    'p_case_number': (caseNumber ?? '').trim().isEmpty
        ? null
        : (caseNumber ?? '').trim(),
    'p_district': district,
    'p_court': court,
    'p_description': description,
  };
}

class ClientCaseBrief {
  const ClientCaseBrief({
    required this.id,
    required this.caseType,
    this.caseNumber,
    this.district,
    this.court,
    this.state = 'created',
    this.pendingRequestCount = 0,
  });

  final String id;
  final String caseType;
  final String? caseNumber;
  final String? district;
  final String? court;
  final String state;
  final int pendingRequestCount;

  bool get isUnassigned => state != 'closed' && state != 'archived';

  String get displayTitle {
    final number = (caseNumber ?? '').trim();
    return number.isNotEmpty ? number : caseType;
  }

  ClientCaseBrief copyWith({int? pendingRequestCount}) => ClientCaseBrief(
    id: id,
    caseType: caseType,
    caseNumber: caseNumber,
    district: district,
    court: court,
    state: state,
    pendingRequestCount: pendingRequestCount ?? this.pendingRequestCount,
  );
}
