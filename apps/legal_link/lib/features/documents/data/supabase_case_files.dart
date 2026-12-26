import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../cases/domain/case_messages.dart';
import '../domain/case_files.dart';

class SupabaseCaseFiles implements CaseFiles {
  SupabaseCaseFiles(this._client);
  final SupabaseClient _client;
  static const _timeout = Duration(seconds: 30);

  StorageFileApi get _storage => _client.storage.from('case-shared-files');
  String _folder(CaseConversation thread) =>
      '${thread.caseId}/${thread.clientId}/${thread.advocateId}';

  @override
  Future<List<SharedCaseFile>> list(
    CaseConversation thread, {
    required int offset,
    String? checklistItemId,
  }) async {
    _checkSession(thread);
    final rows = await _storage
        .list(
          path: _folder(thread),
          searchOptions: SearchOptions(
            limit: CaseFiles.pageSize,
            offset: offset,
            search: checklistItemId == null ? null : '$checklistItemId.',
            sortBy: const SortBy(column: 'created_at', order: 'desc'),
          ),
        )
        .timeout(_timeout);
    _checkSession(thread);
    return rows.map(_decode).toList(growable: false);
  }

  SharedCaseFile _decode(FileObject row) {
    final parts = row.name.split('.');
    final name = parts.length == 4
        ? _decodeName(parts.last) ?? row.name
        : row.name;
    return SharedCaseFile(
      key: row.name,
      name: safeCaseFileName(name),
      senderId: parts.elementAtOrNull(1) ?? '',
      createdAt: DateTime.tryParse(row.createdAt ?? ''),
      mimeType: caseFileMimeType(name) ?? 'application/octet-stream',
      size: (row.metadata?['size'] as num?)?.toInt(),
    );
  }

  String? _decodeName(String value) {
    try {
      return utf8.decode(base64Url.decode(base64Url.normalize(value)));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> upload(
    CaseConversation thread,
    SelectedCaseFile file,
    String uploadId, {
    String? checklistItemId,
  }) async {
    _checkSession(thread);
    final mime = caseFileMimeType(file.name);
    final encoded = utf8.encode(file.name);
    if (mime == null ||
        encoded.length > 180 ||
        file.bytes.isEmpty ||
        file.bytes.length > caseFileMaxBytes) {
      throw ArgumentError('Invalid file');
    }
    final tag = checklistItemId ?? 'general';
    final name =
        '$tag.${thread.viewerId}.$uploadId.${base64Url.encode(encoded).replaceAll('=', '')}';
    final path = '${_folder(thread)}/$name';
    try {
      await _storage
          .uploadBinary(
            path,
            file.bytes,
            fileOptions: FileOptions(contentType: mime, cacheControl: '0'),
          )
          .timeout(_timeout);
    } on StorageException {
      // A retry after an uncertain upload response must not create a duplicate.
      _checkSession(thread);
      final existing = await _storage
          .list(
            path: _folder(thread),
            searchOptions: SearchOptions(search: name, limit: 1),
          )
          .timeout(_timeout);
      if (!existing.any((row) => row.name == name)) rethrow;
    }
  }

  @override
  Future<Uint8List> download(
    CaseConversation thread,
    SharedCaseFile file,
  ) async {
    _checkSession(thread);
    final bytes = await _storage
        .download('${_folder(thread)}/${file.key}')
        .timeout(_timeout);
    _checkSession(thread);
    return bytes;
  }

  @override
  Future<Uri> previewPdf(CaseConversation thread, SharedCaseFile file) async {
    _checkSession(thread);
    final url = await _storage
        .createSignedUrl('${_folder(thread)}/${file.key}', 60)
        .timeout(_timeout);
    _checkSession(thread);
    return Uri.parse(url);
  }

  void _checkSession(CaseConversation thread) {
    if (_client.auth.currentUser?.id != thread.viewerId) {
      throw StateError('Session changed');
    }
  }
}
