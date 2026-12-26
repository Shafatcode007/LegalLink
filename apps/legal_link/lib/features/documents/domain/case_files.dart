import 'dart:typed_data';

import 'package:riverpod/riverpod.dart';

import '../../cases/domain/case_messages.dart';

const caseFileMaxBytes = 10 * 1024 * 1024;
const caseFileTypes = {
  'pdf': 'application/pdf',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
};

class SharedCaseFile {
  const SharedCaseFile({
    required this.key,
    required this.name,
    required this.senderId,
    required this.createdAt,
    required this.mimeType,
    this.size,
  });

  final String key, name, senderId, mimeType;
  final DateTime? createdAt;
  final int? size;

  bool get canPreview =>
      mimeType == 'application/pdf' || mimeType.startsWith('image/');
}

class SelectedCaseFile {
  const SelectedCaseFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

abstract interface class CaseFiles {
  static const pageSize = 40;

  Future<List<SharedCaseFile>> list(
    CaseConversation thread, {
    required int offset,
    String? checklistItemId,
  });

  Future<void> upload(
    CaseConversation thread,
    SelectedCaseFile file,
    String uploadId, {
    String? checklistItemId,
  });

  Future<Uint8List> download(CaseConversation thread, SharedCaseFile file);
  Future<Uri> previewPdf(CaseConversation thread, SharedCaseFile file);
}

abstract interface class CaseFileDevice {
  Future<SelectedCaseFile?> pick();
  Future<void> save(SharedCaseFile file, Uint8List bytes);
}

final caseFilesProvider = Provider<CaseFiles?>((_) => null);
final caseFileDeviceProvider = Provider<CaseFileDevice>(
  (_) => throw StateError('Missing case file device binding'),
);

String? caseFileMimeType(String name) =>
    caseFileTypes[name.split('.').last.toLowerCase()];

String safeCaseFileName(String name) {
  final cleaned = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f\x7f]'), '_')
      .trim();
  if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') return 'case-file';
  final stem = cleaned.split('.').first.toUpperCase();
  final reserved = RegExp(r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$');
  return reserved.hasMatch(stem) ? '_$cleaned' : cleaned;
}
