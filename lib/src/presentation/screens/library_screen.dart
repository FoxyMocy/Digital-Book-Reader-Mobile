import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/controllers/library_controller.dart';
import '../../domain/models/book_file.dart';
import '../../domain/models/shelf.dart';
import '../localization/app_strings.dart';
import '../onboarding/feature_tours.dart';
import 'epub_reader_screen.dart';
import 'pdf_reader_screen.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, required this.controller});

  final LibraryController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final books = controller.filteredBooks;
        final textTheme = Theme.of(context).textTheme;
        final lastRead = controller.lastReadBook;
        final strings = AppStrings.of(context);
        final colorScheme = Theme.of(context).colorScheme;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 700;
            // Center the content on tablets / unfolded foldables instead of stretching it edge to edge.
            final hPad = math.max(16.0, (constraints.maxWidth - 1080) / 2);

            final epubCount = controller.books.where((b) => b.format == BookFormat.epub).length;
            final pdfCount = controller.books.length - epubCount;

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
                  sliver: SliverList.list(
                    children: [
                      if (lastRead != null) ...[
                        Card(
                          color: colorScheme.primaryContainer,
                          elevation: 1,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.2)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(width: 64, height: 88, child: _BookCover(book: lastRead)),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        strings.lastRead,
                                        style: textTheme.labelLarge?.copyWith(color: colorScheme.onPrimaryContainer),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        lastRead.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.titleMedium?.copyWith(color: colorScheme.onPrimaryContainer),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _subtitle(strings, lastRead) ?? strings.previousBookHint,
                                        style: textTheme.bodySmall?.copyWith(color: colorScheme.onPrimaryContainer),
                                      ),
                                      const SizedBox(height: 12),
                                      FilledButton(
                                        onPressed: () => _openBook(context, lastRead),
                                        child: Text(strings.continueReading),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: Text(strings.library, style: textTheme.titleLarge, overflow: TextOverflow.ellipsis),
                          ),
                          PopupMenuButton<LibrarySort>(
                            key: TourKeys.librarySort,
                            tooltip: strings.sortBy,
                            icon: const Icon(Icons.sort),
                            initialValue: controller.sort,
                            onSelected: controller.setSort,
                            itemBuilder: (context) => [
                              PopupMenuItem(value: LibrarySort.title, child: Text(strings.sortTitle)),
                              PopupMenuItem(value: LibrarySort.recent, child: Text(strings.sortRecent)),
                            ],
                          ),
                          IconButton(
                            key: TourKeys.libraryView,
                            tooltip: controller.isGridView ? strings.listMode : strings.gridMode,
                            icon: Icon(controller.isGridView ? Icons.view_list : Icons.grid_view),
                            onPressed: controller.toggleViewMode,
                          ),
                        ],
                      ),
                      TextFormField(
                        // Global key: keeps the text when the "last read" card above appears, and is a tour target.
                        key: TourKeys.librarySearch,
                        initialValue: controller.query,
                        onChanged: controller.setQuery,
                        decoration: InputDecoration(
                          hintText: strings.searchBooks,
                          prefixIcon: const Icon(Icons.search),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('${strings.totalBooks}: ${controller.books.length}', style: textTheme.bodyMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text('${strings.all} (${controller.books.length})'),
                            selected: controller.filter == 'all',
                            onSelected: (_) => controller.setFilter('all'),
                          ),
                          ChoiceChip(
                            label: Text('EPUB ($epubCount)'),
                            selected: controller.filter == 'epub',
                            onSelected: (_) => controller.setFilter('epub'),
                          ),
                          ChoiceChip(
                            label: Text('PDF ($pdfCount)'),
                            selected: controller.filter == 'pdf',
                            onSelected: (_) => controller.setFilter('pdf'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _ShelfChips(controller: controller),
                      const SizedBox(height: 12),
                      if (controller.isScanning) const LinearProgressIndicator(minHeight: 2),
                      const SizedBox(height: 12),
                      if (books.isEmpty)
                        Card(
                          child: Padding(padding: const EdgeInsets.all(16), child: Text(strings.noBookInFilter)),
                        ),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 16),
                  sliver: controller.isGridView
                      ? SliverGrid.builder(
                          itemCount: books.length,
                          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: isWide ? 260 : 180,
                            childAspectRatio: 0.6, // book-cover proportions
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                          ),
                          itemBuilder: (context, index) {
                            final book = books[index];
                            final progress = controller.progressOf(book.path);
                            return Card(
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => _openBook(context, book),
                                onLongPress: () => showShelfPicker(context, controller, book),
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Center(child: _BookCover(book: book)),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        book.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.titleSmall,
                                      ),
                                      Text(
                                        book.author ?? book.format.name.toUpperCase(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.labelSmall,
                                      ),
                                      if (progress != null) ...[
                                        const SizedBox(height: 4),
                                        LinearProgressIndicator(value: progress, minHeight: 2),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        )
                      : SliverList.builder(
                          itemCount: books.length,
                          itemBuilder: (context, index) {
                            final book = books[index];
                            return Card(
                              child: ListTile(
                                leading: SizedBox(width: 40, height: 56, child: _BookCover(book: book)),
                                title: Text(book.title),
                                subtitle: Text(_subtitle(strings, book) ?? book.format.name.toUpperCase()),
                                onTap: () => _openBook(context, book),
                                onLongPress: () => showShelfPicker(context, controller, book),
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// "Author · EPUB · 42% read", or null when there is nothing beyond the format.
  String? _subtitle(AppStrings strings, BookFile book) {
    final progress = controller.progressOf(book.path);
    if (book.author == null && progress == null) return null;
    return [
      if (book.author != null) book.author!,
      book.format.name.toUpperCase(),
      if (progress != null) strings.percentRead(progress),
    ].join(' · ');
  }

  Future<void> _openBook(BuildContext context, BookFile book) async {
    controller.markOpened(book);
    final reader = book.format == BookFormat.pdf
        ? PdfReaderScreen(book: book, libraryController: controller)
        : EpubReaderScreen(book: book, libraryController: controller);

    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => reader));
    controller.readerClosed();
  }
}

/// Cached cover image, or a format icon while/when there is none.
class _BookCover extends StatelessWidget {
  const _BookCover({required this.book});

  final BookFile book;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(book.format == BookFormat.epub ? Icons.menu_book : Icons.picture_as_pdf, size: 32);
    final path = book.coverPath;
    if (path == null) return Center(child: icon);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.file(
        File(path),
        fit: BoxFit.cover,
        cacheWidth: 300, // covers are thumbnails; don't decode full-size images
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => Center(child: icon),
      ),
    );
  }
}

/// "All books" plus one chip per shelf; long-press a shelf to rename or delete it.
class _ShelfChips extends StatelessWidget {
  const _ShelfChips({required this.controller});

  final LibraryController controller;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Wrap(
      key: TourKeys.shelves,
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Icon(Icons.shelves, size: 20),
        ChoiceChip(
          label: Text(strings.allBooks),
          selected: controller.shelfFilter == null,
          onSelected: (_) => controller.setShelfFilter(null),
        ),
        for (final shelf in controller.shelves)
          GestureDetector(
            onLongPress: () => _manageShelf(context, shelf),
            child: ChoiceChip(
              label: Text('${shelf.name} (${controller.booksOnShelf(shelf.id)})'),
              selected: controller.shelfFilter == shelf.id,
              onSelected: (_) => controller.setShelfFilter(shelf.id),
            ),
          ),
        ActionChip(
          avatar: const Icon(Icons.add, size: 18),
          label: Text(strings.newShelf),
          onPressed: () async {
            final name = await promptShelfName(context);
            if (name != null) await controller.createShelf(name);
          },
        ),
      ],
    );
  }

  Future<void> _manageShelf(BuildContext context, Shelf shelf) async {
    final strings = AppStrings.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(shelf.name, style: Theme.of(context).textTheme.titleMedium)),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(strings.rename),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(strings.delete),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == 'rename') {
      final name = await promptShelfName(context, initial: shelf.name);
      if (name != null) await controller.renameShelf(shelf.id, name);
    } else if (action == 'delete') {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(strings.deleteShelfTitle(shelf.name)),
          content: Text(strings.deleteShelfMessage),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(strings.cancel)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(strings.delete)),
          ],
        ),
      );
      if (confirm == true) await controller.deleteShelf(shelf.id);
    }
  }
}

