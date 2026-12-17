// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import '../models/pdf_source.dart';

/// Check the file without loading it all into memory. If a sandbox grant must
/// be released early, use a fixed filename inside a newly owned directory.
Future<FilePdfSource> prepareLocalPdf(
  File file, {
  String? displayName,
  bool keepPrivateCopy = false,
}) async {
  final handle = await file.open();
  try {
    final signature = await handle.read(5);
    if (signature.length != 5 || String.fromCharCodes(signature) != '%PDF-') {
      throw const FormatException('Not a PDF file.');
    }
  } finally {
    await handle.close();
  }

  final name = (displayName ?? file.uri.pathSegments.last)
      .replaceAll(RegExp(r'[\x00-\x1f\x7f/\\]'), '_')
      .trim();
  Directory? owned;
  try {
    if (keepPrivateCopy) {
      owned = await Directory.systemTemp.createTemp('pdf-magic-open-');
      file = await file.copy('${owned.path}/document.pdf');
    }
    return FilePdfSource(
      path: file.path,
      displayName: name.isEmpty ? 'document.pdf' : name,
      ownedDirectory: owned,
    );
  } on Object {
    await owned?.delete(recursive: true);
    rethrow;
  }
}
