import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:saf_util/saf_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/library_database.dart';
import '../models/book_file.dart';
import '../models/bookmark.dart';
import '../models/highlight.dart';
import '../models/reader_settings.dart';
import '../models/shelf.dart';
import '../services/book_access.dart';
import '../services/book_metadata_service.dart';
import '../services/local_library_scanner.dart';

enum LibrarySort { title, recent }

class LibraryController extends ChangeNotifier {
  LibraryController({
    LocalLibraryScanner? scanner,
    BookMetadataService? metadata,
    BookAccess? access,
    Future<LibraryDatabase> Function()? openDatabase,
  })  : _scanner = scanner ?? LocalLibraryScanner(),
        _access = access ?? BookAccess(),
        _metadata = metadata ?? BookMetadataService(access: access),
        _openDatabase = openDatabase ?? LibraryDatabase.open;

  final LocalLibraryScanner _scanner;
  final BookAccess _access;
  final BookMetadataService _metadata;
  final Future<LibraryDatabase> Function() _openDatabase;
  late final LibraryDatabase _db;

  final List<String> _sources = [];
  final List<BookFile> _books = [];
  final Map<String, double> _fractions = {};
  final Map<String, int> _openedAt = {};
  final List<Shelf> _shelves = [];
  final Map<int, Set<String>> _shelfBooks = {};
  final Set<String> _toursSeen = {};
  bool _isScanning = false;
  bool _isInitialized = false;
  bool _isLoadingMetadata = false;
  Future<void>? _staleCheck;
  Future<void>? _metadataRun;
  ReaderSettings _readerSettings = const ReaderSettings();
  String? _lastReadPath;
  bool _isGridView = false;
  String _filter = 'all';
  int? _shelfFilter;
  String _query = '';
  LibrarySort _sort = LibrarySort.title;

  static const _sourcesKey = 'library_sources';
  static const _themeKey = 'reader_theme';
  static const _fontSizeKey = 'reader_font_size';
  static const _lineHeightKey = 'reader_line_height';
  static const _localeKey = 'reader_locale';
  static const _fontKey = 'reader_font';
  static const _marginKey = 'reader_margin';
  static const _pdfPageModeKey = 'reader_pdf_page_mode';
  static const _refreshEveryKey = 'reader_refresh_every';
  static const _ttsRateKey = 'reader_tts_rate';
  static const _lastReadKey = 'library_last_read';
  static const _viewModeKey = 'library_is_grid_view';
  static const _sortKey = 'library_sort';
  static const _tourPrefix = 'tour_seen_';

  List<String> get sources => List.unmodifiable(_sources);
  List<BookFile> get books => List.unmodifiable(_books);
  List<Shelf> get shelves => List.unmodifiable(_shelves);
  bool get isScanning => _isScanning;
  bool get isInitialized => _isInitialized;
  ReaderSettings get readerSettings => _readerSettings;
  BookFile? get lastReadBook => _bookAt(_lastReadPath);
  bool get isGridView => _isGridView;
  String get filter => _filter;
  int? get shelfFilter => _shelfFilter;
  String get query => _query;
  LibrarySort get sort => _sort;
  BookAccess get access => _access;

  /// Reading progress 0..1, or null if the book was never opened.
  double? progressOf(String path) => _fractions[path];

  BookFile? _bookAt(String? path) {
    if (path == null) return null;
    for (final b in _books) {
      if (b.path == path) return b;
    }
    return null;
  }

  void toggleViewMode() {
    _isGridView = !_isGridView;
    SharedPreferences.getInstance().then((prefs) => prefs.setBool(_viewModeKey, _isGridView));
    notifyListeners();
  }

  void setFilter(String value) {
    if (value != 'all' && value != 'epub' && value != 'pdf') return;
    if (_filter == value) return;
    _filter = value;
    notifyListeners();
  }

  /// Show only books on shelf [id]; null shows every book.
  void setShelfFilter(int? id) {
    if (_shelfFilter == id) return;
    _shelfFilter = id;
    notifyListeners();
  }

  void setQuery(String value) {
    if (_query == value) return;
    _query = value;
    notifyListeners();
  }

  void setSort(LibrarySort value) {
    if (_sort == value) return;
    _sort = value;
    SharedPreferences.getInstance().then((prefs) => prefs.setString(_sortKey, value.name));
    notifyListeners();
  }

