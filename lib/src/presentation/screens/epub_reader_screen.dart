import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../domain/controllers/library_controller.dart';
import '../../domain/models/book_file.dart';
import '../../domain/models/highlight.dart';
import '../../domain/models/reader_settings.dart';
import '../layout/responsive.dart';
import '../localization/app_strings.dart';
import '../onboarding/feature_tours.dart';
import '../theme/eink_theme.dart';
import '../theme/reader_theme_colors.dart';
import '../widgets/reader_widgets.dart';

/// EPUB reader on epub.js (via flutter_epub_viewer): real pages, CFI positions,
/// text-selection highlights, search, and read-aloud.
class EpubReaderScreen extends StatefulWidget {
  const EpubReaderScreen({
    super.key,
    required this.book,
    required this.libraryController,
  });

  final BookFile book;
  final LibraryController libraryController;

  @override
  State<EpubReaderScreen> createState() => _EpubReaderScreenState();
}

class _EpubReaderScreenState extends State<EpubReaderScreen> with ReaderBehavior {
  final _controller = EpubController();
  final _tts = FlutterTts();
  File? _file;
  String? _initialCfi;
  String? _initialLocations;
  bool _hasError = false;
  bool _loaded = false;
  EpubLocation? _location;
  List<Highlight> _highlights = [];
  late ReaderSettings _applied;

  // Last text selection, for the "Highlight" context-menu actions.
  ({String text, String cfi})? _selection;

  // Tap detection from the WebView's normalized touch events.
  ({double x, double y, DateTime at})? _touchDown;

  // Read-aloud state; [_speechRun] invalidates a page's speech when the page changes.
  bool _speaking = false;
  int _speechRun = 0;

  String get _path => widget.book.path;

  @override
  LibraryController get libraryController => widget.libraryController;

  @override
  void initState() {
    super.initState();
    _applied = libraryController.readerSettings;
    libraryController.addListener(_applySettings);
    _open();
  }

