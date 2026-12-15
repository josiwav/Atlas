import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:atlas/features/continuity/continuity_repository.dart';
import 'package:atlas/features/library/library_repository.dart';
import 'package:atlas/features/organization/organization_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late AtlasDatabase database;
  late AcademicRepository academic;
  late LibraryRepository library;
  late ContinuityRepository data;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('atlas-backup-');
    database = AtlasDatabase.open(File(p.join(root.path, 'atlas.sqlite')));
    academic = AcademicRepository(database);
    final blobs = BlobStore(Directory(p.join(root.path, 'assets')));
    library = LibraryRepository(database, blobs);
    data = ContinuityRepository(
      database,
      blobs,
      Directory(p.join(root.path, 'copies')),
    );
  });

  tearDown(() async {
    await database.close();
    await root.delete(recursive: true);
  });

  test(
    'round trips snapshots and retains a separately validated previous copy',
    () async {
      final program = await academic.saveProgram(name: 'Original');
      final period = await academic.savePeriod(
        programId: program,
        name: 'Primer bloque',
        kind: 'Intensivo',
        start: DateTime(2026, 1, 4),
        end: DateTime(2026, 1, 22),
      );
      final enrollment = await academic.enroll(
        periodId: period,
        title: 'Historia',
      );
      await library.importFile(
        originalName: 'ejemplo.txt',
        contents: Stream.value(utf8.encode('Datos de ejemplo')),
      );
      final doc = (await library.documents()).single;
      await library.link(doc.latest.id, enrollment: enrollment);
      final out = await data.export();
      final preview = await data.inspect(out.file.openRead());
      try {
        expect(preview.count('programs'), 1);
        expect(preview.count('file_assets'), 1);
        await academic.saveProgram(name: 'Cambio posterior');
        await data.restore(preview);
        expect((await academic.load()).programs.single.name, 'Original');
        expect(
          (await library.linked(enrollment: enrollment)).single.digest,
          doc.latest.digest,
        );
        final retained = await data.inspect(
          (await data.previousBackup())!.openRead(),
        );
        try {
          expect(retained.count('programs'), 2);
        } finally {
          await retained.dispose();
        }
      } finally {
        await preview.dispose();
        await out.dispose();
      }
    },
  );

  test(
    'rejects unexpected ZIP names, altered hash and a truncated ZIP without modifying data',
    () async {
      await academic.saveProgram(name: 'Conservar');
      final out = await data.export();
      try {
        final original = await out.file.readAsBytes();
        final decoded = ZipDecoder().decodeBytes(original);
        final modified = Archive()
          ..addFile(
            ArchiveFile.bytes(
              'manifest.json',
              decoded.findFile('manifest.json')!.content,
            )..compression = CompressionType.none,
          )
          ..addFile(
            ArchiveFile.bytes('data.json', utf8.encode('{}'))
              ..compression = CompressionType.none,
          );
        final extra = Archive()
          ..addFile(
            ArchiveFile.bytes('other.txt', [0])
              ..compression = CompressionType.none,
          );
        for (final input in [
          original.sublist(0, 30),
          ZipEncoder().encode(modified),
          ZipEncoder().encode(extra),
        ]) {
          await expectLater(data.inspect(Stream.value(input)), throwsException);
        }
        expect((await academic.load()).programs.single.name, 'Conservar');
      } finally {
        await out.dispose();
      }
    },
  );

  test(
    'archives and reopens without changing activities or attempts',
    () async {
      final program = await academic.saveProgram(name: 'Ciencias');
      final id = await academic.savePeriod(
        programId: program,
        name: 'Bloque',
        kind: 'Semestre',
        start: DateTime(2026, 1, 1),
        end: DateTime(2026, 6, 30),
      );
      final enrollment = await academic.enroll(periodId: id, title: 'Física');
      final organization = OrganizationRepository(database);
      await organization.saveActivity(
        enrollment: enrollment,
        title: 'Laboratorio',
      );
      final period = (await academic.load()).activePeriod!;
      final notificationStates = <bool>[];
      final withNotifications = ContinuityRepository(
        database,
        library.blobs,
        Directory(p.join(root.path, 'copies')),
        onPeriodChange: () async {
          notificationStates.add(
            (await academic.load()).activePeriod!.archived,
          );
        },
      );

      expect(await data.closingCounts(id), (1, 1, 0, 0));
      await withNotifications.updatePeriodArchive(
        period,
        true,
        'Fin del período',
      );
      final archived = (await academic.load()).activePeriod!;
      expect(archived.archived, isTrue);
      await expectLater(
        organization.saveActivity(
          enrollment: enrollment,
          title: 'No permitida',
        ),
        throwsException,
      );
      await withNotifications.updatePeriodArchive(
        archived,
        false,
        'Corrección administrativa',
      );
      expect((await academic.load()).activePeriod!.archived, isFalse);
      expect(notificationStates, [true, false]);
      expect((await organization.activities(id)).single.title, 'Laboratorio');
    },
  );

  test('CSV protects formula strings and quotes Unicode text', () {
    expect(ContinuityRepository.csvCell(' =1+1'), '"\' =1+1"');
    expect(ContinuityRepository.csvCell('Álgebra, "I"'), '"Álgebra, ""I"""');
  });
}
