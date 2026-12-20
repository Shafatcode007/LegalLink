import '../../domain/entities/checklist_item.dart';

/// Maps `checklist_items` rows (`snake_case`) to [ChecklistItem] (TRD §6.1).
abstract final class ChecklistItemDto {
  static ChecklistItem fromJson(Map<String, dynamic> json) {
    return ChecklistItem(
      id: json['id'] as String,
      caseId: json['case_id'] as String,
      templateId: json['template_id'] as String?,
      itemNameBn: json['item_name_bn'] as String,
      itemNameEn: json['item_name_en'] as String?,
      importance: ChecklistImportance.fromWire(json['importance'] as String?),
      status: ChecklistItemState.fromWire(json['status'] as String?),
      aiReasonBn: json['ai_reason_bn'] as String?,
      approvedBy: json['approved_by'] as String?,
      approvedAt: _parseDate(json['approved_at']),
      rejectReason: json['reject_reason'] as String?,
      createdAt: _parseDate(json['created_at']),
      updatedAt: _parseDate(json['updated_at']),
    );
  }

  static Map<String, dynamic> toJson(ChecklistItem item) {
    return {
      'id': item.id,
      'case_id': item.caseId,
      if (item.templateId != null) 'template_id': item.templateId,
      'item_name_bn': item.itemNameBn,
      'importance': item.importance.wireValue,
      'status': item.status.wireValue,
      if (item.aiReasonBn != null) 'ai_reason_bn': item.aiReasonBn,
      if (item.approvedBy != null) 'approved_by': item.approvedBy,
      if (item.approvedAt != null)
        'approved_at': item.approvedAt!.toUtc().toIso8601String(),
      if (item.rejectReason != null) 'reject_reason': item.rejectReason,
    };
  }

  static DateTime? _parseDate(Object? value) {
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