  List<BookFile> get filteredBooks {
    final q = _query.trim().toLowerCase();
    final shelf = _shelfFilter == null ? null : (_shelfBooks[_shelfFilter] ?? const <String>{});
    final result = _books.where((b) {
      if (_filter == 'epub' && b.format != BookFormat.epub) return false;
      if (_filter == 'pdf' && b.format != BookFormat.pdf) return false;
      if (shelf != null && !shelf.contains(b.path)) return false;
      if (q.isEmpty) return true;
      return b.title.toLowerCase().contains(q) || (b.author?.toLowerCase().contains(q) ?? false);
    }).toList();
    if (_sort == LibrarySort.recent) {
      // Most recently opened first; never-opened books keep title order at the end (sort is stable).
      result.sort((a, b) => (_openedAt[b.path] ?? 0).compareTo(_openedAt[a.path] ?? 0));
    }
    return result;
  }

  int booksCountForSource(String source) {
    return _books.where((b) => _isInSource(b.path, source)).length;
  }

  // Plain startsWith would make "/books" also match "/books2/x.epub".
  // SAF children of a tree URI look like "<tree uri>/document/...", so '/' works there too.
  static bool _isInSource(String path, String source) {
    final sep = BookAccess.isContentUri(source) ? '/' : Platform.pathSeparator;
    final dir = source.endsWith(sep) ? source : '$source$sep';
    return path.startsWith(dir);
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _db = await _openDatabase();
    await _db.importLegacyPrefs(prefs);

    _sources.addAll(prefs.getStringList(_sourcesKey) ?? const []);
    _books.addAll(await _db.loadBooks());
    for (final p in await _db.loadProgressSummary()) {
      if (p.fraction != null) _fractions[p.path] = p.fraction!;
      if (p.openedAt != null) _openedAt[p.path] = p.openedAt!;
    }
    _shelves.addAll(await _db.loadShelves());
    _shelfBooks.addAll(await _db.loadShelfBooks());

    const defaults = ReaderSettings();
    final themeName = prefs.getString(_themeKey);
    final fontName = prefs.getString(_fontKey);
    _readerSettings = ReaderSettings(
      theme: ReaderThemePreset.values.firstWhere(
        (theme) => theme.name == themeName,
        orElse: () => ReaderThemePreset.paper,
      ),
      fontSize: prefs.getDouble(_fontSizeKey) ?? defaults.fontSize,
      lineHeight: prefs.getDouble(_lineHeightKey) ?? defaults.lineHeight,
      localeCode: prefs.getString(_localeKey) ?? defaults.localeCode,
      font: ReaderFont.values.firstWhere((f) => f.name == fontName, orElse: () => defaults.font),
      margin: prefs.getDouble(_marginKey) ?? defaults.margin,
      pdfPageMode: prefs.getBool(_pdfPageModeKey) ?? defaults.pdfPageMode,
      refreshEvery: prefs.getInt(_refreshEveryKey) ?? defaults.refreshEvery,
      ttsRate: prefs.getDouble(_ttsRateKey) ?? defaults.ttsRate,
    );

    _isGridView = prefs.getBool(_viewModeKey) ?? false;
    final sortName = prefs.getString(_sortKey);
    _sort = LibrarySort.values.firstWhere((s) => s.name == sortName, orElse: () => LibrarySort.title);
    _lastReadPath = prefs.getString(_lastReadKey);
    _toursSeen.addAll([
      for (final k in prefs.getKeys())
        if (k.startsWith(_tourPrefix) && prefs.getBool(k) == true) k.substring(_tourPrefix.length),
    ]);

    _isInitialized = true;
    notifyListeners();

    // Clean up stale files and fill in titles/covers in background without blocking UI
    _staleCheck = _verifyStaleFiles().then((changed) async {
      if (changed) {
        await _db.replaceBooks(_books);
        notifyListeners();
      }
      _loadMissingMetadata();
    });
  }

  /// Returns the number of books found in all folders, or null if [path] was already a source.
  Future<int?> addSource(String path) async {
    if (_sources.contains(path)) return null;
    _sources.add(path);
    await _saveSources();
    notifyListeners();
    return scan();
  }

  /// Adds local files directly (desktop / tests). Returns how many new books were added.
  Future<int> addDirectFiles(List<String> paths) async {
    final picked = <BookFile>[];
    for (final path in paths) {
      final file = File(path);
      if (!await file.exists()) continue;
      final book = LocalLibraryScanner.bookFor(
        path: path,
        name: path.split(Platform.pathSeparator).last,
        modifiedAt: (await file.stat()).modified,
      );
      if (book != null) picked.add(book);
    }
    return addBooks(picked);
  }

