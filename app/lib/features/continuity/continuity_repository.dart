import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:timezone/timezone.dart' as tz;

import '../../core/app_version.dart';
import '../../core/storage/atlas_database.dart';
import '../academic/academic.dart';
import '../library/library_repository.dart';

typedef Rows = List<Map<String, Object?>>;

const _tables = [
  'settings',
  'profile',
  'programs',
  'periods',
  'study_methods',
  'study_windows',
  'courses',
  'enrollments',
  'academic_context',
  'onboarding_draft',
  'activities',
  'activity_subtasks',
  'submissions',
  'events',
  'event_exceptions',
  'inbox_items',
  'grade_schemes',
  'grade_components',
  'grade_records',
  'grade_observations',
  'file_assets',
  'documents',
  'file_versions',
  'enrollment_documents',
  'activity_documents',
  'proof_requirements',
  'period_changes',
  'activity_drafts',
  'activity_deadline_changes',
  'inbox_documents',
];

Future<void> createContinuitySchema(AtlasDatabase database) =>
    database.customStatement('''
  CREATE TABLE period_changes (
    id INTEGER PRIMARY KEY,
    period_id TEXT NOT NULL REFERENCES periods(id),
    action TEXT NOT NULL CHECK (action IN ('archived', 'reopened')),
    reason TEXT NOT NULL CHECK (length(trim(reason)) > 0),
    created_at TEXT NOT NULL
  )
''');

enum RestorePhase { applying }

class BackupLease {
  const BackupLease(this.directory, this.file);
  final Directory directory;
  final File file;

  Future<void> dispose() => directory.delete(recursive: true);
}

class BackupPreview {
  const BackupPreview._(
    this.directory,
    this._rowsByTable,
    this._assets,
    this.createdAt,
  );
  final Directory directory;
  final Map<String, Rows> _rowsByTable;
  final Map<String, File> _assets;
  final DateTime createdAt;

  int count(String table) => _rowsByTable[table]!.length;
  Future<void> dispose() => directory.delete(recursive: true);
}

