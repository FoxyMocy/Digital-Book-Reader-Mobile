import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../models/book_file.dart';
import '../models/bookmark.dart';
import '../models/highlight.dart';
import '../models/shelf.dart';

/// Library state that grows with the number of books: books, reading progress,
/// bookmarks, highlights and shelves. Small settings stay in SharedPreferences.
///
/// Progress lives in its own table keyed by path (not tied to `books`) so it
/// survives removing a source and comes back when the same file is re-added.
class LibraryDatabase {
  LibraryDatabase._(this._db);

  final Database _db;

  static Future<LibraryDatabase> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? '${await f.getDatabasesPath()}/library.db';
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          final batch = db.batch()
            ..execute('''CREATE TABLE books(
              path TEXT PRIMARY KEY, title TEXT NOT NULL, format TEXT NOT NULL,
              modified_at INTEGER NOT NULL, author TEXT, cover_path TEXT,
              metadata_loaded INTEGER NOT NULL DEFAULT 0)''')
            ..execute('''CREATE TABLE progress(
              path TEXT PRIMARY KEY, page INTEGER, locator TEXT, fraction REAL,
              opened_at INTEGER, locations TEXT)''')
            ..execute('''CREATE TABLE bookmarks(
              id INTEGER PRIMARY KEY AUTOINCREMENT, path TEXT NOT NULL,
              position TEXT NOT NULL, label TEXT NOT NULL, created_at INTEGER NOT NULL)''')
            ..execute('CREATE INDEX bookmarks_path ON bookmarks(path)')
            ..execute('''CREATE TABLE highlights(
              path TEXT NOT NULL, cfi TEXT NOT NULL, text TEXT NOT NULL,
              note TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL,
              PRIMARY KEY(path, cfi))''')
            ..execute('''CREATE TABLE shelves(
              id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, created_at INTEGER NOT NULL)''')
            ..execute('''CREATE TABLE shelf_books(
              shelf_id INTEGER NOT NULL REFERENCES shelves(id) ON DELETE CASCADE,
              path TEXT NOT NULL, PRIMARY KEY(shelf_id, path))''');
          await batch.commit(noResult: true);
        },
      ),
    );
    return LibraryDatabase._(db);
  }

  Future<void> close() => _db.close();

  // --- Books ---

  Future<List<BookFile>> loadBooks() async {
    final rows = await _db.query('books', orderBy: 'title COLLATE NOCASE');
    return [
      for (final r in rows)
        BookFile(
          path: r['path'] as String,
          title: r['title'] as String,
          format: BookFormat.values.firstWhere((f) => f.name == r['format'], orElse: () => BookFormat.epub),
          modifiedAt: DateTime.fromMillisecondsSinceEpoch(r['modified_at'] as int),
          author: r['author'] as String?,
          coverPath: r['cover_path'] as String?,
          metadataLoaded: (r['metadata_loaded'] as int) == 1,
        ),
    ];
  }

  Map<String, Object?> _bookRow(BookFile b) => {
        'path': b.path,
        'title': b.title,
        'format': b.format.name,
        'modified_at': b.modifiedAt.millisecondsSinceEpoch,
        'author': b.author,
        'cover_path': b.coverPath,
        'metadata_loaded': b.metadataLoaded ? 1 : 0,
      };

  Future<void> upsertBooks(Iterable<BookFile> books) async {
    final batch = _db.batch();
    for (final b in books) {
      batch.insert('books', _bookRow(b), conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  /// Makes the books table equal to [books] in one transaction.
  Future<void> replaceBooks(Iterable<BookFile> books) => _db.transaction((txn) async {
        final batch = txn.batch()..delete('books');
        for (final b in books) {
          batch.insert('books', _bookRow(b));
        }
        await batch.commit(noResult: true);
      });

  // --- Progress ---

  /// Sets some progress columns for [path], creating the row if needed.
  /// (UPDATE-then-INSERT instead of UPSERT: old Android SQLite lacks ON CONFLICT DO UPDATE.)
  Future<void> _setProgress(String path, Map<String, Object?> values) async {
    final updated = await _db.update('progress', values, where: 'path = ?', whereArgs: [path]);
    if (updated == 0) await _db.insert('progress', {'path': path, ...values});
  }

  Future<Map<String, Object?>?> _progressRow(String path) async {
    final rows = await _db.query('progress', where: 'path = ?', whereArgs: [path]);
    return rows.isEmpty ? null : rows.first;
  }

  /// Fraction read and last-opened time for every book, for the library list.
  Future<List<({String path, double? fraction, int? openedAt})>> loadProgressSummary() async {
    final rows = await _db.query('progress', columns: ['path', 'fraction', 'opened_at']);
    return [
      for (final r in rows)
        (path: r['path'] as String, fraction: (r['fraction'] as num?)?.toDouble(), openedAt: r['opened_at'] as int?),
    ];
  }

  Future<int?> getPage(String path) async => (await _progressRow(path))?['page'] as int?;
  Future<String?> getLocator(String path) async => (await _progressRow(path))?['locator'] as String?;
  Future<String?> getLocations(String path) async => (await _progressRow(path))?['locations'] as String?;

  Future<void> setPage(String path, int page, double? fraction) =>
      _setProgress(path, {'page': page, 'fraction': ?fraction});
  Future<void> setLocator(String path, String locator, double? fraction) =>
      _setProgress(path, {'locator': locator, 'fraction': ?fraction});
  Future<void> setFraction(String path, double fraction) => _setProgress(path, {'fraction': fraction});
  Future<void> setOpenedAt(String path, int millis) => _setProgress(path, {'opened_at': millis});
  Future<void> setLocations(String path, String locations) => _setProgress(path, {'locations': locations});

  // --- Bookmarks ---

  Future<List<Bookmark>> getBookmarks(String path) async {
    final rows = await _db.query('bookmarks', where: 'path = ?', whereArgs: [path], orderBy: 'created_at');
    return [
      for (final r in rows)
        Bookmark(
          position: r['position'] as String,
          label: r['label'] as String,
          createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
        ),
    ];
  }

  Future<void> addBookmark(String path, Bookmark b) => _db.insert('bookmarks', {
        'path': path,
        'position': b.position,
        'label': b.label,
        'created_at': b.createdAt.millisecondsSinceEpoch,
      });

  Future<void> removeBookmark(String path, String position) =>
      _db.delete('bookmarks', where: 'path = ? AND position = ?', whereArgs: [path, position]);

  // --- Highlights ---

  Future<List<Highlight>> getHighlights(String path) async {
    final rows = await _db.query('highlights', where: 'path = ?', whereArgs: [path], orderBy: 'created_at');
    return [
      for (final r in rows)
        Highlight(
          cfi: r['cfi'] as String,
          text: r['text'] as String,
          note: r['note'] as String,
          createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
        ),
    ];
  }

  Future<void> saveHighlight(String path, Highlight h) => _db.insert(
        'highlights',
        {'path': path, 'cfi': h.cfi, 'text': h.text, 'note': h.note, 'created_at': h.createdAt.millisecondsSinceEpoch},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<void> removeHighlight(String path, String cfi) =>
      _db.delete('highlights', where: 'path = ? AND cfi = ?', whereArgs: [path, cfi]);

  // --- Shelves ---

  Future<List<Shelf>> loadShelves() async {
    final rows = await _db.query('shelves', orderBy: 'name COLLATE NOCASE');
    return [for (final r in rows) Shelf(id: r['id'] as int, name: r['name'] as String)];
  }

  Future<Map<int, Set<String>>> loadShelfBooks() async {
    final result = <int, Set<String>>{};
    for (final r in await _db.query('shelf_books')) {
      (result[r['shelf_id'] as int] ??= {}).add(r['path'] as String);
    }
    return result;
  }

  Future<int> createShelf(String name) =>
      _db.insert('shelves', {'name': name, 'created_at': DateTime.now().millisecondsSinceEpoch});

  Future<void> renameShelf(int id, String name) =>
      _db.update('shelves', {'name': name}, where: 'id = ?', whereArgs: [id]);

  Future<void> deleteShelf(int id) => _db.delete('shelves', where: 'id = ?', whereArgs: [id]);

  Future<void> setInShelf(int shelfId, String path, bool inShelf) => inShelf
      ? _db.insert('shelf_books', {'shelf_id': shelfId, 'path': path}, conflictAlgorithm: ConflictAlgorithm.ignore)
      : _db.delete('shelf_books', where: 'shelf_id = ? AND path = ?', whereArgs: [shelfId, path]);

  // --- One-time migration from the SharedPreferences storage used before SQLite ---

  static const _legacyBooksKey = 'library_books';

  /// Moves books, progress and bookmarks out of SharedPreferences, then deletes
  /// those keys. Old highlights are dropped: they were keyed by epub_view
  /// paragraph index, which the epub.js reader can't map to a position.
  Future<void> importLegacyPrefs(SharedPreferences prefs) async {
    final legacyKeys = prefs.getKeys().where((k) =>
        k == _legacyBooksKey ||
        k.startsWith('library_progress:') ||
        k.startsWith('library_opened:') ||
        k.startsWith('library_bookmarks:') ||
        k.startsWith('library_highlights:'));
    if (legacyKeys.isEmpty) return;

    final books = <BookFile>[];
    for (final json in prefs.getStringList(_legacyBooksKey) ?? const <String>[]) {
      try {
        books.add(BookFile.fromJson(jsonDecode(json) as Map<String, dynamic>));
      } catch (_) {}
    }
    await upsertBooks(books);

    for (final key in legacyKeys.toList()) {
      final value = prefs.get(key);
      if (key.startsWith('library_progress:locator:') && value is String) {
        await _setProgress(key.substring('library_progress:locator:'.length), {'locator': value});
      } else if (key.startsWith('library_progress:fraction:') && value is double) {
        await setFraction(key.substring('library_progress:fraction:'.length), value);
      } else if (key.startsWith('library_progress:') && value is int) {
        await _setProgress(key.substring('library_progress:'.length), {'page': value});
      } else if (key.startsWith('library_opened:') && value is int) {
        await setOpenedAt(key.substring('library_opened:'.length), value);
      } else if (key.startsWith('library_bookmarks:') && value is String) {
        final path = key.substring('library_bookmarks:'.length);
        try {
          for (final b in (jsonDecode(value) as List).cast<Map<String, dynamic>>()) {
            await addBookmark(path, Bookmark.fromJson(b));
          }
        } catch (_) {}
      }
      await prefs.remove(key);
    }
  }
}
