# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

**Lembar** (Play Store: "Lembar: EPUB & PDF Reader"): a Flutter EPUB + PDF reader tuned for e-ink displays (paper-like palette, no animations, immersive mode, periodic full-screen refresh). Android is the primary target (Play Store); desktop is also supported. UI languages: English (default/fallback), Indonesian, Spanish, Chinese (Simplified), Korean, Russian.

## Commands

```bash
flutter pub get
flutter run                     # pick device with -d <id>
flutter analyze                 # lints from flutter_lints (platform dirs excluded)
flutter test                    # all tests (unit + responsive widget tests)
flutter test test/domain/library_controller_test.dart      # single file
flutter test --plain-name 'shelves filter'                  # single test by name
flutter build apk --debug       # also compiles the Kotlin in MainActivity
```

If an Android build fails with unresolved Kotlin references inside a plugin right after a dependency bump, run `flutter clean` (stale Gradle cache).

## Architecture

Two layers under `lib/src/`, no DI framework or state-management package:

- `domain/` — models (`BookFile`, `Bookmark`, `Highlight`, `Shelf`, `ReaderSettings`), `data/LibraryDatabase` (sqflite), services (`LocalLibraryScanner`, `BookAccess`, `BookMetadataService`), and `LibraryController`.
- `presentation/` — screens, navigation, `layout/responsive.dart`, theme, localization, shared reader widgets.

**`LibraryController` is the single source of app state.** It is a `ChangeNotifier` created and `init()`-ed in `main()` before `runApp`, then passed down by constructor to every screen. `EInkReaderApp` wraps `MaterialApp` in a `ListenableBuilder` so locale changes rebuild the whole app. Tests inject the database (`openDatabase:`) and metadata service; see `test/helpers.dart`.

**Storage split.** Growing data lives in SQLite (`LibraryDatabase`): `books`, `progress` (page, EPUB CFI locator, 0..1 fraction, opened_at, cached epub.js locations), `bookmarks`, `highlights` (keyed by CFI range), `shelves`, `shelf_books`. `progress` is keyed by path and not tied to `books`, so progress survives removing a source. Small settings and the sources list stay in `SharedPreferences` (keys at the top of `library_controller.dart`). `importLegacyPrefs` migrates the pre-SQLite prefs data once and deletes those keys. Old paragraph-index highlights are dropped on purpose. Use UPDATE-then-INSERT, not `ON CONFLICT DO UPDATE`: old Android SQLite lacks upsert.

**Book paths are local paths or Android SAF `content://` URIs.** There is no broad storage permission. Folders are picked with `saf_util` (persisted permission), and individual files are persisted through the `epub_ink_reader/storage` channel in `MainActivity`. `BookAccess` hides the difference: `readBytes` for metadata, and `localFile` for readers, which copies SAF books once into the app cache. Source membership is a prefix check with a separator (`_isInSource`), which works for SAF tree URIs too.

**Reader screens never rebuild while reading.** `setProgress`/`setLocator`/`setFraction` only write storage and never `notifyListeners()`. `LibraryScreen._openBook` calls `markOpened()` before pushing a reader (calling it in reader `initState` would notify during build) and `readerClosed()` after it pops.

**Readers.**
- `EpubReaderScreen` uses `flutter_epub_viewer` (epub.js in a WebView, served by a loopback server, hence the `INTERNET` permission).
  - Pagination is real. Taps come from `onTouchDown`/`onTouchUp` (coordinates normalized 0–1, tap vs swipe decided by distance and time).
  - Settings apply live through `setFontSize`/`updateTheme`; `displaySettings` only applies at load.
  - Margin is Flutter `Padding` outside the WebView, to keep epub.js pagination intact.
  - Highlights come from the selection context menu and are re-added in `onEpubLoaded`.
  - On a vertical hinge (`hasVerticalHinge`) it shows two pages side by side.
  - Read-aloud: `flutter_tts` speaks `extractCurrentPageText()`, then `next()`, and continues from `onRelocated`. `_speechRun` cancels stale speech.
- `PdfReaderScreen` uses `pdfx`. `ReaderSettings.pdfPageMode` swaps `PdfViewPinch` ↔ `PdfView` live (`_syncMode`). The pinch controller's `jumpToPage(n)` lands on n+1, so use `_goToPage`. The viewers never close the `PdfDocument`; the reader does that in `dispose`. There is no read-aloud for PDF (pdfx has no text extraction).
- Shared pieces in `presentation/widgets/reader_widgets.dart`:
  - `ReaderBehavior` mixin: wakelock, page keys, `handleTap` zones (left 30% back, right 30% forward, middle immersive), and a black flash every `refreshEvery` page turns.
  - `ReaderToolbar`: icons scroll sideways on narrow screens.
  - `ReaderSettingsControls`, used both by the Settings tab and by the in-reader "Aa" sheet.
- Volume keys are intercepted natively in `MainActivity.dispatchKeyEvent` (channel `epub_ink_reader/volume_keys`), so they work while the WebView has focus.

**Feature tours (coach marks).** `presentation/widgets/coach_marks.dart` is a hand-rolled spotlight overlay: no animations, so it stays e-ink safe, and no package. `onboarding/feature_tours.dart` holds the `TourIds`, the `TourKeys` (GlobalKeys on target widgets; each must be on screen in only one place) and the step lists. `maybeShowTour` runs the home, Sources (first tab visit: adding a book folder), EPUB and PDF tours once each; the "seen" flags are `tour_seen_<id>` in SharedPreferences, and Settings → "Show feature tour again" resets them. Bump an id's `_vN` to re-show a changed tour. Steps whose target isn't mounted are skipped.

**Responsive layout.** `windowSizeOf` uses Material 3 classes: compact (<600) gets the bottom bar, wider gets a `NavigationRail`. `ContentWidth` (and `hPad` in the library) caps content width on tablets and unfolded foldables. `test/responsive_test.dart` renders the shell (and walks the whole home tour) in 9 device sizes × 6 languages, with long multi-script titles plus a 1.5× text scale. It fails on any overflow, so run it after UI changes.

## Conventions

- **Localization:** no ARB/gen-l10n. One file per language in `presentation/localization/strings/` (`en.dart` is the default/fallback). Add a key to every file plus a getter in `app_strings.dart`, and use `{name}` placeholders filled by `_f`. Phrase counts as "Label: {n}" to avoid plural rules (Russian). `test/localization_test.dart` checks that all languages have the same keys and placeholders.
- **Colors:** app chrome uses constants in `EInkTheme` (including `highlight` and `refreshFlash`); reading surfaces use `ReaderThemeColors.from(ReaderThemePreset)`. Don't hardcode colors in screens.
- **E-ink:** `EInkTheme` disables page transitions and ink splashes; keep new UI free of animations (EPUB uses `useSnapAnimationAndroid: false`).
- **Store listing:** Play Store text lives in `fastlane/metadata/android/<locale>/` (title ≤30, short ≤80, full ≤4000 chars, changelogs ≤500); `app_description.md` covers the Console-only parts (category, Data safety). Keep it in sync when features change.
