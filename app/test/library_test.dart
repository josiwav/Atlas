import 'dart:convert';
import 'dart:io';

import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:atlas/features/library/library_repository.dart';
import 'package:atlas/features/organization/organization_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'deduplicates documents and preserves other links after detaching one',
    () async {
      final root = await Directory.systemTemp.createTemp('atlas-library-');
      final database = AtlasDatabase(
        NativeDatabase.memory(
          setup: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      addTearDown(() => root.delete(recursive: true));
      addTearDown(database.close);
      final library = LibraryRepository(database, BlobStore(root));
      final academic = AcademicRepository(database);
      final program = await academic.saveProgram(name: 'Artes');
      final period = await academic.savePeriod(
        programId: program,
        name: 'Marzo',
        kind: 'Intensivo',
        start: DateTime(2026, 3, 1),
        end: DateTime(2026, 3, 19),
      );
      final first = await academic.enroll(periodId: period, title: 'Dibujo');
      final second = await academic.enroll(periodId: period, title: 'Historia');
      final bytes = utf8.encode('Guía de ejemplo');
      final id = await library.importFile(
        originalName: '../guía.txt',
        contents: Stream.value(bytes),
      );
      await library.importFile(
        originalName: 'otra copia.txt',
        contents: Stream.value(bytes),
      );
      final version = (await library.versions(id)).single;
      expect(version.name, 'guía.txt');
      expect(await root.list().length, 1);

      await library.link(version.id, enrollment: first);
      await library.link(version.id, enrollment: second);
      await library.link(version.id, enrollment: first, remove: true);
      expect(await library.linked(enrollment: first), isEmpty);
      expect(
        (await library.linked(enrollment: second)).single.digest,
        version.digest,
      );
      await expectLater(library.trash(id, true), throwsException);
      expect(
        await (await library.blobs.verified(
          version.digest,
          version.bytes,
        )).readAsBytes(),
        bytes,
      );
    },
  );

  test(
    'PROOF protects the source version and requires evidence before reviewing',
    () async {
      final root = await Directory.systemTemp.createTemp('atlas-proof-');
      final database = AtlasDatabase(
        NativeDatabase.memory(
          setup: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      addTearDown(() => root.delete(recursive: true));
      addTearDown(database.close);
      final library = LibraryRepository(database, BlobStore(root));
      final organization = OrganizationRepository(database);
      final academic = AcademicRepository(database);
      final program = await academic.saveProgram(name: 'Ingeniería');
      final period = await academic.savePeriod(
        programId: program,
        name: 'Marzo',
        kind: 'Intensivo',
        start: DateTime(2026, 3, 1),
        end: DateTime(2026, 3, 19),
      );
      final enrollment = await academic.enroll(
        periodId: period,
        title: 'Investigación',
      );
      final activity = await organization.saveActivity(
        enrollment: enrollment,
        title: 'Informe',
      );
      final id = await library.importFile(
        originalName: 'guia.txt',
        contents: Stream.value(utf8.encode('Original')),
      );
      final source = (await library.versions(id)).single;
      await organization.captureDocument(source.id, source.name);
      final captured = (await organization.inbox()).single;
      final classified = await organization.saveActivity(
        enrollment: enrollment,
        title: 'Revisar guía',
        inboxId: captured.id,
      );
      expect((await library.linked(activity: classified)).single.id, source.id);
      await library.link(source.id, activity: activity);
      await expectLater(
        library.saveRequirement(
          activity: activity,
          source: source.id,
          text: 'Añadir tabla',
          obligation: Obligation.required,
          confirmed: true,
          checked: true,
        ),
        throwsException,
      );
      await library.saveRequirement(
        activity: activity,
        source: source.id,
        locator: 'p. 2',
        text: 'Añadir tabla',
        obligation: Obligation.required,
        confirmed: true,
        checked: true,
        evidence: 'Tabla 1',
      );
      await library.importFile(
        originalName: 'guia-2.txt',
        contents: Stream.value(utf8.encode('Corrección')),
        document: id,
      );
      await library.link(source.id, activity: activity, remove: true);
      final requirement = (await library.requirements(activity)).single;
      expect(requirement.checked, isTrue);
      expect((await library.version(requirement.source)).revision, 1);
      await expectLater(library.trash(id, true), throwsException);
    },
  );

  test('oversized or interrupted input leaves no partial blob', () async {
    final root = await Directory.systemTemp.createTemp('atlas-bound-');
    addTearDown(() => root.delete(recursive: true));
    final blobs = BlobStore(root, maxBytes: 4);
    await expectLater(
      blobs.put(Stream.value([1, 2, 3, 4, 5])),
      throwsException,
    );
    expect(await root.list().toList(), isEmpty);
    await expectLater(
      blobs.put(Stream<List<int>>.error(const FileSystemException('test'))),
      throwsException,
    );
    expect(await root.list().toList(), isEmpty);
  });
}
