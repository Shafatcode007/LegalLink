/// Delivery API shared by the io and web implementations.
library;

import 'dart:typed_data';

/// Saves/shares generated export files. Implementations must never throw
/// for user-cancelled shares (treat dismissal as success).
abstract interface class CaseFileDelivery {
  /// Android/iOS: writes the file under the app documents export folder
  /// (path_provider) and opens the OS share/save sheet (share_plus).
  /// Web: Web Share API when available, otherwise browser download.
  Future<void> deliverFile({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  });

  /// Shares plain text (native sheet on mobile; clipboard on web when
  /// the Web Share API is unavailable).
  Future<void> shareText(String text);

  Future<void> copyToClipboard(String text);
}
