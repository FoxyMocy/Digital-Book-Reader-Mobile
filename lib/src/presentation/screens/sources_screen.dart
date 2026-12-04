import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:saf_util/saf_util.dart';

import '../../domain/controllers/library_controller.dart';
import '../../domain/models/book_file.dart';
import '../../domain/services/book_access.dart';
import '../../domain/services/local_library_scanner.dart';
import '../layout/responsive.dart';
import '../localization/app_strings.dart';
import '../onboarding/feature_tours.dart';

/// See MainActivity: keeps read access to individually picked SAF files.
const _storage = MethodChannel('epub_ink_reader/storage');

class SourcesScreen extends StatelessWidget {
  const SourcesScreen({super.key, required this.controller});

  final LibraryController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final sources = controller.sources;
        final textTheme = Theme.of(context).textTheme;
        final strings = AppStrings.of(context);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(strings.sources, style: textTheme.titleLarge),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            key: TourKeys.addFiles,
                            onPressed: () => _addFiles(context),
                            icon: const Icon(Icons.file_open),
                            label: Text(strings.addFiles),
                          ),
                          TextButton.icon(
                            key: TourKeys.addFolder,
                            onPressed: () => _addFolder(context),
                            icon: const Icon(Icons.create_new_folder),
                            label: Text(strings.addFolder),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.library_books),
                      title: Text(strings.booksInLibrary(controller.books.length)),
                    ),
                  ),
                  if (sources.isEmpty)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.folder_outlined),
                        title: Text(strings.noSources),
                        subtitle: Text(strings.noSourcesHelp),
                      ),
                    )
                  else ...[
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        key: TourKeys.scan,
                        onPressed: controller.isScanning ? null : () => _scan(context),
                        icon: const Icon(Icons.refresh),
                        label: Text(strings.scan),
                      ),
                    ),
                    for (final source in sources)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.folder_outlined),
                          title: Text(_displayName(source), maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(strings.booksFromFolder(controller.booksCountForSource(source))),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: strings.remove,
                            onPressed: () => _confirmRemoveSource(context, source, strings),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// SAF tree URIs are unreadable ("content://…/tree/primary%3ABooks"); show "Books" instead.
  static String _displayName(String source) {
    if (!BookAccess.isContentUri(source)) return source;
    final id = Uri.decodeComponent(source.split('/tree/').last);
    final path = id.contains(':') ? id.substring(id.indexOf(':') + 1) : id;
    return path.isEmpty ? id : path;
  }

  Future<void> _addFolder(BuildContext context) async {
    final String? path;
    if (Platform.isAndroid) {
      // Storage Access Framework: the user grants this one folder; no broad storage permission.
      path = (await SafUtil().pickDirectory(persistablePermission: true))?.uri;
    } else {
      path = (await FilePicker.pickDirectory())?.toFilePath();
    }
    if (path == null) return;
    final found = await controller.addSource(path);
    if (!context.mounted) return;
    final strings = AppStrings.of(context);
    _showMessage(context, found == null ? strings.sourceAlreadyAdded : strings.scanDone(found));
  }

  Future<void> _scan(BuildContext context) async {
    final found = await controller.scan();
    if (context.mounted) _showMessage(context, AppStrings.of(context).scanDone(found));
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmRemoveSource(BuildContext context, String source, AppStrings strings) async {
    final booksCount = controller.booksCountForSource(source);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.removeSourceTitle),
        content: Text(strings.removeSourceMessage(booksCount)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(strings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(strings.remove)),
        ],
      ),
    );

    if (confirm == true) {
      await controller.removeSource(source);
      if (context.mounted) _showMessage(context, strings.sourceRemoved);
    }
  }

  Future<void> _addFiles(BuildContext context) async {
    final int added;
    if (Platform.isAndroid) {
      final picked = await SafUtil().pickFiles(mimeTypes: ['application/epub+zip', 'application/pdf']) ?? const [];
      final books = <BookFile>[];
      for (final doc in picked) {
        final book = LocalLibraryScanner.bookFor(
          path: doc.uri,
          name: doc.name,
          modifiedAt: DateTime.fromMillisecondsSinceEpoch(doc.lastModified),
        );
        if (book == null) continue;
        await _storage.invokeMethod<bool>('persistRead', doc.uri);
        books.add(book);
      }
      if (picked.isEmpty) return;
      added = await controller.addBooks(books);
    } else {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'epub']);
      final paths = files.map((f) => f.path).whereType<String>().toList();
      if (paths.isEmpty) return;
      added = await controller.addDirectFiles(paths);
    }
    if (context.mounted) _showMessage(context, AppStrings.of(context).filesAdded(added));
  }
}
