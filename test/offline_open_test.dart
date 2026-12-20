// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_magic_mobile/home_screen.dart';
import 'package:pdf_magic_mobile/models/pdf_source.dart';
import 'package:pdf_magic_mobile/services/document_picker.dart';
import 'package:pdf_magic_mobile/services/local_pdf.dart';
import 'package:pdf_magic_mobile/settings/app_settings.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CancelPicker extends DocumentPicker {
  int calls = 0;

  @override
  Future<PdfSource?> pickPdf() async {
    calls++;
    return null;
  }
}

class _UnusedPreferences implements SharedPreferencesAsync {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String _minimalPdf() {
  final buffer = StringBuffer('%PDF-1.4\n');
  const objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 72 72] /Resources <<>> >>',
  ];
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(buffer.length);
    buffer.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = buffer.length;
  buffer.write('xref\n0 4\n0000000000 65535 f \n');
  for (final offset in offsets) {
    buffer.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  buffer.write('trailer\n<< /Size 4 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return buffer.toString();
}

void main() {
  test('retains a private copy without trusting its display name or changing the source', () async {
    final directory = await Directory.systemTemp.createTemp('pdf-test-');
    addTearDown(() => directory.delete(recursive: true));
    final file = await File('${directory.path}/source.pdf')
        .writeAsString('%PDF-1.4\n%%EOF\n');
    final source = await prepareLocalPdf(
      file,
      displayName: '../unsafe\\file.pdf',
      keepPrivateCopy: true,
    );
    addTearDown(source.releaseOwnedCopy);
    expect(source.path, endsWith('/document.pdf'));
    expect(source.displayName, isNot(contains('/')));
    expect(await File(source.path).readAsBytes(), await file.readAsBytes());
    await source.releaseOwnedCopy();
    expect(await File(source.path).exists(), isFalse);
    expect(await file.readAsString(), '%PDF-1.4\n%%EOF\n');
  });

  test('rejects a mislabeled download before opening the viewer', () async {
    final directory = await Directory.systemTemp.createTemp('pdf-test-');
    addTearDown(() => directory.delete(recursive: true));
    final file = await File('${directory.path}/wrong.pdf')
        .writeAsString('<html>not a PDF</html>');
    await expectLater(prepareLocalPdf(file), throwsFormatException);
  });

  test(
    'renders a synthetic downloaded document through native PDFium',
    () async {
      await pdfrxInitialize();
      final directory = await Directory.systemTemp.createTemp(
        'pdf-render-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = await File('${directory.path}/fixture.pdf')
          .writeAsString(_minimalPdf());
      final source = await prepareLocalPdf(file);
      final document = await PdfDocument.openFile(source.path);
      addTearDown(document.dispose);
      expect(document.pages, hasLength(1));
      final image = await document.pages.single.render(width: 32, height: 32);
      expect(image, isNotNull);
      image!.dispose();
      expect(await file.readAsString(), _minimalPdf());
    },
  );

  testWidgets('the local opener fits a small screen with large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 360);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = AppSettingsController(preferences: _UnusedPreferences());
    final picker = _CancelPicker();
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: HomeScreen(settings: settings, documentPicker: picker),
      ),
    );
    await tester.ensureVisible(find.text('Open PDF'));
    expect(find.text('Open PDF').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Open PDF'));
    await tester.pumpAndSettle();
    expect(picker.calls, 1);
    expect(find.text('Open PDF').hitTestable(), findsOneWidget);
    expect(find.text('Open web PDF'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
