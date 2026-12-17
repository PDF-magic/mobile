// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';

import 'models/pdf_source.dart';
import 'services/document_picker.dart';
import 'services/system_pdf_open_service.dart';
import 'settings/app_settings.dart';
import 'viewer/pdf_viewer_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.settings,
    this.documentPicker = const DocumentPicker(),
    super.key,
  });

  final AppSettingsController settings;
  final DocumentPicker documentPicker;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SystemPdfOpenService _systemOpen = SystemPdfOpenService();
  StreamSubscription<dynamic>? _systemOpenSubscription;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _systemOpenSubscription = _systemOpen.listen(
      onPdf: _openSource,
      onError: _showOpenError,
    );
  }

  @override
  void dispose() {
    _systemOpenSubscription?.cancel();
    super.dispose();
  }

  Future<void> _openPdf() async {
    if (_opening) {
      return;
    }

    setState(() => _opening = true);
    try {
      final source = await widget.documentPicker.pickPdf();
      if (source == null) {
        return;
      }
      await _openSource(source);
    } on Object catch (error) {
      _showOpenError(error);
    } finally {
      if (mounted) {
        setState(() => _opening = false);
      }
    }
  }

  Future<void> _openSource(PdfSource source) async {
    try {
      if (!mounted) return;
      final route = MaterialPageRoute<void>(
        builder: (context) =>
            PdfViewerScreen(source: source, settings: widget.settings),
      );
      await Navigator.of(context).push<void>(route);
      // The outgoing viewer may still render during its exit transition.
      await route.completed;
    } finally {
      if (source is FilePdfSource) await source.releaseOwnedCopy();
    }
  }

  void _showOpenError(Object error) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error is FormatException ? 'This file is not a readable PDF.' : 'Could not open this PDF. Try saving it locally and opening it again.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Toggle theme',
            onPressed: () =>
                widget.settings.toggleTheme(Theme.of(context).brightness),
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.picture_as_pdf_rounded,
                      size: 76,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 22),
                    Text(
                      'PDF Magic',
                      style: Theme.of(context).textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Open a PDF from Downloads or Files. Reading and search stay on your device.',
                      style: Theme.of(context).textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    FilledButton.icon(
                      onPressed: _opening ? null : _openPdf,
                      icon: _opening
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.folder_open_rounded),
                      label: const Text('Open PDF'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
