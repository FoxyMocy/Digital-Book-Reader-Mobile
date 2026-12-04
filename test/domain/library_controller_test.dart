import 'dart:io';

import 'package:epub_ink_reader/src/domain/controllers/library_controller.dart';
import 'package:epub_ink_reader/src/domain/models/highlight.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

void main() {
  late Directory root;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('lib_ctrl_test');
  });

  tearDown(() async {
    await closeTestControllers();
    await root.delete(recursive: true);
  });

  Future<Directory> booksDir(String name, List<String> files) async {
    final dir = await Directory('${root.path}/$name').create();
    for (final f in files) {
      await File('${dir.path}/$f').writeAsString('x');
    }
    return dir;
  }

  test('source folder does not claim books from a sibling folder with the same prefix', () async {
    final books = await booksDir('books', ['a.epub']);
    final books2 = await booksDir('books2', ['b.pdf']);

    final controller = await newTestController(root);
    expect(await controller.addSource(books.path), 1);
    expect(await controller.addDirectFiles(['${books2.path}/b.pdf']), 1);

    expect(controller.booksCountForSource(books.path), 1);

    await controller.removeSource(books.path);
    expect(controller.books.map((b) => b.title), ['b']);
    expect(controller.isScanning, isFalse);
  });

  test('search matches title or author, recent sort puts last opened first', () async {
    final dir = await booksDir('lib', ['alpha.epub', 'beta.pdf', 'gamma.epub']);
    final controller = await newTestController(root);
    await controller.addSource(dir.path);
    await pumpEventQueue(); // let background metadata loading finish

    controller.setQuery('author bet');
    expect(controller.filteredBooks.map((b) => b.title), ['beta']);

    controller.setQuery('');
    await controller.markOpened(controller.books.firstWhere((b) => b.title == 'gamma'));
    controller.setSort(LibrarySort.recent);
    expect(controller.filteredBooks.map((b) => b.title), ['gamma', 'alpha', 'beta']);
  });

  test('library, progress, bookmarks and highlights survive a restart', () async {
    final dir = await booksDir('lib', ['alpha.epub', 'beta.pdf']);
    final first = await newTestController(root);
    await first.addSource(dir.path);
    await pumpEventQueue();
    final beta = '${dir.path}/beta.pdf';
    await first.setProgress(beta, 5, total: 10);
    await first.setLocator('${dir.path}/alpha.epub', 'epubcfi(/6/4!/4/2)', fraction: 1.7);
    await first.addBookmark(beta, '5', 'Page 5');
    await first.saveHighlight(
      '${dir.path}/alpha.epub',
      Highlight(cfi: 'epubcfi(/6/4!/4/2,/1:0,/1:5)', text: 'Hello', note: 'n', createdAt: DateTime(2026)),
    );

    final second = await newTestController(root);
    expect(second.books.map((b) => b.author), ['Author alpha', 'Author beta']);
    expect(second.progressOf(beta), 0.5);
    expect(second.progressOf('${dir.path}/alpha.epub'), 1.0); // clamped
    expect(await second.getProgress(beta), 5);
    expect(await second.getLocator('${dir.path}/alpha.epub'), 'epubcfi(/6/4!/4/2)');
    expect((await second.getBookmarks(beta)).single.label, 'Page 5');
    expect((await second.getHighlights('${dir.path}/alpha.epub')).single.note, 'n');
  });

  test('shelves filter the library and deleting a shelf keeps its books', () async {
    final dir = await booksDir('lib', ['alpha.epub', 'beta.pdf']);
    final controller = await newTestController(root);
    await controller.addSource(dir.path);

    final id = (await controller.createShelf('  Favorites '))!;
    expect(controller.shelves.single.name, 'Favorites');
    await controller.setOnShelf(id, '${dir.path}/beta.pdf', true);
    controller.setShelfFilter(id);
    expect(controller.filteredBooks.map((b) => b.title), ['beta']);
    expect(controller.booksOnShelf(id), 1);

    final reopened = await newTestController(root);
    expect(reopened.isOnShelf(id, '${dir.path}/beta.pdf'), isTrue);

    await reopened.deleteShelf(id);
    expect(reopened.shelves, isEmpty);
    expect(reopened.filteredBooks.length, 2);
  });

  test('migrates the old SharedPreferences library into SQLite once', () async {
    final dir = await booksDir('lib', ['old.pdf']);
    final path = '${dir.path}/old.pdf';
    SharedPreferences.setMockInitialValues({
      'library_books': [
        '{"path":"$path","title":"old","format":"pdf","modifiedAt":"2026-01-01T00:00:00.000"}',
      ],
      'library_progress:$path': 7,
      'library_progress:fraction:$path': 0.25,
      'library_opened:$path': 123,
      'library_bookmarks:$path': '[{"position":"7","label":"Page 7","createdAt":"2026-01-01T00:00:00.000"}]',
      'library_highlights:$path': '[]',
      'reader_theme': 'sepia',
    });

    final controller = await newTestController(root);
    expect(controller.books.single.title, 'old');
    expect(await controller.getProgress(path), 7);
    expect(controller.progressOf(path), 0.25);
    expect((await controller.getBookmarks(path)).single.position, '7');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'reader_theme'}); // legacy keys removed, settings kept
  });
}
