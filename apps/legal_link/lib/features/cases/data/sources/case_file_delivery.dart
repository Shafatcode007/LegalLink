/// Cross-platform export delivery (Android/iOS vs Web) behind one API.
///
/// The conditional export keeps BOTH build targets clean:
/// - VM / Android / iOS resolves `case_file_delivery_io.dart`
///   (path_provider save + share_plus OS sheet).
/// - Web resolves `case_file_delivery_web.dart`
///   (share_plus web: Web Share API when available, otherwise the
///   built-in anchor/Blob download fallback — Bangla-safe, no extra
///   packages, no `dart:html`).
library;

export 'case_file_delivery_io.dart'
    if (dart.library.js_interop) 'case_file_delivery_web.dart';
