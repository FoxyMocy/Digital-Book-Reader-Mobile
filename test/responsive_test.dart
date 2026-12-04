import 'dart:io';
import 'dart:ui';

import 'package:epub_ink_reader/main.dart';
import 'package:epub_ink_reader/src/domain/controllers/library_controller.dart';
import 'package:epub_ink_reader/src/presentation/layout/responsive.dart';
import 'package:epub_ink_reader/src/presentation/localization/app_strings.dart';
import 'package:epub_ink_reader/src/presentation/onboarding/feature_tours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

/// Logical screen sizes the UI must fit without overflow.
const _devices = {
  'small phone': Size(320, 568),
  'phone': Size(360, 800),
  'large phone': Size(412, 915),
  'phone landscape': Size(800, 360),
  'foldable cover screen': Size(344, 882),
  'flip phone open': Size(412, 1004),
  'foldable unfolded': Size(884, 1104),
  'tablet landscape': Size(1280, 800),
  'desktop': Size(1920, 1080),
};

/// Worst-case content: long titles in several scripts, shelves with long names.
const _bookNames = [
  'A Remarkably Long Book Title That Keeps Going Well Past Any Reasonable Width For A Card.epub',
  'Война и мир — полное собрание сочинений в четырёх томах.pdf',
  '三体全集：地球往事、黑暗森林与死神永生.epub',
  '한국어로 된 아주 긴 제목의 전자책 파일 이름입니다.pdf',
  'x.epub',
];

void main() {
  late Directory dir;
  late LibraryController controller;

  Future<void> setUpLibrary(WidgetTester tester, String locale, {Map<String, Object> extraPrefs = const {}}) async {
    SharedPreferences.setMockInitialValues({'reader_locale': locale, ...extraPrefs});
    dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('responsive')))!;
    controller = (await tester.runAsync(() async {
      final books = await Directory('${dir.path}/books').create();
      for (final name in _bookNames) {
        await File('${books.path}/$name').writeAsString('x');
      }
      final c = await newTestController(dir);
      await c.addSource(books.path);
      await c.createShelf('Science fiction & fantasy classics to read this year');
      await c.createShelf('Работа');
      await c.markOpened(c.books.first);
      await c.setProgress(c.books.first.path, 3, total: 10);
      return c;
    }))!;
  }

  for (final locale in AppStrings.supportedLanguageCodes) {
    for (final entry in _devices.entries) {
      testWidgets('${entry.key} ${entry.value.width.toInt()}x${entry.value.height.toInt()} [$locale]',
          (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await setUpLibrary(tester, locale);
        addTearDown(() => tester.runAsync(() async {
              await closeTestControllers();
              await dir.delete(recursive: true);
            }));

        await tester.pumpWidget(EInkReaderApp(libraryController: controller));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'library (list)');

        // First launch shows the home tour: every step's card must fit too.
        final strings = AppStrings(Locale(locale));
        await walkTour(tester, strings, 'home');

        controller.toggleViewMode();
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'library (grid)');

        // Rail on wide screens, bottom bar on phones: icons are the same either way.
        expect(find.byType(NavigationRail), entry.value.width >= 600 ? findsOneWidget : findsNothing);
        for (final icon in [Icons.folder_copy, Icons.settings]) {
          await tester.tap(find.byIcon(icon).first);
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$icon');
          // First visit to Sources shows how to add a book folder.
          if (icon == Icons.folder_copy) await walkTour(tester, strings, 'sources');
        }
      });
    }
  }

  testWidgets('large accessibility text on a small phone still fits', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await setUpLibrary(tester, 'ru', extraPrefs: {'tour_seen_${TourIds.home}': true});
    addTearDown(() => tester.runAsync(() async {
          await closeTestControllers();
          await dir.delete(recursive: true);
        }));

    await tester.pumpWidget(EInkReaderApp(libraryController: controller));
    await tester.pump();
    expect(tester.takeException(), isNull);
    for (final icon in [Icons.folder_copy, Icons.settings]) {
      await tester.tap(find.byIcon(icon).first);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$icon');
      if (icon == Icons.folder_copy) await walkTour(tester, AppStrings(const Locale('ru')), 'sources');
    }
  });

  testWidgets('a vertical fold is detected as a book-style hinge', (tester) async {
    tester.view.physicalSize = const Size(884, 1104);
    tester.view.devicePixelRatio = 1;
    tester.view.displayFeatures = [
      const DisplayFeature(
        bounds: Rect.fromLTWH(442, 0, 0, 1104),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureHalfOpened,
      ),
    ];
    addTearDown(tester.view.reset);

    late bool vertical;
    await tester.pumpWidget(Builder(builder: (context) {
      vertical = hasVerticalHinge(context);
      return const SizedBox();
    }));
    expect(vertical, isTrue);
  });
}

/// Steps through the open coach-mark tour with Next/Done, failing on any layout error.
Future<void> walkTour(WidgetTester tester, AppStrings strings, String name) async {
  await tester.pump();
  await tester.pump();
  for (var step = 1; find.text(strings.tourDone).evaluate().isEmpty; step++) {
    expect(step, lessThan(10), reason: '$name tour did not advance');
    expect(find.text(strings.tourNext), findsOneWidget, reason: '$name tour step $step');
    await tester.tap(find.text(strings.tourNext));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull, reason: '$name tour step $step');
  }
  await tester.tap(find.text(strings.tourDone));
  await tester.pump();
  expect(find.text(strings.tourDone), findsNothing, reason: '$name tour closed');
}