class _StagingDatabase extends AtlasDatabase {
  _StagingDatabase()
    : super(
        NativeDatabase.memory(
          setup: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
}

class ContinuityRepository {
  ContinuityRepository(this._db, this.blobs, this._root, {this.onPeriodChange});
  final AtlasDatabase _db;
  final BlobStore blobs;
  final Directory _root;
  final Future<void> Function()? onPeriodChange;

  static const maxZipBytes = 256 * 1024 * 1024;
  static const maxDataBytes = 8 * 1024 * 1024;
  static const maxManifestBytes = 2 * 1024 * 1024;
  static const maxEntries = 10000;

  Future<Directory> _stage(String prefix) async {
    await _root.create(recursive: true);
    return _root.createTemp(prefix);
  }

  Future<Map<String, Rows>> _snapshot(AtlasDatabase database) =>
      database.transaction(() async {
        return {
          for (final table in _tables)
            table:
                (await database
                        .customSelect('SELECT * FROM "$table" ORDER BY rowid')
                        .get())
                    .map((row) => row.data)
                    .toList(),
        };
      });

  Future<BackupLease> export() async {
    final stage = await _stage('export-');
    final now = DateTime.now().toUtc();
    final output = File(
      p.join(stage.path, 'atlas-backup-${civilDate(now)}.atlas.zip'),
    );
    try {
      final snapshot = await _snapshot(_db);
      final data = File(p.join(stage.path, 'data.json'));
      await data.writeAsString(jsonEncode({'tables': snapshot}), flush: true);
      if (await data.length() > maxDataBytes) {
        throw const FormatException(
          'El conjunto supera el límite de la copia.',
        );
      }
      final files = <String, File>{'data.json': data};
      var total = await data.length();
      for (final asset in snapshot['file_assets']!) {
        final digest = asset['digest'] as String;
        final size = asset['bytes'] as int;
        total += size;
        if (size > blobs.maxBytes ||
            total > maxZipBytes ||
            files.length >= maxEntries - 1) {
          throw const FormatException(
            'El conjunto supera el límite de la copia.',
          );
        }
        files['assets/$digest'] = await blobs.verified(digest, size);
      }
      final entries = [
        for (final entry in files.entries)
          {
            'path': entry.key,
            'sizeBytes': await entry.value.length(),
            'sha256': (await sha256.bind(entry.value.openRead()).single)
                .toString(),
          },
      ];
      final manifest = File(p.join(stage.path, 'manifest.json'));
      await manifest.writeAsString(
        jsonEncode({
          'formatVersion': 1,
          'schemaVersion': _db.schemaVersion,
          'appVersion': atlasVersion,
          'createdAtUtc': now.toIso8601String(),
          'profileId': snapshot['profile']!.firstOrNull?['id'],
          'entries': entries,
        }),
        flush: true,
      );
      final encoder = ZipFileEncoder()
        ..create(output.path, level: ZipFileEncoder.store);
      try {
        await encoder.addFile(manifest, 'manifest.json');
        for (final entry in files.entries) {
          await encoder.addFile(entry.value, entry.key);
        }
      } finally {
        encoder.closeSync();
      }
      final verified = await inspect(output.openRead());
      await verified.dispose();
      return BackupLease(stage, output);
    } catch (_) {
      await stage.delete(recursive: true);
      rethrow;
    }
  }

  Future<BackupPreview> inspect(Stream<List<int>> source) async {
    final stage = await _stage('validate-');
    try {
      final raw = File(p.join(stage.path, 'source.zip'));
      final writer = await raw.open(mode: FileMode.write);
      var bytes = 0;
      try {
        await for (final chunk in source) {
          bytes += chunk.length;
          if (bytes > maxZipBytes) {
            throw const FormatException('La copia supera el límite de tamaño.');
          }
          await writer.writeFrom(chunk);
        }
      } finally {
        await writer.close();
      }
      if (bytes < 22) {
        throw const FormatException('El archivo ZIP está incompleto.');
      }
      final tail = await raw.open();
      final int expectedEntries;
      try {
        await tail.setPosition(bytes - 22);
        final marker = ByteData.sublistView(await tail.read(22));
        expectedEntries = marker.getUint16(10, Endian.little);
        final centralSize = marker.getUint32(12, Endian.little);
        final centralOffset = marker.getUint32(16, Endian.little);
        if (marker.getUint32(0, Endian.little) != 0x06054b50 ||
            marker.getUint16(4, Endian.little) != 0 ||
            marker.getUint16(6, Endian.little) != 0 ||
            marker.getUint16(8, Endian.little) != expectedEntries ||
            marker.getUint16(20, Endian.little) != 0 ||
            expectedEntries < 2 ||
            expectedEntries > maxEntries ||
            centralOffset + centralSize != bytes - 22) {
          throw const FormatException(
            'El directorio de la copia no es compatible.',
          );
        }
      } finally {
        await tail.close();
      }
      final input = InputFileStream(raw.path);
      try {
        final headers = ZipDirectory()..read(input, verify: true);
        if (headers.filePosition < 0 ||
            headers.fileHeaders.length != expectedEntries) {
          throw const FormatException('El directorio ZIP no es válido.');
        }
        final paths = <String>{};
        var total = 0;
        for (final header in headers.fileHeaders) {
          final local = header.file;
          final name = header.filename;
          final size = header.uncompressedSize;
          final limit = name == 'manifest.json'
              ? maxManifestBytes
              : name == 'data.json'
              ? maxDataBytes
              : blobs.maxBytes;
          final mode = (header.externalFileAttributes >> 16) & 0xf000;
          total += size;
          if (!_validPath(name) ||
              !paths.add(name) ||
              local == null ||
              local.filename != name ||
              header.compressionMethod != 0 ||
              local.compressionMethod != CompressionType.none ||
              size < 0 ||
              size > limit ||
              size != header.compressedSize ||
              local.uncompressedSize != size ||
              local.compressedSize != size ||
              total > maxZipBytes ||
              (mode != 0 && mode != 0x8000) ||
              (header.generalPurposeBitFlag & 1) != 0) {
            throw const FormatException(
              'La copia contiene una entrada ZIP no admitida.',
            );
          }
        }
        input.position = 0;
        final zip = ZipDecoder().decodeStream(
          input,
          verify: true,
          throwOnError: true,
        );
        final descriptor = zip.findFile('manifest.json');
        final data = zip.findFile('data.json');
        if (descriptor == null ||
            data == null ||
            !descriptor.isFile ||
            !data.isFile) {
          throw const FormatException(
            'La copia debe incluir manifiesto y datos.',
          );
        }
        final manifest = _map(jsonDecode(utf8.decode(descriptor.content)));
        if (manifest['formatVersion'] != 1 ||
            manifest['schemaVersion'] != _db.schemaVersion ||
            manifest['createdAtUtc'] is! String ||
            manifest['appVersion'] is! String) {
          throw const FormatException(
            'La versión de esta copia no es compatible.',
          );
        }
        final verifiedAt = DateTime.parse(manifest['createdAtUtc'] as String);
        if (!verifiedAt.isUtc) {
          throw const FormatException(
            'La fecha de la copia debe estar en UTC.',
          );
        }
        final declared = manifest['entries'] as List<dynamic>;
        final covered = <String>{};
        final files = <String, File>{};
        for (final value in declared) {
          final entry = _map(value);
          final name = entry['path'];
          if (name is! String ||
              name == 'manifest.json' ||
              !_validPath(name) ||
              !covered.add(name)) {
            throw const FormatException(
              'El manifiesto incluye una ruta inválida o repetida.',
            );
          }
          final item = zip.findFile(name);
          if (item == null ||
              !item.isFile ||
              item.isSymbolicLink ||
              item.size != entry['sizeBytes']) {
            throw const FormatException(
              'Falta una entrada declarada o su tamaño difiere.',
            );
          }
          final destination = File(p.join(stage.path, p.basename(name)));
          final sink = OutputFileStream(destination.path);
          try {
            item.writeContent(sink);
          } finally {
            sink.closeSync();
          }
          final digest = (await sha256.bind(destination.openRead()).single)
              .toString();
          if (await destination.length() != item.size ||
              entry['sha256'] != digest ||
              (name.startsWith('assets/') && p.basename(name) != digest)) {
            throw const FormatException(
              'Falló la comprobación de integridad de una entrada.',
            );
          }
          files[name] = destination;
        }
        if (covered.length != paths.length - 1 ||
            !covered.contains('data.json')) {
          throw const FormatException(
            'El manifiesto no cubre todas las entradas.',
          );
        }
        final tableData = _map(
          _map(
            jsonDecode(await files.remove('data.json')!.readAsString()),
          )['tables'],
        );
        final rows = await _rows(tableData);
        if (manifest['profileId'] != rows['profile']!.firstOrNull?['id']) {
          throw const FormatException(
            'El perfil del manifiesto no coincide con el conjunto.',
          );
        }
        if (rows['file_assets']!.length != files.length ||
            rows['file_assets']!.any(
              (asset) => !files.containsKey('assets/${asset['digest']}'),
            )) {
          throw const FormatException(
            'El inventario de archivos no coincide con los datos.',
          );
        }
        for (final asset in rows['file_assets']!) {
          if (await files['assets/${asset['digest']}']!.length() !=
              asset['bytes']) {
            throw const FormatException(
              'Los tamaños de los archivos no coinciden.',
            );
          }
        }
        return BackupPreview._(stage, rows, files, verifiedAt);
      } finally {
        await input.close();
      }
    } catch (_) {
      await stage.delete(recursive: true);
      rethrow;
    }
  }

  static bool _validPath(String path) =>
      path == 'data.json' ||
      path == 'manifest.json' ||
      RegExp(r'^assets/[0-9a-f]{64}$').hasMatch(path);

  static Map<String, Object?> _map(Object? input) =>
      Map<String, Object?>.from(input as Map);

  Future<Map<String, Rows>> _rows(Map<String, Object?> data) async {
    if (data.length != _tables.length ||
        _tables.any((name) => !data.containsKey(name))) {
      throw const FormatException('El inventario de tablas es incompatible.');
    }
    final staging = _StagingDatabase();
    try {
      final parsed = <String, Rows>{};
      for (final table in _tables) {
        final schema = (await staging
            .customSelect('PRAGMA table_info("$table")')
            .get());
        final columns = {
          for (final column in schema)
            column.read<String>('name'): column.read<String>('type'),
        };
        final rows = (data[table] as List).map(_map).toList();
        for (final row in rows) {
          if (row.length != columns.length ||
              columns.entries.any(
                (column) =>
                    !row.containsKey(column.key) ||
                    !_typeMatches(column.value, row[column.key]),
              )) {
            throw const FormatException(
              'Hay columnas o tipos de datos incompatibles.',
            );
          }
        }
        parsed[table] = rows;
      }
      if (parsed['settings']!.length != 1) {
        throw const FormatException('Faltan ajustes de aplicación.');
      }
      _validateDomain(parsed);
      await _replace(staging, parsed);
      return parsed;
    } finally {
      await staging.close();
    }
  }

  void _validateDomain(Map<String, Rows> data) {
    const dateColumns = {
      'periods': ['starts_on', 'ends_on'],
      'events': ['first_date', 'series_end'],
      'event_exceptions': ['original_date', 'override_date'],
    };
    for (final entry in dateColumns.entries) {
      for (final row in data[entry.key]!) {
        for (final column in entry.value) {
          final date = row[column] as String?;
          if (date != null) _checkDate(date);
        }
      }
    }
    for (final event in data['events']!) {
      _checkZone(event['zone'] as String);
    }
    for (final activity in data['activities']!) {
      final value = activity['due_value'] as String?;
      if (value == null) continue;
      _checkZone(activity['zone'] as String);
      if (activity['due_kind'] == 'civil') {
        _checkDate(value);
      } else if (!DateTime.parse(value).isUtc) {
        throw const FormatException(
          'La fecha de vencimiento debe expresar un instante UTC.',
        );
      }
    }
    for (final file in data['file_versions']!) {
      validatedDocumentName(file['original_name'] as String);
    }
  }

  void _checkDate(String date) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null || civilDate(parsed) != date) {
      throw const FormatException(
        'La copia incluye una fecha civil no válida.',
      );
    }
  }

