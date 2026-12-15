import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:atlas_preflight/probe_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory workspace;
  late File database;

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('atlas-preflight-');
    database = File(p.join(workspace.path, 'probe.sqlite'));
  });

  tearDown(() => workspace.delete(recursive: true));

  void seedPreviousVersion() {
    final fixture = sqlite3.open(database.path);
    try {
      fixture.execute(
        'CREATE TABLE entries (id INTEGER PRIMARY KEY, title TEXT NOT NULL)',
      );
      fixture.execute('INSERT INTO entries VALUES (7, ?)', ['Seminario']);
      fixture.userVersion = 1;
    } finally {
      fixture.close();
    }
  }

  test('migrates v1 and reopens it with the original ID and title', () async {
    seedPreviousVersion();
    for (var attempt = 0; attempt < 2; attempt++) {
      final store = ProbeStore(database);
      try {
        expect(await store.titleOf(7), 'Seminario');
        final fk = await store.customSelect('PRAGMA foreign_keys').getSingle();
        expect(fk.read<int>('foreign_keys'), 1);
      } finally {
        await store.close();
      }
    }
    final migrated = sqlite3.open(database.path);
    try {
      expect(migrated.userVersion, 2);
      expect(
        migrated.select('SELECT note FROM entries').single['note'],
        isNull,
      );
    } finally {
      migrated.close();
    }
  });

  test(
    'rolls back schema and retains data after a failing migration',
    () async {
      seedPreviousVersion();
      final store = ProbeStore(database, rejectMigration: true);
      try {
        await expectLater(store.titleOf(7), throwsStateError);
      } finally {
        await store.close();
      }
      final original = sqlite3.open(database.path);
      try {
        expect(original.userVersion, 1);
        expect(
          original.select('SELECT title FROM entries').single['title'],
          'Seminario',
        );
        expect(
          original
              .select('PRAGMA table_info(entries)')
              .map((row) => row['name']),
          ['id', 'title'],
        );
      } finally {
        original.close();
      }
    },
  );

  test(
    'imports privately, handles cancellation and verifies a round trip',
    () async {
      final files = ProbeFiles(workspace);
      final fixture = utf8.encode('{"title":"Seminario"}');
      expect(await files.importFixture(null), isNull);
      final digest = await files.importFixture(Stream.value(fixture));
      expect(digest, matches(r'^[0-9a-f]{64}$'));
      expect(
        await File(p.join(workspace.path, digest!)).readAsBytes(),
        fixture,
      );
      expect(files.readFixture(files.backupFixture(fixture)), fixture);
    },
  );

  test('rejects a valid ZIP with corrupted data and its original manifest', () {
    final files = ProbeFiles(workspace);
    final bundle = ZipDecoder().decodeBytes(
      files.backupFixture(utf8.encode('{}')),
    );
    final corrupt = ZipEncoder().encode(
      Archive()
        ..addFile(bundle.findFile('manifest.json')!)
        ..addFile(ArchiveFile.bytes('data.json', utf8.encode('[]'))),
    );
    expect(() => files.readFixture(corrupt), throwsFormatException);
  });
}
