import 'dart:io';

import 'package:epub_ink_reader/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

void main() {
  testWidgets('App shell smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final dir = (await tester.runAsync(() => Directory.systemTemp.createTemp('smoke')))!;
    final controller = (await tester.runAsync(() => newTestController(dir)))!;
    addTearDown(() => tester.runAsync(() async {
          await closeTestControllers();
          await dir.delete(recursive: true);
        }));

    await tester.pumpWidget(EInkReaderApp(libraryController: controller));
    expect(find.text('Library'), findsWidgets);
  });
}
