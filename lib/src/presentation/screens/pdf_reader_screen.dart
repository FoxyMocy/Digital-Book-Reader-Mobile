import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../../domain/controllers/library_controller.dart';
import '../../domain/models/book_file.dart';
import '../localization/app_strings.dart';
import '../onboarding/feature_tours.dart';
import '../theme/reader_theme_colors.dart';
import '../widgets/reader_widgets.dart';

class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({super.key, required this.book, required this.libraryController});

  final BookFile book;
  final LibraryController libraryController;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> with ReaderBehavior {
  PdfDocument? _document;

  /// Exactly one of these is set, depending on [ReaderSettings.pdfPageMode].
  PdfControllerPinch? _pinch;
  PdfController? _paged;
  bool _hasError = false;

  BasePdfController get _controller => (_paged ?? _pinch)!;

  @override
  LibraryController get libraryController => widget.libraryController;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final page = await widget.libraryController.getProgress(widget.book.path);
      final file = await widget.libraryController.access.localFile(widget.book);
      final document = await PdfDocument.openFile(file.path);
      if (!mounted) {
        document.close();
        return;
      }
      _document = document;
      setState(() => _createController(page));
      maybeShowTour(context, widget.libraryController, TourIds.pdfReader, pdfReaderTour);
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  void _createController(int page) {
    final document = _document!;
    final initialPage = page.clamp(1, document.pagesCount);
    if (widget.libraryController.readerSettings.pdfPageMode) {
      _paged = PdfController(document: Future.value(document), initialPage: initialPage);
    } else {
      _pinch = PdfControllerPinch(document: Future.value(document), initialPage: initialPage);
    }
  }

  /// Swaps pinch/page view when the setting changes while reading, keeping the page.
  void _syncMode() {
    final wantPaged = widget.libraryController.readerSettings.pdfPageMode;
    if (_document == null || wantPaged == (_paged != null)) return;
    final page = _controller.page;
    final old = (_paged, _pinch);
    _paged = null;
    _pinch = null;
    _createController(page);
    // Dispose after the old view has left the tree.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      old.$1?.dispose();
      old.$2?.dispose();
    });
  }

  // pdfx's pinch jumpToPage(n) lands on page n+1, so go through animateToPage (1-based).
  void _goToPage(int page) {
    final total = _controller.pagesCount ?? 1;
    if (page < 1 || page > total) return;
    if (_paged != null) {
      _paged!.jumpToPage(page);
    } else {
      _pinch!.animateToPage(pageNumber: page, duration: Duration.zero, curve: Curves.linear);
    }
  }

  @override
  void turnPage(int direction) => _goToPage(_controller.page + direction);

  void _onPageChanged(int page) {
    widget.libraryController.setProgress(widget.book.path, page, total: _controller.pagesCount);
    onPageTurned();
  }

  // --- Bookmarks ---

  Future<void> _addBookmark() async {
    final page = _controller.page;
    final strings = AppStrings.of(context);
    await widget.libraryController.addBookmark(widget.book.path, page.toString(), strings.page(page));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(strings.bookmarkAdded)));
    }
  }

  Future<void> _showBookmarks() async {
    final bookmarks = await widget.libraryController.getBookmarks(widget.book.path);
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      builder: (context) => BookmarkList(
        bookmarks: bookmarks,
        onTap: (b) {
          Navigator.pop(context);
          _goToPage(int.parse(b.position));
        },
        onDelete: (b) {
          widget.libraryController.removeBookmark(widget.book.path, b.position);
          Navigator.pop(context);
        },
      ),
    );
  }

  // --- Jump to page ---

  Future<void> _showJumpToPage(int totalPages) async {
    final controller = TextEditingController();
    final strings = AppStrings.of(context);
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.jumpToPage),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(hintText: '1 – $totalPages'),
          onSubmitted: (v) => Navigator.pop(context, int.tryParse(v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(strings.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(context, int.tryParse(controller.text)),
            child: Text(strings.jump),
          ),
        ],
      ),
    );
    if (result != null) _goToPage(result);
  }

  @override
  void dispose() {
    _pinch?.dispose();
    _paged?.dispose();
    // The viewers never close the document themselves.
    _document?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) return ReaderErrorView(title: widget.book.title);
    if (_document == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return ListenableBuilder(
      listenable: widget.libraryController,
      builder: (context, _) {
        _syncMode();
        final colors = ReaderThemeColors.from(widget.libraryController.readerSettings.theme);
        final strings = AppStrings.of(context);
        final background = BoxDecoration(color: colors.background);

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
                      ValueListenableBuilder<int>(
                        key: TourKeys.readerPage,
                        valueListenable: _controller.pageListenable,
                        builder: (context, page, _) => TextButton(
                          onPressed: () => _showJumpToPage(_controller.pagesCount ?? 1),
                          child: Text(strings.pageOf(page, _controller.pagesCount ?? page)),
                        ),
                      ),
                      IconButton(
                        key: TourKeys.readerSettings,
                        icon: const Icon(Icons.text_fields),
                        onPressed: () => showReaderSettingsSheet(context, widget.libraryController),
                        tooltip: strings.readingSettings,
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
                    ],
                  ),
                ),
          body: SafeArea(
            child: withRefreshOverlay(
              LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                  onTapUp: (details) => handleTapUp(details, constraints.maxWidth),
                  child: _paged != null
                      ? PdfView(
                          key: const ValueKey('paged'),
                          controller: _paged!,
                          backgroundDecoration: background,
                          onPageChanged: _onPageChanged,
                        )
                      : PdfViewPinch(
                          key: const ValueKey('pinch'),
                          controller: _pinch!,
                          backgroundDecoration: background,
                          onPageChanged: _onPageChanged,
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
