import 'dart:io';

import 'package:epub_ink_reader/main.dart';
import 'package:epub_ink_reader/src/domain/controllers/library_controller.dart';
import 'package:epub_ink_reader/src/presentation/widgets/coach_marks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

void main() {
  late Directory dir;

  Future<LibraryController> start(WidgetTester tester, Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('tour')))!;
    addTearDown(() => tester.runAsync(() async {
          await closeTestControllers();
          await dir.delete(recursive: true);
        }));
    final controller = (await tester.runAsync(() => newTestController(dir)))!;
    await tester.pumpWidget(EInkReaderApp(libraryController: controller));
    await tester.pump();
    return controller;
  }

  testWidgets('home tour shows on first launch, Skip ends it and it is remembered', (tester) async {
    final controller = await start(tester, {});
    expect(find.text('Add your books'), findsOneWidget);
    expect(find.text('1 of 6'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Find a book'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(find.text('Find a book'), findsNothing);
    expect(controller.isTourSeen('home_v1'), isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('tour_seen_home_v1'), isTrue);
  });

  testWidgets('no tour once it has been seen; Settings can replay it', (tester) async {
    await start(tester, {'tour_seen_home_v1': true});
    expect(find.text('Add your books'), findsNothing);

    await tester.tap(find.byIcon(Icons.settings).first);
    await tester.pump();
    await tester.ensureVisible(find.text('Show feature tour again'));
    await tester.pump();
    await tester.tap(find.text('Show feature tour again'));
    // resetTours → switch to Library → tour starts after the next frame.
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(find.text('Add your books'), findsOneWidget);
  });

  testWidgets('first visit to Sources explains adding a book folder, once', (tester) async {
    final controller = await start(tester, {'tour_seen_home_v1': true});
    await tester.tap(find.byIcon(Icons.folder_copy).first);
    await tester.pump();
    await tester.pump();
    expect(find.text('Add a book folder'), findsOneWidget);
    expect(find.text('1 of 2'), findsOneWidget); // no Scan step until a folder is added

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Or add single files'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pump();
    expect(controller.isTourSeen('sources_v1'), isTrue);

    await tester.tap(find.byIcon(Icons.library_books).first);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.folder_copy).first);
    await tester.pump();
    await tester.pump();
    expect(find.text('Add a book folder'), findsNothing);
  });

  testWidgets('steps whose target is not on screen are skipped', (tester) async {
    final present = GlobalKey();
    final absent = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              key: present,
              onPressed: () => showCoachMarks(context, [
                CoachMarkStep(target: absent, title: 'Gone', body: 'x'),
                CoachMarkStep(target: present, title: 'Here', body: 'y'),
                const CoachMarkStep(title: 'Centered', body: 'z'),
              ]),
              child: const Text('start'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('start'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Gone'), findsNothing);
    expect(find.text('Here'), findsOneWidget);
    expect(find.text('1 of 2'), findsOneWidget);
  });
}
