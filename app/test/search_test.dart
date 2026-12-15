import 'dart:convert';
import 'dart:io';

import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:atlas/features/library/library_repository.dart';
import 'package:atlas/features/organization/organization_repository.dart';
import 'package:atlas/features/search/global_search.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'searches all contexts, preserves selection and excludes trash',
    () async {
      final root = await Directory.systemTemp.createTemp('atlas-search-');
      addTearDown(() => root.delete(recursive: true));
      final database = AtlasDatabase(
        NativeDatabase.memory(
          setup: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      addTearDown(database.close);
      final academic = AcademicRepository(database);
      final library = LibraryRepository(database, BlobStore(root));
      final organization = OrganizationRepository(database);
      final search = GlobalSearchRepository(database);
      final program = await academic.saveProgram(name: 'Ingeniería');
      final period = await academic.savePeriod(
        programId: program,
        name: 'Primero',
        kind: 'Intensivo',
        start: DateTime(2026, 1, 1),
        end: DateTime(2026, 1, 19),
      );
      final enrollment = await academic.enroll(
        periodId: period,
        title: 'Álgebra',
      );
      final work = await organization.saveActivity(
        enrollment: enrollment,
        title: 'Informe',
        instructions: 'Práctica de Álgebra',
      );
      final document = await library.importFile(
        originalName: 'Guía de Álgebra.pdf',
        contents: Stream.value(utf8.encode('Texto de prueba')),
      );
      final other = await academic.saveProgram(name: 'Arte');
      expect(
        (await search.find('álg')).map((hit) => hit.kind).toSet(),
        SearchKind.values.toSet(),
      );
      final hit = (await search.find('álg', kind: SearchKind.activity)).single;
      expect(hit.id, work.toString());
      expect(
        (await academic.load(periodId: hit.period)).enrollments.single.id,
        enrollment,
      );
      expect((await academic.load()).activeProgram!.id, other);
      await library.trash(document, true);
      expect(await search.find('álg', kind: SearchKind.document), isEmpty);
    },
  );
}