  void _checkZone(String name) {
    if (name == 'UTC') return;
    try {
      tz.getLocation(name);
    } on tz.LocationNotFoundException {
      throw const FormatException(
        'La copia incluye una zona horaria no válida.',
      );
    }
  }

  bool _typeMatches(String type, Object? value) =>
      value == null ||
      switch (type) {
        'TEXT' => value is String,
        'INTEGER' => value is int,
        _ => false,
      };

  Future<void> _replace(
    AtlasDatabase database,
    Map<String, Rows> data, {
    void Function(RestorePhase)? onPhase,
  }) => database.transaction(() async {
    await database.customStatement('PRAGMA defer_foreign_keys = ON');
    await database.customStatement('DELETE FROM reminders');
    await database.customStatement('DELETE FROM event_reminders');
    for (final tab in _tables.reversed) {
      await database.customStatement('DELETE FROM "$tab"');
    }
    onPhase?.call(RestorePhase.applying);
    for (final tab in _tables) {
      for (final row in data[tab]!) {
        final columns = row.keys.map((key) => '"$key"').join(', ');
        final placeholders = List.filled(row.length, '?').join(', ');
        await database.customStatement(
          'INSERT INTO "$tab" ($columns) VALUES ($placeholders)',
          row.values.toList(),
        );
      }
    }
    if ((await database.customSelect('PRAGMA foreign_key_check').get())
        .isNotEmpty) {
      throw const FormatException('La copia contiene relaciones inexistentes.');
    }
    final integrity = await database
        .customSelect('PRAGMA quick_check')
        .getSingle();
    if (integrity.data.values.single != 'ok') {
      throw const FormatException('La comprobación de SQLite falló.');
    }
  });

