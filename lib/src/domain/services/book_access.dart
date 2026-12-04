import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util.dart';

import '../models/book_file.dart';

/// Reads books whether their path is a local file or an Android SAF `content://` URI.
class BookAccess {
  static bool isContentUri(String path) => path.startsWith('content://');

  Future<bool> exists(String path) =>
      isContentUri(path) ? SafUtil().exists(path, false) : File(path).exists();

  Future<Uint8List> readBytes(BookFile book) =>
      isContentUri(book.path) ? SafStream().readFileBytes(book.path) : File(book.path).readAsBytes();

  /// A local file the readers can open. SAF books are copied once into the app cache
  /// (re-copied when the source changes); local paths are returned as-is.
  Future<File> localFile(BookFile book) async {
    if (!isContentUri(book.path)) return File(book.path);
    final dir = await Directory('${(await getApplicationCacheDirectory()).path}/books').create(recursive: true);
    final key = stableHash(book.path);
    final file = File('${dir.path}/$key-${book.modifiedAt.millisecondsSinceEpoch}.${book.format.name}');
    if (await file.exists()) return file;
    // Drop stale copies of an older version of the same book.
    await for (final old in dir.list()) {
      if (old is File && old.uri.pathSegments.last.startsWith('$key-')) await old.delete();
    }
    final partial = File('${file.path}.part');
    await SafStream().copyToLocalFile(book.path, partial.path);
    return partial.rename(file.path);
  }
}

/// FNV-1a; stable across runs (String.hashCode is not guaranteed to be).
String stableHash(String s) {
  var hash = 0x811c9dc5;
  for (final c in s.codeUnits) {
    hash = ((hash ^ c) * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16);
}