  Future<void> _open() async {
    try {
      final file = await libraryController.access.localFile(widget.book);
      _initialCfi = await libraryController.getLocator(_path);
      _initialLocations = await libraryController.getLocations(_path);
      _highlights = await libraryController.getHighlights(_path);
      if (!mounted) return;
      setState(() => _file = file);
      maybeShowTour(context, libraryController, TourIds.epubReader, epubReaderTour);
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  // --- Settings applied live to the WebView ---

  EpubTheme _theme(ReaderSettings s) {
    final colors = ReaderThemeColors.from(s.theme);
    final family = s.font == ReaderFont.serif
        ? 'Georgia, "Noto Serif", "Times New Roman", serif'
        : 'Roboto, "Noto Sans", "Helvetica Neue", Arial, sans-serif';
    final css = {'font-family': '$family !important', 'line-height': '${s.lineHeight} !important'};
    return EpubTheme.custom(
      backgroundDecoration: BoxDecoration(color: colors.background),
      foregroundColor: colors.text,
      customCss: {'body': css, 'p': css, 'li': css, 'blockquote': css},
    );
  }

  void _applySettings() {
    final s = libraryController.readerSettings;
    if (!_loaded) {
      _applied = s;
      return;
    }
    if (s.fontSize != _applied.fontSize) _controller.setFontSize(fontSize: s.fontSize);
    if (s.theme != _applied.theme || s.font != _applied.font || s.lineHeight != _applied.lineHeight) {
      _controller.updateTheme(theme: _theme(s));
    }
    if (s.ttsRate != _applied.ttsRate) _tts.setSpeechRate(s.ttsRate);
    _applied = s;
  }

  // --- Page turns & taps ---

  @override
  void turnPage(int direction) => direction > 0 ? _controller.next() : _controller.prev();

  void _onTouchDown(double x, double y) => _touchDown = (x: x, y: y, at: DateTime.now());

  void _onTouchUp(double x, double y) {
    final down = _touchDown;
    _touchDown = null;
    if (down == null || _selection != null) return;
    // A short touch that barely moved is a tap; swipes and long-press selections are not.
    final moved = (x - down.x).abs() > 0.03 || (y - down.y).abs() > 0.03;
    final long = DateTime.now().difference(down.at) > const Duration(milliseconds: 350);
    if (!moved && !long) handleTap(x);
  }

  void _onRelocated(EpubLocation location) {
    final pageChanged = _location?.startCfi != location.startCfi;
    _location = location;
    libraryController.setLocator(_path, location.startCfi, fraction: location.progress);
    if (!pageChanged) return;
    onPageTurned();
    if (_speaking) _speakCurrentPage();
  }

  void _onLoaded() {
    _loaded = true;
    _applySettings();
    for (final h in _highlights) {
      _controller.addHighlight(cfi: h.cfi, color: EInkTheme.highlight, opacity: 0.4);
    }
    _tts.setSpeechRate(_applied.ttsRate);
  }

  // --- Read aloud ---

  Future<void> _toggleReadAloud() async {
    if (_speaking) {
      _stopReadAloud();
      return;
    }
    setState(() => _speaking = true);
    await _tts.awaitSpeakCompletion(true);
    try {
      final language = (await _controller.getMetadata()).language;
      if (language != null && language.isNotEmpty) await _tts.setLanguage(language);
    } catch (_) {
      // Keep the engine's default voice.
    }
    _speakCurrentPage();
  }

  void _stopReadAloud() {
    _speechRun++;
    _tts.stop();
    if (mounted) setState(() => _speaking = false);
  }

  /// Speaks the visible page, then turns the page; [_onRelocated] continues on the next one.
  Future<void> _speakCurrentPage() async {
    final run = ++_speechRun;
    await _tts.stop();
    final text = (await _controller.extractCurrentPageText()).text?.trim() ?? '';
    if (run != _speechRun || !_speaking) return;
    if (text.isNotEmpty) {
      final result = await _tts.speak(text);
      if (result != 1) {
        _stopReadAloud();
        if (mounted) _showMessage(AppStrings.of(context).ttsUnavailable);
        return;
      }
    }
    if (run != _speechRun || !_speaking || !mounted) return;
    if ((_location?.progress ?? 0) >= 0.999) {
      _stopReadAloud();
    } else {
      _controller.next();
    }
  }

  void _showMessage(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // --- Bookmarks ---

  Future<void> _addBookmark() async {
    final location = _location;
    if (location == null) return;
    final strings = AppStrings.of(context);
    String snippet = '';
    try {
      snippet = (await _controller.extractCurrentPageText()).text?.trim() ?? '';
    } catch (_) {}
    if (snippet.length > 60) snippet = '${snippet.substring(0, 60)}…';
    final label = [strings.percentRead(location.progress), if (snippet.isNotEmpty) snippet].join(' · ');
    await libraryController.addBookmark(_path, location.startCfi, label);
    _showMessage(strings.bookmarkAdded);
  }

  Future<void> _showBookmarks() async {
    final bookmarks = await libraryController.getBookmarks(_path);
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (context) => BookmarkList(
        bookmarks: bookmarks,
        onTap: (b) {
          Navigator.pop(context);
          _controller.display(cfi: b.position);
        },
        onDelete: (b) {
          libraryController.removeBookmark(_path, b.position);
          Navigator.pop(context);
        },
      ),
    );
  }

  // --- Highlights & notes ---

  Future<void> _highlightSelection({required bool withNote}) async {
    final selection = _selection;
    if (selection == null) return;
    String note = '';
    if (withNote) {
      final result = await _editNote(selection.text, '');
      if (result == null) return;
      note = result;
    }
    final highlight = Highlight(cfi: selection.cfi, text: selection.text, note: note, createdAt: DateTime.now());
    _controller.addHighlight(cfi: highlight.cfi, color: EInkTheme.highlight, opacity: 0.4);
    _controller.clearSelection();
    await libraryController.saveHighlight(_path, highlight);
    setState(() {
      _highlights = [..._highlights.where((h) => h.cfi != highlight.cfi), highlight];
      _selection = null;
    });
    if (mounted) _showMessage(AppStrings.of(context).highlightSaved);
  }

  /// Returns the edited note, or null if cancelled.
  Future<String?> _editNote(String quote, String initial) {
    final strings = AppStrings.of(context);
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(quote, maxLines: 6, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
              TextField(
                controller: controller,
                autofocus: true,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(labelText: strings.note),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(strings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text(strings.save)),
        ],
      ),
    );
  }

  Future<void> _removeHighlight(Highlight h) async {
    _controller.removeHighlight(cfi: h.cfi);
    await libraryController.removeHighlight(_path, h.cfi);
    if (mounted) setState(() => _highlights = _highlights.where((x) => x.cfi != h.cfi).toList());
  }

  Future<void> _editHighlightNote(Highlight h) async {
    final note = await _editNote(h.text, h.note);
    if (note == null) return;
    final updated = h.copyWith(note: note);
    await libraryController.saveHighlight(_path, updated);
    if (mounted) setState(() => _highlights = [for (final x in _highlights) x.cfi == h.cfi ? updated : x]);
  }

  void _onAnnotationClicked(String cfi, Map<String, dynamic>? _) {
    final h = _highlights.where((x) => x.cfi == cfi).firstOrNull;
    if (h != null) _showHighlightActions(h);
  }

  void _showHighlightActions(Highlight h) {
    final strings = AppStrings.of(context);
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(h.text, maxLines: 4, overflow: TextOverflow.ellipsis),
              subtitle: h.note.isEmpty ? null : Text(h.note),
            ),
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: Text(strings.note),
              onTap: () {
                Navigator.pop(context);
                _editHighlightNote(h);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(strings.delete),
              onTap: () {
                Navigator.pop(context);
                _removeHighlight(h);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showHighlights() {
    final strings = AppStrings.of(context);
    showModalBottomSheet(
      context: context,
      builder: (context) {
        if (_highlights.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: Text(strings.noHighlights, textAlign: TextAlign.center)),
          );
        }
        return ListView.builder(
          shrinkWrap: true,
          itemCount: _highlights.length,
          itemBuilder: (context, index) {
            final h = _highlights[index];
            return ListTile(
              leading: Icon(h.note.isEmpty ? Icons.format_quote : Icons.sticky_note_2_outlined),
              title: Text(h.text, maxLines: 3, overflow: TextOverflow.ellipsis),
              subtitle: h.note.isEmpty ? null : Text(h.note),
              trailing: IconButton(
                icon: const Icon(Icons.more_vert),
                onPressed: () {
                  Navigator.pop(context);
                  _showHighlightActions(h);
                },
              ),
              onTap: () {
                Navigator.pop(context);
                _controller.display(cfi: h.cfi);
              },
            );
          },
        );
      },
    );
  }

  // --- Table of contents ---

  void _showToc() {
    final strings = AppStrings.of(context);
    final entries = <({EpubChapter chapter, int depth})>[];
    void walk(List<EpubChapter> chapters, int depth) {
      for (final c in chapters) {
        entries.add((chapter: c, depth: depth));
        walk(c.subitems, depth + 1);
      }
    }

    walk(_controller.getChapters(), 0);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (context, scroll) => ListView.builder(
          controller: scroll,
          itemCount: entries.length,
          itemBuilder: (context, i) {
            final e = entries[i];
            return ListTile(
              dense: true,
              contentPadding: EdgeInsetsDirectional.only(start: 16.0 + 16 * e.depth, end: 16),
              title: Text(
                e.chapter.title.trim().isEmpty ? strings.untitled : e.chapter.title.trim(),
                style: TextStyle(fontWeight: e.depth == 0 ? FontWeight.bold : FontWeight.normal),
              ),
              onTap: () {
                Navigator.pop(context);
                _controller.display(cfi: e.chapter.href);
              },
            );
          },
        ),
      ),
    );
  }

  // --- Search ---

  Future<void> _showSearch() async {
    final strings = AppStrings.of(context);
    final cfi = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _SearchSheet(controller: _controller, strings: strings),
    );
    if (cfi != null) _controller.display(cfi: cfi);
  }

  @override
  void dispose() {
    libraryController.removeListener(_applySettings);
    _speechRun++;
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) return ReaderErrorView(title: widget.book.title);
    final file = _file;
    if (file == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return ListenableBuilder(
      listenable: libraryController,
      builder: (context, _) {
        final settings = libraryController.readerSettings;
        final colors = ReaderThemeColors.from(settings.theme);
        final strings = AppStrings.of(context);

        return Scaffold(
          backgroundColor: colors.background,
          appBar: isImmersive
              ? null
              : AppBar(
                  backgroundColor: colors.background,
                  foregroundColor: colors.text,
                  title: Text(widget.book.title, style: const TextStyle(fontSize: 16)),
                  bottom: ReaderToolbar(
                    children: [
                      IconButton(
                        key: TourKeys.readerSearch,
                        icon: const Icon(Icons.search),
                        onPressed: _showSearch,
                        tooltip: strings.search,
                      ),
                      IconButton(
                        key: TourKeys.readerToc,
                        icon: const Icon(Icons.toc),
                        onPressed: _showToc,
                        tooltip: strings.tableOfContents,
                      ),
                      IconButton(
                        key: TourKeys.readerSettings,
                        icon: const Icon(Icons.text_fields),
                        onPressed: () => showReaderSettingsSheet(context, libraryController),
                        tooltip: strings.readingSettings,
                      ),
                      IconButton(
                        key: TourKeys.readerReadAloud,
                        icon: Icon(_speaking ? Icons.stop_circle_outlined : Icons.record_voice_over_outlined),
                        onPressed: _toggleReadAloud,
                        tooltip: _speaking ? strings.stopReading : strings.readAloud,
                      ),
                      IconButton(
                        key: TourKeys.readerBookmark,
                        icon: const Icon(Icons.bookmark_add_outlined),
                        onPressed: _addBookmark,
                        tooltip: strings.addBookmark,
                      ),
                      IconButton(
                        icon: const Icon(Icons.bookmarks_outlined),
                        onPressed: _showBookmarks,
                        tooltip: strings.bookmarks,
                      ),
                      IconButton(
                        key: TourKeys.readerHighlights,
                        icon: const Icon(Icons.border_color_outlined),
                        onPressed: _showHighlights,
                        tooltip: strings.highlights,
                      ),
                    ],
                  ),
                ),
          body: SafeArea(
            child: withRefreshOverlay(
              Padding(
                // Margin applied outside the WebView so epub.js pagination stays intact.
                padding: EdgeInsets.symmetric(horizontal: settings.margin),
                child: EpubViewer(
                  epubController: _controller,
                  epubSource: EpubSource.fromFile(file),
                  initialCfi: _initialCfi,
                  initialLocations: _initialLocations,
                  onLocationsGenerated: (locations) => libraryController.setLocations(_path, locations),
                  displaySettings: EpubDisplaySettings(
                    flow: EpubFlow.paginated,
                    snap: true,
                    useSnapAnimationAndroid: false,
                    // A vertical hinge/fold splits the screen like an open book: one page per side.
                    spread: hasVerticalHinge(context) ? EpubSpread.always : EpubSpread.auto,
                    fontSize: _applied.fontSize.round(),
                    theme: _theme(_applied),
                  ),
                  onEpubLoaded: _onLoaded,
                  onLoadError: (_) => setState(() => _hasError = true),
                  onRelocated: _onRelocated,
                  onTouchDown: _onTouchDown,
                  onTouchUp: _onTouchUp,
                  onSelection: (text, cfi, _, _) => _selection = (text: text, cfi: cfi),
                  onDeselection: () => _selection = null,
                  onAnnotationClicked: _onAnnotationClicked,
                  selectionContextMenu: EpubContextMenu(
                    items: [
                      EpubContextMenuItem(
                        id: 1,
                        title: strings.highlight,
                        action: () => _highlightSelection(withNote: false),
                      ),
                      EpubContextMenuItem(
                        id: 2,
                        title: strings.highlightWithNote,
                        action: () => _highlightSelection(withNote: true),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SearchSheet extends StatefulWidget {
  const _SearchSheet({required this.controller, required this.strings});

  final EpubController controller;
  final AppStrings strings;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  List<EpubSearchResult>? _results;
  bool _searching = false;

  Future<void> _search(String query) async {
    if (query.trim().isEmpty) return;
    setState(() => _searching = true);
    List<EpubSearchResult> results;
    try {
      results = await widget.controller.search(query: query.trim());
    } catch (_) {
      results = const [];
    }
    if (mounted) {
      setState(() {
        _results = results;
        _searching = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(hintText: widget.strings.searchInBook, prefixIcon: const Icon(Icons.search)),
                onSubmitted: _search,
              ),
            ),
            if (_searching) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: results == null
                  ? const SizedBox.shrink()
                  : results.isEmpty
                      ? Center(child: Text(widget.strings.noSearchResults))
                      : ListView.builder(
                          itemCount: results.length,
                          itemBuilder: (context, i) => ListTile(
                            title: Text(results[i].excerpt.trim(), maxLines: 3, overflow: TextOverflow.ellipsis),
                            onTap: () => Navigator.pop(context, results[i].cfi),
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