  /// Adds individually picked books (local or SAF). Returns how many were new.
  Future<int> addBooks(List<BookFile> picked) async {
    final added = [
      for (final b in picked)
        if (!_books.any((x) => x.path == b.path)) b,
    ];
    if (added.isEmpty) return 0;
    _books.addAll(added);
    _sortBooks();
    await _db.upsertBooks(added);
    notifyListeners();
    _loadMissingMetadata();
    return added.length;
  }

  Future<void> removeSource(String path) async {
    _sources.remove(path);
    await _saveSources();
    if (BookAccess.isContentUri(path)) {
      try {
        await SafUtil().releasePersistedPermission(path);
      } catch (e) {
        debugPrint('SAF release failed for $path: $e');
      }
    }

    final originalCount = _books.length;
    _books.removeWhere((b) => _isInSource(b.path, path));
    if (_books.length != originalCount) {
      await _db.replaceBooks(_books);
    }

    notifyListeners();
    // Scan unneeded if we just removed books from memory.
  }

  /// Returns the number of books found in source folders.
  Future<int> scan() async {
    _isScanning = true;
    notifyListeners();
    try {
      return await _scan();
    } finally {
      _isScanning = false;
      notifyListeners();
      _loadMissingMetadata();
    }
  }

  Future<int> _scan() async {
    final scannedBooks = await _scanner.scanDirectories(_sources);

    // Keep metadata already loaded for files that did not change.
    final previous = {for (final b in _books) b.path: b};
    final merged = [
      for (final b in scannedBooks)
        if (previous[b.path] case final old? when old.modifiedAt == b.modifiedAt) old else b,
    ];

    // Merge manual direct files + scanned files
    final validManual = _books.where((b) => !_sources.any((s) => _isInSource(b.path, s))).toList();

    _books
      ..clear()
      ..addAll(merged)
      ..addAll(validManual);

    // Dedupe
    final seen = <String>{};
    _books.retainWhere((b) => seen.add(b.path));

    _sortBooks();

    await _db.replaceBooks(_books);
    return scannedBooks.length;
  }

  void _sortBooks() => _books.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  /// Reads real title/author/cover for books that don't have them yet, one at a time.
  void _loadMissingMetadata() {
    if (_isLoadingMetadata) return;
    _metadataRun = _runMetadataLoad();
  }

