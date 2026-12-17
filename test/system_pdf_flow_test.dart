// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_magic_mobile/models/pdf_source.dart';
import 'package:pdf_magic_mobile/services/system_pdf_open_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'native channel rejects bad files and retains overlapping foreground opens',
    () async {
      const channel = MethodChannel('open_file_handler/hot_uris');
      const methods = MethodChannel('open_file_handler');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final listening = Completer<void>();
      var released = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'listen') listening.complete();
        return null;
      });
      messenger.setMockMethodCallHandler(methods, (call) async {
        expect(call.method, 'releaseIosURIs');
        released++;
        return null;
      });
      final directory = await Directory.systemTemp.createTemp('mobile-flow-');
      final first = await File('${directory.path}/first.pdf')
          .writeAsString('%PDF-1.4\n%%EOF\n');
      final second = await File('${directory.path}/second.pdf')
          .writeAsString('%PDF-1.4\n%%EOF\n');
      final wrong = await File('${directory.path}/wrong.pdf')
          .writeAsString('not a PDF');
      final opened = <FilePdfSource>[];
      final errors = <Object>[];
      final changes = StreamController<void>.broadcast();
      final subscription = SystemPdfOpenService(operatingSystem: 'ios').listen(
        onPdf: (pdf) async {
          opened.add(pdf as FilePdfSource);
          changes.add(null);
        },
        onError: (error) {
          errors.add(error);
          changes.add(null);
        },
      )!;
      addTearDown(() async {
        await subscription.cancel();
        await changes.close();
        for (final pdf in opened) {
          await pdf.releaseOwnedCopy();
        }
        await directory.delete(recursive: true);
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(methods, null);
      });
      await listening.future;
      Future<void> emit(File file) => messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeSuccessEnvelope([
          {
            'name': file.uri.pathSegments.last,
            'path': file.path,
            'uri': file.uri.toString(),
          },
        ]),
        (_) {},
      );
      var event = changes.stream.first;
      await emit(first);
      await event;
      expect(opened.single.displayName, 'first.pdf');

      event = changes.stream.first;
      await emit(wrong);
      await event;
      expect(errors.single, isA<FormatException>());

      final both = changes.stream.take(2).toList();
      await Future.wait([emit(first), emit(second)]);
      await both;
      expect(opened.map((file) => file.path).toSet(), hasLength(3));
      expect(
        opened.map((file) => file.displayName),
        unorderedEquals(['first.pdf', 'first.pdf', 'second.pdf']),
      );
      expect(
        released,
        3,
        reason: 'overlap releases access only after both copies complete',
      );
      await opened.first.releaseOwnedCopy();
      expect(await File(opened.first.path).exists(), isFalse);
      expect(await File(opened.last.path).exists(), isTrue);
      expect(await first.exists(), isTrue);
      expect(await second.exists(), isTrue);
    },
  );
}
