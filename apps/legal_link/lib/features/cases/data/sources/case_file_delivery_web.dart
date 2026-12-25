import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/case_file_delivery.dart';

/// Web implementation: share_plus drives the Web Share API when the
/// browser supports it and otherwise falls back to its built-in
/// anchor/Blob download (UTF-8 safe for Bangla conjuncts — no
/// `dart:html`, no extra packages).
class CaseFileDeliveryImpl implements CaseFileDelivery {
  const CaseFileDeliveryImpl();

  @override
  Future<void> deliverFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, name: fileName, mimeType: mimeType)],
        fileNameOverrides: [fileName],
        // When navigator.share cannot carry files, share_plus downloads
        // the bytes via a data-URI anchor click — the browser download.
        downloadFallbackEnabled: true,
      ),
    );
  }

  @override
  Future<void> shareText(String text) async {
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (_) {
      // Browsers without the Web Share API: clipboard is the graceful
      // fallback for quick WhatsApp/Messenger/email pasting.
      await Clipboard.setData(ClipboardData(text: text));
    }
  }

  @override
  Future<void> copyToClipboard(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }
}

CaseFileDelivery createCaseFileDelivery() => const CaseFileDeliveryImpl();
