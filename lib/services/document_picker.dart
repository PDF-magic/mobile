// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../models/pdf_source.dart';
import 'local_pdf.dart';

class DocumentPicker {
  const DocumentPicker();

  Future<PdfSource?> pickPdf() async {
    final file = await FilePicker.pickFile(
      allowedExtensions: const ['pdf'],
      type: FileType.custom,
    );
    if (file == null) return null;

    final path = file.path;
    if (path == null || path.isEmpty) {
      throw const FileSystemException(
        'The selected PDF did not expose a local readable path.',
      );
    }

    return prepareLocalPdf(File(path), displayName: file.name);
  }
}
