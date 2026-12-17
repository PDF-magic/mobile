// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:open_file_handler/open_file_handler.dart';
import 'package:open_file_handler/open_file_handler_platform_interface.dart';

import '../models/pdf_source.dart';
import 'local_pdf.dart';

typedef OpenPdfCallback = Future<void> Function(PdfSource source);
typedef OpenPdfErrorCallback = void Function(Object error);

class SystemPdfOpenService {
  SystemPdfOpenService({OpenFileHandler? handler, String? operatingSystem})
    : _handler = handler ?? OpenFileHandler(),
      _operatingSystem = operatingSystem ?? Platform.operatingSystem;

  final OpenFileHandler _handler;

  final String _operatingSystem;
  int _pendingCopies = 0;

  bool get supported =>
      const {'android', 'ios', 'macos'}.contains(_operatingSystem);

  StreamSubscription<dynamic>? listen({
    required OpenPdfCallback onPdf,
    required OpenPdfErrorCallback onError,
  }) {
    if (!supported) {
      return null;
    }

    return _handler.listen((files) async {
      if (files.isEmpty) return;
      try {
        final source = await _toPdfSource(files.first);
        await onPdf(source);
      } on Object catch (error) {
        onError(error);
      }
    }, onError: (Object error) => onError(error));
  }

  Future<PdfSource> _toPdfSource(OpenFileHandlerFile opened) async {
    final ios = _operatingSystem == 'ios';
    if (ios) _pendingCopies++;
    try {
      final path = opened.path;
      if (path == null || path.isEmpty) {
        throw const FileSystemException('No readable local PDF path.');
      }
      return await prepareLocalPdf(
        File(path),
        displayName: opened.name,
        keepPrivateCopy: ios,
      );
    } finally {
      if (ios && --_pendingCopies == 0) await _handler.releaseIosURIs();
    }
  }
}
