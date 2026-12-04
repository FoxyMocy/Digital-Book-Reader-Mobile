import 'dart:io';

import 'package:epubx/epubx.dart' show EpubBookRef, EpubReader;
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';

import '../models/book_file.dart';
import 'book_access.dart';

/// Extracts title/author/cover for library display and caches covers on disk.
class BookMetadataService {
  BookMetadataService({BookAccess? access}) : _access = access ?? BookAccess();

  final BookAccess _access;
  Directory? _coverDir;

  /// Skip rendering covers of huge PDFs read through SAF (whole file goes into memory).
  static const _maxPdfBytesForCover = 60 * 1024 * 1024;

  /// Never throws: on any failure the book comes back marked as loaded,
  /// so a broken file is not retried on every launch.
  Future<BookFile> load(BookFile book) async {
    try {
      return book.format == BookFormat.epub ? await _loadEpub(book) : await _loadPdf(book);
    } catch (e) {
      debugPrint('METADATA ERROR on ${book.path}: $e');
      return book.withMetadata();
    }
  }

  Future<BookFile> _loadEpub(BookFile book) async {
    final ref = await EpubReader.openBook(_access.readBytes(book));
    String? coverPath;
    final bytes = await _epubCoverBytes(ref);
    if (bytes != null) coverPath = await _writeCover(book, bytes);
    final author = ref.AuthorList?.whereType<String>().where((a) => a.trim().isNotEmpty).join(', ');
    return book.withMetadata(
      title: ref.Title,
      author: (author == null || author.isEmpty) ? null : author,
      coverPath: coverPath,
    );
  }

  /// Raw cover bytes via EPUB2 `<meta name="cover">` or EPUB3 `properties="cover-image"`.
  Future<List<int>?> _epubCoverBytes(EpubBookRef ref) async {
    final package = ref.Schema?.Package;
    final items = package?.Manifest?.Items ?? const [];
    final metaId = package?.Metadata?.MetaItems
        ?.where((m) => m.Name?.toLowerCase() == 'cover')
        .firstOrNull
        ?.Content
        ?.toLowerCase();
    final item = items.where((i) => metaId != null && i.Id?.toLowerCase() == metaId).firstOrNull ??
        items.where((i) => i.Properties?.contains('cover-image') ?? false).firstOrNull;
    final image = ref.Content?.Images?[item?.Href];
    return image?.readContentAsBytes();
  }

  Future<BookFile> _loadPdf(BookFile book) async {
    final PdfDocument doc;
    if (BookAccess.isContentUri(book.path)) {
      final bytes = await _access.readBytes(book);
      if (bytes.length > _maxPdfBytesForCover) return book.withMetadata();
      doc = await PdfDocument.openData(bytes);
    } else {
      doc = await PdfDocument.openFile(book.path);
    }
    try {
      final page = await doc.getPage(1);
      try {
        const width = 300.0;
        final image = await page.render(
          width: width,
          height: width * page.height / page.width,
          format: PdfPageImageFormat.jpeg,
          quality: 80,
          backgroundColor: '#FFFFFF',
        );
        final coverPath = image == null ? null : await _writeCover(book, image.bytes);
        return book.withMetadata(coverPath: coverPath);
      } finally {
        await page.close();
      }
    } finally {
      await doc.close();
    }
  }

  Future<String> _writeCover(BookFile book, List<int> bytes) async {
    _coverDir ??= await Directory('${(await getApplicationSupportDirectory()).path}/covers').create(recursive: true);
    final file = File('${_coverDir!.path}/${stableHash(book.path)}.img');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}