  Future<void> _runMetadataLoad() async {
    _isLoadingMetadata = true;
    try {
      var updated = 0;
      while (true) {
        final i = _books.indexWhere((b) => !b.metadataLoaded);
        if (i == -1) break;
        final book = _books[i];
        final loaded = await _metadata.load(book);
        // The list may have changed while loading; replace by path.
        final j = _books.indexWhere((b) => b.path == book.path);
        if (j == -1) continue;
        _books[j] = loaded;
        await _db.upsertBooks([loaded]);
        if (++updated % 10 == 0) notifyListeners();
      }
      if (updated > 0) {
        _sortBooks();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('METADATA ERROR: $e');
    } finally {
      _isLoadingMetadata = false;
    }
  }

  Future<void> _saveSources() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_sourcesKey, _sources);
  }

  // --- Progress (never notifies; the library refreshes in [readerClosed]) ---

  Future<int> getProgress(String path) async => await _db.getPage(path) ?? 1;

  Future<void> setProgress(String path, int page, {int? total}) async {
    final fraction = (total != null && total > 0) ? (page / total).clamp(0.0, 1.0) : null;
    if (fraction != null) _fractions[path] = fraction;
    await _db.setPage(path, page, fraction);
  }

  Future<String?> getLocator(String path) => _db.getLocator(path);

  Future<void> setLocator(String path, String locator, {double? fraction}) async {
    final value = fraction?.clamp(0.0, 1.0);
    if (value != null) _fractions[path] = value;
    await _db.setLocator(path, locator, value);
  }

  Future<void> setFraction(String path, double fraction) async {
    final value = fraction.clamp(0.0, 1.0);
    _fractions[path] = value;
    await _db.setFraction(path, value);
  }

  /// Cached epub.js page locations; generating them for a large book takes a while.
  Future<String?> getLocations(String path) => _db.getLocations(path);
  Future<void> setLocations(String path, String locations) => _db.setLocations(path, locations);

  /// Marks [book] as last read. Called once when a book is opened, so progress
  /// saves while reading never notify listeners (no rebuilds mid-scroll).
  Future<void> markOpened(BookFile book) async {
    _lastReadPath = book.path;
    final now = DateTime.now().millisecondsSinceEpoch;
    _openedAt[book.path] = now;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastReadKey, book.path);
    await _db.setOpenedAt(book.path, now);
  }

  /// Refreshes the library (progress bars) after the reader closes.
  void readerClosed() => notifyListeners();

  // --- Bookmarks ---

  Future<List<Bookmark>> getBookmarks(String path) => _db.getBookmarks(path);

  Future<void> addBookmark(String path, String position, String label) =>
      _db.addBookmark(path, Bookmark(position: position, label: label, createdAt: DateTime.now()));

  Future<void> removeBookmark(String path, String position) => _db.removeBookmark(path, position);

  // --- Highlights ---

  Future<List<Highlight>> getHighlights(String path) => _db.getHighlights(path);
  Future<void> saveHighlight(String path, Highlight highlight) => _db.saveHighlight(path, highlight);
  Future<void> removeHighlight(String path, String cfi) => _db.removeHighlight(path, cfi);

  // --- Shelves ---

  int booksOnShelf(int shelfId) => _shelfBooks[shelfId]?.length ?? 0;

  bool isOnShelf(int shelfId, String path) => _shelfBooks[shelfId]?.contains(path) ?? false;

  Future<int?> createShelf(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final id = await _db.createShelf(trimmed);
    _shelves
      ..add(Shelf(id: id, name: trimmed))
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    notifyListeners();
    return id;
  }

  Future<void> renameShelf(int id, String name) async {
    final trimmed = name.trim();
    final i = _shelves.indexWhere((s) => s.id == id);
    if (trimmed.isEmpty || i == -1) return;
    _shelves[i] = Shelf(id: id, name: trimmed);
    await _db.renameShelf(id, trimmed);
    notifyListeners();
  }

  Future<void> deleteShelf(int id) async {
    _shelves.removeWhere((s) => s.id == id);
    _shelfBooks.remove(id);
    if (_shelfFilter == id) _shelfFilter = null;
    await _db.deleteShelf(id);
    notifyListeners();
  }

  Future<void> setOnShelf(int shelfId, String path, bool onShelf) async {
    final set = _shelfBooks[shelfId] ??= {};
    if (onShelf ? !set.add(path) : !set.remove(path)) return;
    await _db.setInShelf(shelfId, path, onShelf);
    notifyListeners();
  }

  // --- First-run feature tours ---

  bool isTourSeen(String id) => _toursSeen.contains(id);

  Future<void> markTourSeen(String id) async {
    if (!_toursSeen.add(id)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_tourPrefix$id', true);
  }

  /// Makes every feature tour show again.
  Future<void> resetTours() async {
    final prefs = await SharedPreferences.getInstance();
    for (final id in _toursSeen) {
      await prefs.remove('$_tourPrefix$id');
    }
    _toursSeen.clear();
  }

  Future<void> updateReaderSettings(ReaderSettings settings) async {
    _readerSettings = settings;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, settings.theme.name);
    await prefs.setDouble(_fontSizeKey, settings.fontSize);
    await prefs.setDouble(_lineHeightKey, settings.lineHeight);
    await prefs.setString(_localeKey, settings.localeCode);
    await prefs.setString(_fontKey, settings.font.name);
    await prefs.setDouble(_marginKey, settings.margin);
    await prefs.setBool(_pdfPageModeKey, settings.pdfPageMode);
    await prefs.setInt(_refreshEveryKey, settings.refreshEvery);
    await prefs.setDouble(_ttsRateKey, settings.ttsRate);
  }

  /// Waits for background work (stale-file check, metadata loading) and closes the database.
  Future<void> close() async {
    await _staleCheck;
    while (_isLoadingMetadata) {
      await _metadataRun;
    }
    await _db.close();
  }

  Future<bool> _verifyStaleFiles() async {
    bool changed = false;
    final validBooks = <BookFile>[];
    for (final book in _books) {
      bool exists;
      try {
        exists = await _access.exists(book.path);
      } catch (_) {
        exists = true; // can't check (e.g. SAF hiccup): keep it rather than lose it
      }
      if (exists) {
        validBooks.add(book);
      } else {
        changed = true;
      }
    }
    if (changed) {
      _books.clear();
      _books.addAll(validBooks);
    }
    return changed;
  }
}
