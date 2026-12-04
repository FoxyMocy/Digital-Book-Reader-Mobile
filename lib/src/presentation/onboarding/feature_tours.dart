import 'package:flutter/widgets.dart';

import '../../domain/controllers/library_controller.dart';
import '../localization/app_strings.dart';
import '../widgets/coach_marks.dart';

/// Ids stored by [LibraryController.markTourSeen]. Bump the suffix to show a tour again
/// after it changes substantially.
abstract final class TourIds {
  static const home = 'home_v1';
  static const sources = 'sources_v1';
  static const epubReader = 'reader_epub_v1';
  static const pdfReader = 'reader_pdf_v1';
}

/// Spotlight targets. Each widget lives in exactly one place on screen at a time.
abstract final class TourKeys {
  static final sourcesTab = GlobalKey(debugLabel: 'tour.sourcesTab');
  static final settingsTab = GlobalKey(debugLabel: 'tour.settingsTab');
  static final librarySearch = GlobalKey(debugLabel: 'tour.librarySearch');
  static final librarySort = GlobalKey(debugLabel: 'tour.librarySort');
  static final libraryView = GlobalKey(debugLabel: 'tour.libraryView');
  static final shelves = GlobalKey(debugLabel: 'tour.shelves');
  static final addFolder = GlobalKey(debugLabel: 'tour.addFolder');
  static final addFiles = GlobalKey(debugLabel: 'tour.addFiles');
  static final scan = GlobalKey(debugLabel: 'tour.scan');

  static final readerToc = GlobalKey(debugLabel: 'tour.readerToc');
  static final readerSearch = GlobalKey(debugLabel: 'tour.readerSearch');
  static final readerSettings = GlobalKey(debugLabel: 'tour.readerSettings');
  static final readerReadAloud = GlobalKey(debugLabel: 'tour.readerReadAloud');
  static final readerBookmark = GlobalKey(debugLabel: 'tour.readerBookmark');
  static final readerHighlights = GlobalKey(debugLabel: 'tour.readerHighlights');
  static final readerPage = GlobalKey(debugLabel: 'tour.readerPage');
}

List<CoachMarkStep> homeTour(AppStrings s) => [
      CoachMarkStep(target: TourKeys.sourcesTab, title: s.tourSourcesTitle, body: s.tourSourcesBody),
      CoachMarkStep(target: TourKeys.librarySearch, title: s.tourSearchTitle, body: s.tourSearchBody),
      CoachMarkStep(target: TourKeys.librarySort, title: s.tourSortTitle, body: s.tourSortBody),
      CoachMarkStep(target: TourKeys.libraryView, title: s.tourViewTitle, body: s.tourViewBody),
      CoachMarkStep(target: TourKeys.shelves, title: s.tourShelvesTitle, body: s.tourShelvesBody),
      CoachMarkStep(target: TourKeys.settingsTab, title: s.tourSettingsTitle, body: s.tourSettingsBody),
    ];

/// First visit to Sources: how to give Lembar a book folder. Scan only shows once a source exists.
List<CoachMarkStep> sourcesTour(AppStrings s) => [
      CoachMarkStep(target: TourKeys.addFolder, title: s.tourAddFolderTitle, body: s.tourAddFolderBody),
      CoachMarkStep(target: TourKeys.addFiles, title: s.tourAddFilesTitle, body: s.tourAddFilesBody),
      CoachMarkStep(target: TourKeys.scan, title: s.tourScanTitle, body: s.tourScanBody),
    ];

CoachMarkStep _tapZones(AppStrings s) =>
    CoachMarkStep(title: s.tourTapTitle, body: s.tourTapBody, illustration: const TapZonesIllustration());

List<CoachMarkStep> epubReaderTour(AppStrings s) => [
      _tapZones(s),
      CoachMarkStep(target: TourKeys.readerToc, title: s.tourTocTitle, body: s.tourTocBody),
      CoachMarkStep(target: TourKeys.readerSearch, title: s.tourSearchBookTitle, body: s.tourSearchBookBody),
      CoachMarkStep(target: TourKeys.readerSettings, title: s.tourAaTitle, body: s.tourAaBody),
      CoachMarkStep(target: TourKeys.readerReadAloud, title: s.tourReadAloudTitle, body: s.tourReadAloudBody),
      CoachMarkStep(target: TourKeys.readerBookmark, title: s.tourBookmarkTitle, body: s.tourBookmarkBody),
      CoachMarkStep(target: TourKeys.readerHighlights, title: s.tourHighlightsTitle, body: s.tourHighlightsBody),
    ];

List<CoachMarkStep> pdfReaderTour(AppStrings s) => [
      _tapZones(s),
      CoachMarkStep(target: TourKeys.readerPage, title: s.tourPageTitle, body: s.tourPageBody),
      CoachMarkStep(target: TourKeys.readerSettings, title: s.tourAaTitle, body: s.tourAaBody),
      CoachMarkStep(target: TourKeys.readerBookmark, title: s.tourBookmarkTitle, body: s.tourBookmarkBody),
    ];

/// Shows tour [id] once per install, after the current frame so its targets are laid out.
void maybeShowTour(
  BuildContext context,
  LibraryController controller,
  String id,
  List<CoachMarkStep> Function(AppStrings) steps,
) {
  if (controller.isTourSeen(id)) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted || controller.isTourSeen(id)) return;
    // Marked up front so an interrupted tour doesn't come back on every launch.
    controller.markTourSeen(id);
    showCoachMarks(context, steps(AppStrings.of(context)));
  });
}
