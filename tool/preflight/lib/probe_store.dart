import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

class ProbeStore extends GeneratedDatabase {
  ProbeStore(File file, {this.rejectMigration = false})
    : super(
        NativeDatabase(
          file,
          setup: (db) {
            db.execute('PRAGMA foreign_keys = ON');
          },
        ),
      );

  final bool rejectMigration;

  @override
  int get schemaVersion => 2;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement('''
        CREATE TABLE entries (
          id INTEGER PRIMARY KEY,
          title TEXT NOT NULL,
          note TEXT DEFAULT NULL
        )
      ''');
    },
    onUpgrade: (_, from, to) async {
      if (from != 1 || to != 2) {
        throw StateError('Versión de prueba no admitida: $from → $to');
      }
      await transaction(() async {
        await customStatement('ALTER TABLE entries ADD COLUMN note TEXT');
        if (rejectMigration) {
          throw StateError('Fallo de migración provocado');
        }
      });
    },
  );

  Future<void> record(int id, String title) async {
    await customStatement('INSERT INTO entries (id, title) VALUES (?, ?)', [
      id,
      title,
    ]);
  }

  Future<String> titleOf(int id) async {
    final row = await customSelect(
      'SELECT title FROM entries WHERE id = ?',
      variables: [Variable(id)],
    ).getSingle();
    return row.read<String>('title');
  }
}

class ProbeFiles {
  ProbeFiles(this.directory);

  final Directory directory;
  static const maxFixtureBytes = 64 * 1024;

  Future<String?> importFixture(Stream<List<int>>? input) async {
    if (input == null) return null;
    await directory.create(recursive: true);
    final staging = await directory.createTemp('import-');
    try {
      final destination = File(p.join(staging.path, 'fixture'));
      final output = await destination.open(mode: FileMode.write);
      var bytes = 0;
      try {
        await for (final chunk in input) {
          bytes += chunk.length;
          if (bytes > maxFixtureBytes) {
            throw const FormatException('El fixture supera el límite');
          }
          await output.writeFrom(chunk);
        }
      } finally {
        await output.close();
      }
      final digest = (await sha256.bind(destination.openRead()).single)
          .toString();
      await destination.rename(p.join(directory.path, digest));
      return digest;
    } finally {
      await staging.delete(recursive: true);
    }
  }

  List<int> backupFixture(List<int> data) {
    if (data.length > maxFixtureBytes) {
      throw const FormatException('El fixture supera el límite');
    }
    final manifest = utf8.encode(
      jsonEncode({
        'formatVersion': 1,
        'sizeBytes': data.length,
        'sha256': sha256.convert(data).toString(),
      }),
    );
    return ZipEncoder().encode(
      Archive()
        ..addFile(ArchiveFile.bytes('manifest.json', manifest))
        ..addFile(ArchiveFile.bytes('data.json', data)),
    );
  }

  // Reads only the two fixed-name entries of this internally generated PoC.
  // Production ZIP input requires bounded decompression and a full manifest.
  List<int> readFixture(List<int> zip) {
    final archive = ZipDecoder().decodeBytes(zip, verify: true);
    if (archive.length != 2) {
      throw const FormatException('Entradas de copia inesperadas');
    }
    final manifest = archive.findFile('manifest.json');
    final contents = archive.findFile('data.json');
    if (manifest == null ||
        contents == null ||
        manifest.size > 1024 ||
        contents.size > maxFixtureBytes) {
      throw const FormatException('Copia de prueba inválida');
    }
    final header = jsonDecode(utf8.decode(manifest.content));
    final data = contents.content;
    if (header is! Map<String, dynamic> ||
        header['formatVersion'] != 1 ||
        header['sizeBytes'] != data.length ||
        header['sha256'] != sha256.convert(data).toString()) {
      throw const FormatException('Integridad de la copia incorrecta');
    }
    return data;
  }
}
