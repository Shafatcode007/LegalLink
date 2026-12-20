/// Pure Dart domain entities for Case Document Checklist (Sprint 3 B1 & B2).
///
/// Mirrors the `checklist_state` enum and `checklist_items` schema
/// (`db/migrations/20261001000008_008_checklists.sql`).
enum ChecklistItemState {
  suggestedPendingAdvocate('suggested_pending_advocate'),
  approved('approved'),
  rejected('rejected'),
  uploaded('uploaded'),
  needsReview('needs_review');

  const ChecklistItemState(this.wireValue);

  final String wireValue;

  bool get isSuggested => this == ChecklistItemState.suggestedPendingAdvocate;
  bool get isApproved => this == ChecklistItemState.approved;

  /// Enforces the HITL checklist state machine (`suggested_pending_advocate -> approved`).
  bool canTransitionTo(ChecklistItemState next) {
    if (this == next) return true;
    switch (this) {
      case ChecklistItemState.suggestedPendingAdvocate:
        return next == ChecklistItemState.approved ||
            next == ChecklistItemState.rejected;
      case ChecklistItemState.approved:
        return next == ChecklistItemState.uploaded ||
            next == ChecklistItemState.needsReview;
      case ChecklistItemState.uploaded:
        return next == ChecklistItemState.approved ||
            next == ChecklistItemState.rejected ||
            next == ChecklistItemState.needsReview;
      case ChecklistItemState.needsReview:
        return next == ChecklistItemState.approved ||
            next == ChecklistItemState.rejected;
      case ChecklistItemState.rejected:
        return next == ChecklistItemState.suggestedPendingAdvocate ||
            next == ChecklistItemState.approved;
    }
  }

  static ChecklistItemState fromWire(String? raw) {
    for (final value in ChecklistItemState.values) {
      if (value.wireValue == raw) return value;
    }
    return ChecklistItemState.suggestedPendingAdvocate;
  }
}

enum ChecklistImportance {
  high('high'),
  medium('medium'),
  low('low');

  const ChecklistImportance(this.wireValue);

  final String wireValue;

  static ChecklistImportance fromWire(String? raw) {
    for (final value in ChecklistImportance.values) {
      if (value.wireValue == raw) return value;
    }
    return ChecklistImportance.medium;
  }
}

class ChecklistItem {
  const ChecklistItem({
    required this.id,
    required this.caseId,
    required this.itemNameBn,
    required this.importance,
    this.templateId,
    this.itemNameEn,
    this.status = ChecklistItemState.suggestedPendingAdvocate,
    this.aiReasonBn,
    this.approvedBy,
    this.approvedAt,
    this.rejectReason,
    this.isChecked = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String caseId;
  final String? templateId;
  final String itemNameBn;
  final String? itemNameEn;
  final ChecklistImportance importance;
  final ChecklistItemState status;
  final String? aiReasonBn;
  final String? approvedBy;
  final DateTime? approvedAt;
  final String? rejectReason;
  final bool isChecked;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  ChecklistItem copyWith({
    String? id,
    String? caseId,
    String? templateId,
    String? itemNameBn,
    String? itemNameEn,
    ChecklistImportance? importance,
    ChecklistItemState? status,
    String? aiReasonBn,
    String? approvedBy,
    DateTime? approvedAt,
    String? rejectReason,
    bool? isChecked,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ChecklistItem(
      id: id ?? this.id,
      caseId: caseId ?? this.caseId,
      templateId: templateId ?? this.templateId,
      itemNameBn: itemNameBn ?? this.itemNameBn,
      itemNameEn: itemNameEn ?? this.itemNameEn,
      importance: importance ?? this.importance,
      status: status ?? this.status,
      aiReasonBn: aiReasonBn ?? this.aiReasonBn,
      approvedBy: approvedBy ?? this.approvedBy,
      approvedAt: approvedAt ?? this.approvedAt,
      rejectReason: rejectReason ?? this.rejectReason,
      isChecked: isChecked ?? this.isChecked,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
