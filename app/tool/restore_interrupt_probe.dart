import 'dart:io';

import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/continuity/continuity_repository.dart';
import 'package:atlas/features/library/library_repository.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

Future<void> main(List<String> arguments) async {
  if (arguments.length != 2) {
    exitCode = 64;
    return;
  }
  final root = Directory(arguments.first);
  if (!p.basename(root.path).startsWith('atlas-restore-crash-') ||
      !await File(p.join(root.path, 'fixture-only')).exists()) {
    exitCode = 64;
    return;
  }
  final database = AtlasDatabase(
    NativeDatabase(
      File(p.join(root.path, 'atlas.sqlite')),
      setup: (db) {
        db.execute('PRAGMA foreign_keys = ON');
        db.execute('PRAGMA journal_mode = WAL');
      },
    ),
  );
  final blobs = BlobStore(Directory(p.join(root.path, 'assets')));
  final copies = ContinuityRepository(
    database,
    blobs,
    Directory(p.join(root.path, 'copies')),
  );
  final incoming = await copies.inspect(File(arguments.last).openRead());
  try {
    await copies.restore(
      incoming,
      onPhase: (phase) {
        if (phase == RestorePhase.applying) {
          // A fresh subprocess owns this disposable fixture. Interrupt it
          // after the deletes and before the new records can be committed.
          Process.killPid(pid, ProcessSignal.sigkill);
        }
      },
    );
  } finally {
    await incoming.dispose();
    await database.close();
  }
}
