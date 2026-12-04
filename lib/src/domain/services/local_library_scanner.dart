import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:saf_util/saf_util.dart';

import '../models/book_file.dart';
import 'book_access.dart';

class LocalLibraryScanner {
  Future<List<BookFile>> scanDirectories(List<String> paths) async {
    final seenPaths = <String>{};
    final results = <BookFile>[];

    for (final dirPath in paths) {
      try {
        if (BookAccess.isContentUri(dirPath)) {
          await _scanSafTree(dirPath, seenPaths, results);
          continue;
        }
        final dir = Directory(dirPath);
        if (!await dir.exists()) {
          debugPrint('SCAN ERROR: Directory does not exist or no permission: $dirPath');
          continue;
        }
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is! File) continue;

          final normalized = entity.absolute.path;
          if (_hasHiddenSegment(normalized)) continue;

          final format = _formatFor(normalized);
          if (format == null || !seenPaths.add(normalized)) continue;

          final stat = await entity.stat();
          results.add(BookFile(
            path: normalized,
            title: _titleFor(normalized.split(Platform.pathSeparator).last),
            format: format,
            modifiedAt: stat.modified,
          ));
        }
      } on FileSystemException catch (e) {
        debugPrint('SCAN ERROR on $dirPath: $e');
      } catch (e) {
        debugPrint('SCAN UNKNOWN ERROR on $dirPath: $e');
      }
    }

    return results;
  }

  /// Walks an Android SAF folder (picked with a persisted permission).
  Future<void> _scanSafTree(String uri, Set<String> seen, List<BookFile> results) async {
    for (final doc in await SafUtil().list(uri)) {
      if (doc.name.startsWith('.')) continue;
      if (doc.isDir) {
        await _scanSafTree(doc.uri, seen, results);
        continue;
      }
      final format = _formatFor(doc.name);
      if (format == null || !seen.add(doc.uri)) continue;
      results.add(BookFile(
        path: doc.uri,
        title: _titleFor(doc.name),
        format: format,
        modifiedAt: DateTime.fromMillisecondsSinceEpoch(doc.lastModified),
      ));
    }
  }

  bool _hasHiddenSegment(String path) {
    return path.split(Platform.pathSeparator).any((segment) => segment.startsWith('.') && segment.length > 1);
  }

  static BookFormat? _formatFor(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.epub')) return BookFormat.epub;
    if (lower.endsWith('.pdf')) return BookFormat.pdf;
    return null;
  }

  static String _titleFor(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot <= 0 ? fileName : fileName.substring(0, dot);
  }

  /// A [BookFile] for a single picked file, or null if it isn't an EPUB/PDF.
  static BookFile? bookFor({required String path, required String name, required DateTime modifiedAt}) {
    final format = _formatFor(name);
    if (format == null) return null;
    return BookFile(path: path, title: _titleFor(name), format: format, modifiedAt: modifiedAt);
  }
}
