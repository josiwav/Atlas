import 'dart:io';

import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:atlas/features/continuity/continuity_repository.dart';
import 'package:atlas/features/library/library_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test(
    'forced process exit during restore retains the committed database',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'atlas-restore-crash-',
      );
      addTearDown(() => root.delete(recursive: true));
      await File(
        p.join(root.path, 'fixture-only'),
      ).writeAsString('synthetic fixture');
      final file = File(p.join(root.path, 'atlas.sqlite'));
      final storage = Directory(p.join(root.path, 'copies'));
      final blobs = BlobStore(Directory(p.join(root.path, 'assets')));
      final original = AtlasDatabase.open(file);
      late BackupLease incoming;
      try {
        final academic = AcademicRepository(original);
        await academic.saveProgram(name: 'Contenido de la copia');
        incoming = await ContinuityRepository(
          original,
          blobs,
          storage,
        ).export();
        await academic.saveProgram(name: 'Datos vigentes');
      } finally {
        await original.close();
      }
      final crash = await Process.run('dart', [
        'run',
        'tool/restore_interrupt_probe.dart',
        root.path,
        incoming.file.path,
      ]);
      expect(crash.exitCode, -9, reason: crash.stderr.toString());
      final reopened = AtlasDatabase.open(file);
      try {
        final programs = (await AcademicRepository(reopened).load()).programs;
        expect(programs.map((item) => item.name), [
          'Contenido de la copia',
          'Datos vigentes',
        ]);
        final copies = ContinuityRepository(reopened, blobs, storage);
        final retained = await copies.inspect(
          (await copies.previousBackup())!.openRead(),
        );
        try {
          expect(retained.count('programs'), 2);
        } finally {
          await retained.dispose();
        }
      } finally {
        await reopened.close();
        await incoming.dispose();
      }
    },
    skip: !Platform.isLinux && !Platform.isMacOS,
  );
}
