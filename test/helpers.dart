import 'dart:io';

import 'package:epub_ink_reader/src/domain/controllers/library_controller.dart';
import 'package:epub_ink_reader/src/domain/data/library_database.dart';
import 'package:epub_ink_reader/src/domain/models/book_file.dart';
import 'package:epub_ink_reader/src/domain/services/book_metadata_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Skips real EPUB/PDF parsing (needs platform plugins) but fills in an author.
class FakeMetadata extends BookMetadataService {
  @override
  Future<BookFile> load(BookFile book) async => book.withMetadata(author: 'Author ${book.title}');
}

/// A fresh on-disk SQLite database (via FFI) in [dir].
Future<LibraryDatabase> openTestDatabase(Directory dir) {
  sqfliteFfiInit();
  return LibraryDatabase.open(factory: databaseFactoryFfiNoIsolate, path: '${dir.path}/library.db');
}

final _open = <LibraryController>[];

/// Controller wired to a test database; call after SharedPreferences.setMockInitialValues.
/// Call [closeTestControllers] before deleting [dir].
Future<LibraryController> newTestController(Directory dir) async {
  final controller = LibraryController(metadata: FakeMetadata(), openDatabase: () => openTestDatabase(dir));
  await controller.init();
  _open.add(controller);
  return controller;
}

/// Lets background work finish and closes the databases, so nothing writes to a deleted temp dir.
Future<void> closeTestControllers() async {
  for (final c in _open) {
    await c.close();
  }
  _open.clear();
}
