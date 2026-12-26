import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../domain/case_files.dart';

class PlatformCaseFileDevice implements CaseFileDevice {
  const PlatformCaseFileDevice();

  @override
  Future<SelectedCaseFile?> pick() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: caseFileTypes.keys.toList(),
      withData: false,
      withReadStream: true,
    );
    if (picked == null) return null;
    final file = picked.files.single;
    if (file.size > caseFileMaxBytes || file.size == 0) {
      throw ArgumentError('Invalid file size');
    }
    final content = BytesBuilder(copy: false);
    final stream = file.readStream ?? picked.xFiles.single.openRead();
    await for (final chunk in stream) {
      content.add(chunk);
      if (content.length > caseFileMaxBytes) {
        throw ArgumentError('Invalid file size');
      }
    }
    final bytes = content.takeBytes();
    if (bytes.length > caseFileMaxBytes || bytes.isEmpty) {
      throw ArgumentError('Invalid file size');
    }
    return SelectedCaseFile(safeCaseFileName(file.name), bytes);
  }

  @override
  Future<void> save(SharedCaseFile file, Uint8List bytes) async {
    await FilePicker.platform.saveFile(
      fileName: safeCaseFileName(file.name),
      bytes: bytes,
    );
  }
}
