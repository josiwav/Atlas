import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../../features/academic/academic_schema.dart';
import '../../features/continuity/continuity_repository.dart';
import '../../features/grades/grade_schema.dart';
import '../../features/library/library_schema.dart';
import '../../features/organization/organization_schema.dart';

class AtlasDatabase extends GeneratedDatabase {
  AtlasDatabase(super.executor);

  factory AtlasDatabase.open(File file) => AtlasDatabase(
    NativeDatabase.createInBackground(
      file,
      setup: (db) {
        db.execute('PRAGMA foreign_keys = ON');
        db.execute('PRAGMA journal_mode = WAL');
      },
    ),
  );

  @override
  int get schemaVersion => 10;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) => transaction(() async {
      await customStatement('''
        CREATE TABLE settings (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          theme TEXT NOT NULL DEFAULT 'system'
            CHECK (theme IN ('system', 'light', 'dark')),
          language TEXT NOT NULL DEFAULT 'es'
        )
      ''');
      await customStatement('INSERT INTO settings (id) VALUES (1)');
      await createAcademicSchema(this);
      await createOrganizationSchema(this);
      await createGradeSchema(this);
      await createLibrarySchema(this);
      await createContinuitySchema(this);
      await extendOrganizationSchema(this);
      await createGradeObservations(this);
      await createEventReminders(this);
    }),
    onUpgrade: (_, from, to) => transaction(() async {
      if (from == 1) {
        await customStatement(
          "ALTER TABLE settings ADD COLUMN language TEXT NOT NULL DEFAULT 'es'",
        );
      }
      if (from < 3) {
        await createAcademicSchema(this);
      }
      if (from < 4) {
        await createOrganizationSchema(this);
      }
      if (from < 5) {
        await createGradeSchema(this);
      }
      if (from < 6) {
        await createLibrarySchema(this);
      }
      if (from < 7) {
        await createContinuitySchema(this);
      }
      if (from < 8) {
        await extendOrganizationSchema(this);
      }
      if (from < 9) {
        await createGradeObservations(this);
      }
      if (from < 10) {
        await createEventReminders(this);
      }
    }),
  );
}