  /// Copy files by digest before replacing records in one SQLite transaction.
  /// On failure, the previous rows remain active and their blobs stay readable.
  File get _rollback => File(p.join(_root.path, 'last-before-restore.zip'));

  Future<File?> previousBackup() async =>
      await _rollback.exists() ? _rollback : null;

  Future<void> restore(
    BackupPreview incoming, {
    void Function(RestorePhase)? onPhase,
  }) async {
    final retained = await export();
    try {
      await retained.file.rename(_rollback.path);
      for (final file in incoming._assets.values) {
        final (digest, _) = await blobs.put(file.openRead());
        if (p.basename(file.path) != digest) {
          throw const FormatException(
            'Un archivo cambió tras la verificación.',
          );
        }
      }
      await _replace(_db, incoming._rowsByTable, onPhase: onPhase);
    } finally {
      await retained.dispose();
    }
  }

  Future<Uint8List> exportCoursesCsv() async {
    final rows = await _db.customSelect('''
      SELECT p.name AS programa, q.name AS periodo, c.title AS materia,
        e.attempt AS intento, e.state AS estado, c.credits AS creditos
      FROM enrollments e
      JOIN programs p ON p.id = e.program_id JOIN periods q ON q.id = e.period_id
      JOIN courses c ON c.id = e.course_id ORDER BY p.name, q.starts_on, c.title, e.attempt
    ''').get();
    final csv = StringBuffer(
      'Programa,Período,Materia,Intento,Estado,Créditos\r\n',
    );
    for (final row in rows) {
      csv.writeln('${row.data.values.map(csvCell).join(',')}\r');
    }
    return Uint8List.fromList(utf8.encode('\ufeff$csv'));
  }

