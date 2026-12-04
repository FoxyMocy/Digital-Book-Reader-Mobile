import 'package:flutter/widgets.dart';

import '../../domain/models/reader_settings.dart';
import 'strings/en.dart';
import 'strings/es.dart';
import 'strings/id.dart';
import 'strings/ko.dart';
import 'strings/ru.dart';
import 'strings/zh.dart';

/// UI text in every supported language. English is the default and the fallback
/// for any key a translation is missing (test/localization_test.dart checks they match).
///
/// Add a string: add the key to every file in `strings/`, then a getter here.
/// Add a language: create `strings/<code>.dart`, then register it in [supportedLanguageCodes],
/// [languageNames] and [tables].
/// Placeholders are written `{name}` and filled by [_f].
class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  static const supportedLanguageCodes = ['en', 'id', 'es', 'zh', 'ko', 'ru'];
  static List<Locale> get supportedLocales => [for (final c in supportedLanguageCodes) Locale(c)];

  /// Each language's name written in that language, for the language picker.
  static const languageNames = {
    'en': 'English',
    'id': 'Bahasa Indonesia',
    'es': 'Español',
    'zh': '中文（简体）',
    'ko': '한국어',
    'ru': 'Русский',
  };

  @visibleForTesting
  static const tables = {
    'en': enStrings,
    'id': idStrings,
    'es': esStrings,
    'zh': zhStrings,
    'ko': koStrings,
    'ru': ruStrings,
  };

  static AppStrings of(BuildContext context) {
    return AppStrings(Localizations.localeOf(context));
  }

  String _t(String key) => tables[locale.languageCode]?[key] ?? enStrings[key]!;

  String _f(String key, Map<String, Object> args) {
    var text = _t(key);
    args.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
    return text;
  }

  String get appTitle => _t('appTitle');
  String get library => _t('library');
  String get sources => _t('sources');
  String get settings => _t('settings');
  String get readingSettings => _t('readingSettings');
  String get language => _t('language');
  String get theme => _t('theme');
  String get totalBooks => _t('totalBooks');
  String get lastRead => _t('lastRead');
  String get previousBookHint => _t('previousBookHint');
  String get continueReading => _t('continueReading');
  String get noBookInFilter => _t('noBookInFilter');
  String get addFiles => _t('addFiles');
  String get addFolder => _t('addFolder');
  String get scan => _t('scan');
  String get noSources => _t('noSources');
  String get noSourcesHelp => _t('noSourcesHelp');
  String booksInLibrary(int count) => _f('booksInLibrary', {'n': count});
  String booksFromFolder(int count) => _f('booksFromFolder', {'n': count});
  String get removeSourceTitle => _t('removeSourceTitle');
  String removeSourceMessage(int count) =>
      count <= 0 ? _t('removeSourceMessage') : '${_t('removeSourceMessage')}\n\n${_f('relatedBooks', {'n': count})}';
  String get cancel => _t('cancel');
  String get remove => _t('remove');
  String get sourceRemoved => _t('sourceRemoved');
  String fontSize(double value) => _f('fontSize', {'v': value.toStringAsFixed(0)});
  String lineHeight(double value) => _f('lineHeight', {'v': value.toStringAsFixed(1)});
  String page(int page) => _f('page', {'p': page});
  String get listMode => _t('listMode');
  String get gridMode => _t('gridMode');
  String get all => _t('all');
  String filesAdded(int count) => count == 0 ? _t('noNewFiles') : _f('filesAdded', {'n': count});
  String scanDone(int count) => _f('scanDone', {'n': count});
  String get sourceAlreadyAdded => _t('sourceAlreadyAdded');
  String get cannotOpenBook => _t('cannotOpenBook');
  String get bookmarkAdded => _t('bookmarkAdded');
  String get addBookmark => _t('addBookmark');
  String get bookmarks => _t('bookmarks');
  String get noBookmarks => _t('noBookmarks');
  String get tableOfContents => _t('tableOfContents');
  String get untitled => _t('untitled');
  String get search => _t('search');
  String get searchInBook => _t('searchInBook');
  String get noSearchResults => _t('noSearchResults');
  String get jumpToPage => _t('jumpToPage');
  String get jump => _t('jump');
  String pageOf(int page, int total) => _f('pageOf', {'p': page, 't': total});
  String themeName(ReaderThemePreset preset) => _t('theme_${preset.name}');
  String get font => _t('font');
  String fontName(ReaderFont font) => _t('font_${font.name}');
  String margin(double value) => _f('margin', {'v': value.toStringAsFixed(0)});
  String get off => _t('off');
  String refreshEvery(int n) => n == 0 ? _t('refreshOff') : _f('refreshEvery', {'n': n});
  String get pdfPageMode => _t('pdfPageMode');
  String get searchBooks => _t('searchBooks');
  String get sortBy => _t('sortBy');
  String get sortTitle => _t('sortTitle');
  String get sortRecent => _t('sortRecent');
  String percentRead(double fraction) => _f('percentRead', {'p': (fraction * 100).round()});
  String get highlights => _t('highlights');
  String get noHighlights => _t('noHighlights');
  String get highlightHint => _t('highlightHint');
  String get highlight => _t('highlight');
  String get highlightWithNote => _t('highlightWithNote');
  String get note => _t('note');
  String get save => _t('save');
  String get highlightSaved => _t('highlightSaved');
  String get shelves => _t('shelves');
  String get allBooks => _t('allBooks');
  String get newShelf => _t('newShelf');
  String get shelfName => _t('shelfName');
  String get rename => _t('rename');
  String get delete => _t('delete');
  String deleteShelfTitle(String name) => _f('deleteShelfTitle', {'name': name});
  String get deleteShelfMessage => _t('deleteShelfMessage');
  String get addToShelf => _t('addToShelf');
  String get noShelves => _t('noShelves');
  String get readAloud => _t('readAloud');
  String get stopReading => _t('stopReading');
  String ttsRate(double value) => _f('ttsRate', {'v': (value * 2).toStringAsFixed(1)});
  String get ttsUnavailable => _t('ttsUnavailable');
  String get ttsPdfUnsupported => _t('ttsPdfUnsupported');
  String get tourSkip => _t('tourSkip');
  String get tourNext => _t('tourNext');
  String get tourDone => _t('tourDone');
  String tourStep(int i, int n) => _f('tourStep', {'i': i, 'n': n});
  String get tourSourcesTitle => _t('tourSourcesTitle');
  String get tourSourcesBody => _t('tourSourcesBody');
  String get tourSearchTitle => _t('tourSearchTitle');
  String get tourSearchBody => _t('tourSearchBody');
  String get tourSortTitle => _t('tourSortTitle');
  String get tourSortBody => _t('tourSortBody');
  String get tourViewTitle => _t('tourViewTitle');
  String get tourViewBody => _t('tourViewBody');
  String get tourShelvesTitle => _t('tourShelvesTitle');
  String get tourShelvesBody => _t('tourShelvesBody');
  String get tourSettingsTitle => _t('tourSettingsTitle');
  String get tourSettingsBody => _t('tourSettingsBody');
  String get tourTapTitle => _t('tourTapTitle');
  String get tourTapBody => _t('tourTapBody');
  String get tourTocTitle => _t('tourTocTitle');
  String get tourTocBody => _t('tourTocBody');
  String get tourSearchBookTitle => _t('tourSearchBookTitle');
  String get tourSearchBookBody => _t('tourSearchBookBody');
  String get tourAaTitle => _t('tourAaTitle');
  String get tourAaBody => _t('tourAaBody');
  String get tourReadAloudTitle => _t('tourReadAloudTitle');
  String get tourReadAloudBody => _t('tourReadAloudBody');
  String get tourBookmarkTitle => _t('tourBookmarkTitle');
  String get tourBookmarkBody => _t('tourBookmarkBody');
  String get tourHighlightsTitle => _t('tourHighlightsTitle');
  String get tourHighlightsBody => _t('tourHighlightsBody');
  String get tourPageTitle => _t('tourPageTitle');
  String get tourPageBody => _t('tourPageBody');
  String get tourReplay => _t('tourReplay');
  String get tourReplayDone => _t('tourReplayDone');
  String get tourAddFolderTitle => _t('tourAddFolderTitle');
  String get tourAddFolderBody => _t('tourAddFolderBody');
  String get tourAddFilesTitle => _t('tourAddFilesTitle');
  String get tourAddFilesBody => _t('tourAddFilesBody');
  String get tourScanTitle => _t('tourScanTitle');
  String get tourScanBody => _t('tourScanBody');
}
