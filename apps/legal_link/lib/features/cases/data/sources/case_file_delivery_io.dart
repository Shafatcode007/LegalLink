import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/case_file_delivery.dart';

/// Mobile/desktop implementation: persist the export under the app
/// documents folder, then open the OS share/save sheet.
class CaseFileDeliveryImpl implements CaseFileDelivery {
  const CaseFileDeliveryImpl();

  static const _exportFolder = 'legallink_exports';

  @override
  Future<void> deliverFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final exportDir = Directory('${dir.path}/$_exportFolder');
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    final file = File('${exportDir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType)],
        fileNameOverrides: [fileName],
        downloadFallbackEnabled: true,
      ),
    );
  }

  @override
  Future<void> shareText(String text) async {
    await SharePlus.instance.share(ShareParams(text: text));
  }

  @override
  Future<void> copyToClipboard(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }
}

CaseFileDelivery createCaseFileDelivery() => const CaseFileDeliveryImpl();