  static String csvCell(Object? value) {
    var text = value?.toString() ?? '';
    if (value is String && RegExp(r'^(\s*[=+@-]|[\t\r\n])').hasMatch(text)) {
      text = "'$text";
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  Future<(int, int, int, int)> closingCounts(String period) async {
    final row = await _db
        .customSelect(
          '''
      WITH enrolled AS (SELECT id FROM enrollments WHERE period_id = ?)
      SELECT
        (SELECT COUNT(*) FROM enrolled) AS enrolled,
        (SELECT COUNT(*) FROM activities a WHERE a.enrollment_id IN enrolled AND
          a.canceled_at IS NULL AND COALESCE((SELECT kind FROM submissions WHERE activity_id = a.id ORDER BY id DESC LIMIT 1), '') != 'delivered') AS activities,
        (SELECT COUNT(*) FROM grade_components c JOIN grade_schemes s ON c.scheme_id = s.id
          WHERE s.enrollment_id IN enrolled AND s.version = (SELECT MAX(version) FROM grade_schemes WHERE enrollment_id = s.enrollment_id)
          AND COALESCE((SELECT status FROM grade_records WHERE component_id = c.id ORDER BY id DESC LIMIT 1), 'pending') IN ('pending', 'absent')) AS grades,
        (SELECT COUNT(*) FROM enrollment_documents WHERE enrollment_id IN enrolled) +
          (SELECT COUNT(*) FROM activity_documents WHERE activity_id IN (SELECT id FROM activities WHERE enrollment_id IN enrolled)) AS attachments
    ''',
          variables: [Variable(period)],
        )
        .getSingle();
    return (
      row.read<int>('enrolled'),
      row.read<int>('activities'),
      row.read<int>('grades'),
      row.read<int>('attachments'),
    );
  }

  Future<void> updatePeriodArchive(
    Period period,
    bool archive,
    String explanation,
  ) async {
    await _db.transaction(() async {
      final reason = requiredText(explanation, 'el motivo');
      final now = DateTime.now().toUtc().toIso8601String();
      final changed = await _db.customUpdate(
        '''
      UPDATE periods SET archived_at = ?, updated_at = ?
      WHERE id = ? AND (archived_at IS NULL) = ?
    ''',
        variables: [
          Variable(archive ? now : null),
          Variable(now),
          Variable(period.id),
          Variable(archive ? 1 : 0),
        ],
      );
      if (changed != 1) {
        throw const AcademicInputException('El período ya cambió de estado.');
      }
      await _db.customStatement(
        'INSERT INTO period_changes (period_id, action, reason, created_at) VALUES (?, ?, ?, ?)',
        [period.id, archive ? 'archived' : 'reopened', reason, now],
      );
    });
    await onPeriodChange?.call();
  }
}