/// Asks for a shelf name; null when cancelled or empty.
Future<String?> promptShelfName(BuildContext context, {String initial = ''}) async {
  final strings = AppStrings.of(context);
  final controller = TextEditingController(text: initial);
  final name = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(initial.isEmpty ? strings.newShelf : strings.rename),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: strings.shelfName),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(strings.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: Text(strings.save)),
      ],
    ),
  );
  final trimmed = name?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

/// Lets the user put [book] on (or take it off) any shelf, or create a new one.
void showShelfPicker(BuildContext context, LibraryController controller, BookFile book) {
  final strings = AppStrings.of(context);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: Text(strings.addToShelf, style: Theme.of(context).textTheme.titleMedium),
                subtitle: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              if (controller.shelves.isEmpty) ListTile(title: Text(strings.noShelves)),
              for (final shelf in controller.shelves)
                CheckboxListTile(
                  title: Text(shelf.name),
                  value: controller.isOnShelf(shelf.id, book.path),
                  onChanged: (v) => controller.setOnShelf(shelf.id, book.path, v ?? false),
                ),
              ListTile(
                leading: const Icon(Icons.add),
                title: Text(strings.newShelf),
                onTap: () async {
                  final name = await promptShelfName(context);
                  if (name == null) return;
                  final id = await controller.createShelf(name);
                  if (id != null) await controller.setOnShelf(id, book.path, true);
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
