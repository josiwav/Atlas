import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/atlas_database.dart';
import '../academic/academic.dart';

String validatedDocumentName(String name) {
  if (name.isEmpty ||
      name == '.' ||
      name == '..' ||
      name.length > 180 ||
      name.contains('/') ||
      name.contains('\\') ||
      RegExp(r'[\x00-\x1f]').hasMatch(name)) {
    throw const AcademicInputException(
      'El archivo no tiene un nombre admitido.',
    );
  }
  return name;
}

class BlobStore {
  BlobStore(this.root, {this.maxBytes = 100 * 1024 * 1024});
  final Directory root;
  final int maxBytes;

  File file(String digest) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
      throw const FormatException('Hash de archivo inválido');
    }
    return File(p.join(root.path, digest));
  }

  Future<(String digest, int size)> put(Stream<List<int>> contents) async {
    await root.create(recursive: true);
    final stage = await root.createTemp('.import-');
    try {
      final stagedFile = File(p.join(stage.path, 'contents'));
      final writer = await stagedFile.open(mode: FileMode.write);
      var size = 0;
      try {
        await for (final chunk in contents) {
          size += chunk.length;
          if (size > maxBytes) {
            throw const AcademicInputException(
              'El archivo excede el tamaño permitido.',
            );
          }
          await writer.writeFrom(chunk);
        }
        await writer.flush();
      } finally {
        await writer.close();
      }
      final digest = (await sha256.bind(stagedFile.openRead()).single)
          .toString();
      final target = file(digest);
      if (!await target.exists() ||
          await target.length() != size ||
          (await sha256.bind(target.openRead()).single).toString() != digest) {
        await stagedFile.rename(target.path);
      }
      return (digest, size);
    } finally {
      await stage.delete(recursive: true);
    }
  }

  Future<File> verified(String digest, int expectedBytes) async {
    final stored = file(digest);
    if (!await stored.exists() ||
        await stored.length() != expectedBytes ||
        (await sha256.bind(stored.openRead()).single).toString() != digest) {
      throw const AcademicInputException(
        'El archivo local falta o su integridad no coincide.',
      );
    }
    return stored;
  }
}

class LibraryDocument {
  const LibraryDocument(
    this.id,
    this.title,
    this.tags,
    this.trashed,
    this.latest,
  );
  final int id;
  final String title;
  final String tags;
  final bool trashed;
  final LibraryVersion latest;
}

class LibraryVersion {
  const LibraryVersion(
    this.id,
    this.documentId,
    this.revision,
    this.name,
    this.digest,
    this.bytes,
    this.mime,
  );
  final int id;
  final int documentId;
  final int revision;
  final String name;
  final String digest;
  final int bytes;
  final String? mime;
}

enum Obligation {
  required('Obligatorio'),
  optional('Opcional'),
  uncertain('Por aclarar');

  const Obligation(this.label);
  final String label;
}

class ProofRequirement {
  const ProofRequirement(
    this.id,
    this.activity,
    this.source,
    this.locator,
    this.text,
    this.obligation,
    this.confirmed,
    this.checked,
    this.evidence,
  );
  final int id;
  final int activity;
  final int source;
  final String? locator;
  final String text;
  final Obligation obligation;
  final bool confirmed;
  final bool checked;
  final String? evidence;
}

class LibraryRepository {
  LibraryRepository(this._db, this.blobs, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final AtlasDatabase _db;
  final BlobStore blobs;
  final DateTime Function() _now;
  String get _stamp => _now().toUtc().toIso8601String();

  String _safeName(String original) => validatedDocumentName(
    p
        .basename(original.replaceAll('\\', '/'))
        .replaceAll(RegExp(r'[\x00-\x1f]'), '')
        .trim(),
  );

  Future<int> importFile({
    required String originalName,
    required Stream<List<int>> contents,
    String? mime,
    int? document,
  }) async {
    final name = _safeName(originalName);
    final (digest, bytes) = await blobs.put(contents);
    return _db.transaction(() async {
      final stamp = _stamp;
      await _db.customStatement(
        '''
        INSERT INTO file_assets (digest, bytes, mime, created_at) VALUES (?, ?, ?, ?)
        ON CONFLICT(digest) DO NOTHING
      ''',
        [digest, bytes, optionalText(mime), stamp],
      );
      int id;
      if (document == null) {
        final row = await _db
            .customSelect(
              '''
          INSERT INTO documents (title, created_at) VALUES (?, ?) RETURNING id
        ''',
              variables: [Variable(name), Variable(stamp)],
            )
            .getSingle();
        id = row.read<int>('id');
      } else {
        id = document;
        final row = await _db
            .customSelect(
              'SELECT id FROM documents WHERE id = ? AND trashed_at IS NULL',
              variables: [Variable(id)],
            )
            .getSingleOrNull();
        if (row == null) {
          throw const AcademicInputException(
            'Restaura el documento antes de añadir una versión.',
          );
        }
      }
      final row = await _db
          .customSelect(
            '''
        SELECT COALESCE(MAX(revision), 0) AS latest FROM file_versions WHERE document_id = ?
      ''',
            variables: [Variable(id)],
          )
          .getSingle();
      await _db.customStatement(
        '''
        INSERT INTO file_versions (document_id, asset_digest, revision, original_name, created_at)
        VALUES (?, ?, ?, ?, ?)
      ''',
        [id, digest, row.read<int>('latest') + 1, name, stamp],
      );
      return id;
    });
  }

  static const _columns =
      'v.id, v.document_id, v.revision, v.original_name, v.asset_digest, a.bytes, a.mime';
  static const _versions =
      'FROM file_versions AS v JOIN file_assets AS a ON a.digest = v.asset_digest';

  LibraryVersion _version(QueryRow row) => LibraryVersion(
    row.read<int>('id'),
    row.read<int>('document_id'),
    row.read<int>('revision'),
    row.read<String>('original_name'),
    row.read<String>('asset_digest'),
    row.read<int>('bytes'),
    row.readNullable<String>('mime'),
  );

  Future<LibraryVersion> version(int id) async => _version(
    await _db
        .customSelect(
          'SELECT $_columns $_versions WHERE v.id = ?',
          variables: [Variable(id)],
        )
        .getSingle(),
  );

  Future<List<LibraryVersion>> versions(int document) async =>
      (await _db
              .customSelect(
                'SELECT $_columns $_versions WHERE v.document_id = ? ORDER BY v.revision DESC',
                variables: [Variable(document)],
              )
              .get())
          .map(_version)
          .toList();

  Future<List<LibraryDocument>> documents({
    bool trashed = false,
    String query = '',
  }) async {
    final needle = query.trim().toLowerCase();
    return (await _db
            .customSelect(
              '''
      SELECT $_columns, d.title, d.tags, d.trashed_at $_versions JOIN documents AS d ON d.id = v.document_id
      WHERE v.revision = (SELECT MAX(revision) FROM file_versions WHERE document_id = d.id)
      AND (d.trashed_at IS NOT NULL) = ? ORDER BY d.title
    ''',
              variables: [Variable(trashed ? 1 : 0)],
            )
            .get())
        .where(
          (row) => [
            row.read<String>('title'),
            row.read<String>('tags'),
            row.read<String>('original_name'),
          ].any((text) => text.toLowerCase().contains(needle)),
        )
        .map(
          (row) => LibraryDocument(
            row.read<int>('document_id'),
            row.read<String>('title'),
            row.read<String>('tags'),
            row.readNullable<String>('trashed_at') != null,
            _version(row),
          ),
        )
        .toList();
  }

  Future<void> editDocument(
    int id,
    String title,
    String tags,
  ) => _db.customStatement(
    'UPDATE documents SET title = ?, tags = ? WHERE id = ? AND trashed_at IS NULL',
    [requiredText(title, 'el título'), tags.trim(), id],
  );

  Future<void> trash(int document, bool value) => _db.transaction(() async {
    if (value) {
      final result = await _db
          .customSelect(
            '''
        SELECT v.id FROM file_versions AS v
        WHERE v.document_id = ? AND (
          EXISTS (SELECT 1 FROM enrollment_documents WHERE version_id = v.id) OR
          EXISTS (SELECT 1 FROM activity_documents WHERE version_id = v.id) OR
          EXISTS (SELECT 1 FROM inbox_documents WHERE version_id = v.id) OR
          EXISTS (SELECT 1 FROM proof_requirements WHERE source_version_id = v.id)
        ) LIMIT 1
      ''',
            variables: [Variable(document)],
          )
          .getSingleOrNull();
      if (result != null) {
        throw const AcademicInputException(
          'El documento sigue vinculado a una materia o actividad.',
        );
      }
    }
    await _db.customStatement(
      'UPDATE documents SET trashed_at = ? WHERE id = ?',
      [value ? _stamp : null, document],
    );
  });

  Future<List<LibraryVersion>> linked({
    int? activity,
    String? enrollment,
  }) async {
    assert((activity != null) != (enrollment != null));
    final table = activity == null
        ? 'enrollment_documents'
        : 'activity_documents';
    final column = activity == null ? 'enrollment_id' : 'activity_id';
    final value = activity == null ? Variable(enrollment!) : Variable(activity);
    return (await _db
            .customSelect(
              '''
      SELECT $_columns $_versions JOIN $table AS link ON link.version_id = v.id WHERE link.$column = ?
      ORDER BY v.original_name, v.revision DESC
    ''',
              variables: [value],
            )
            .get())
        .map(_version)
        .toList();
  }

  Future<void> _writable({int? activity, String? enrollment}) async {
    final QueryRow? owner;
    if (activity != null) {
      owner = await _db
          .customSelect(
            '''
        SELECT a.id FROM activities AS a JOIN enrollments AS e ON e.id = a.enrollment_id
        JOIN periods AS p ON p.id = e.period_id
        WHERE a.id = ? AND a.canceled_at IS NULL AND p.archived_at IS NULL
      ''',
            variables: [Variable(activity)],
          )
          .getSingleOrNull();
    } else {
      owner = await _db
          .customSelect(
            '''
        SELECT e.id FROM enrollments AS e JOIN periods AS p ON p.id = e.period_id
        WHERE e.id = ? AND p.archived_at IS NULL
      ''',
            variables: [Variable(enrollment!)],
          )
          .getSingleOrNull();
    }
    if (owner == null) {
      throw const AcademicInputException('Este registro es de solo lectura.');
    }
  }

  Future<void> link(
    int version, {
    int? activity,
    String? enrollment,
    bool remove = false,
  }) => _db.transaction(() async {
    assert((activity != null) != (enrollment != null));
    await _writable(activity: activity, enrollment: enrollment);
    final table = activity == null
        ? 'enrollment_documents'
        : 'activity_documents';
    final column = activity == null ? 'enrollment_id' : 'activity_id';
    final Object owner = activity ?? enrollment!;
    if (remove) {
      await _db.customStatement(
        'DELETE FROM $table WHERE $column = ? AND version_id = ?',
        [owner, version],
      );
    } else {
      final available = await _db
          .customSelect(
            '''
        SELECT v.id FROM file_versions AS v JOIN documents AS d ON d.id = v.document_id
        WHERE v.id = ? AND d.trashed_at IS NULL
      ''',
            variables: [Variable(version)],
          )
          .getSingleOrNull();
      if (available == null) {
        throw const AcademicInputException(
          'Selecciona un documento disponible.',
        );
      }
      await _db.customStatement(
        'INSERT INTO $table VALUES (?, ?) ON CONFLICT DO NOTHING',
        [owner, version],
      );
    }
  });

  Future<List<ProofRequirement>> requirements(int activity) async =>
      (await _db
              .customSelect(
                'SELECT * FROM proof_requirements WHERE activity_id = ? ORDER BY id',
                variables: [Variable(activity)],
              )
              .get())
          .map(
            (row) => ProofRequirement(
              row.read<int>('id'),
              activity,
              row.read<int>('source_version_id'),
              row.readNullable<String>('locator'),
              row.read<String>('text'),
              Obligation.values.byName(row.read<String>('obligation')),
              row.read<int>('confirmed') == 1,
              row.read<int>('checked') == 1,
              row.readNullable<String>('evidence_note'),
            ),
          )
          .toList();

  Future<void> saveRequirement({
    int? id,
    required int activity,
    required int source,
    String? locator,
    required String text,
    required Obligation obligation,
    required bool confirmed,
    required bool checked,
    String? evidence,
  }) => _db.transaction(() async {
    await _writable(activity: activity);
    final note = optionalText(evidence);
    if (checked && (!confirmed || note == null)) {
      throw const AcademicInputException(
        'Confirma la interpretación y añade evidencia antes de marcar.',
      );
    }
    final available = (await linked(
      activity: activity,
    )).any((version) => version.id == source);
    if (id == null && !available) {
      throw const AcademicInputException(
        'Selecciona una versión vinculada a la actividad.',
      );
    }
    final fields = [
      source,
      optionalText(locator),
      requiredText(text, 'el requisito'),
      obligation.name,
      confirmed ? 1 : 0,
      checked ? 1 : 0,
      note,
    ];
    if (id == null) {
      await _db.customStatement(
        '''
        INSERT INTO proof_requirements (source_version_id, locator, text, obligation, confirmed, checked, evidence_note, activity_id)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ''',
        [...fields, activity],
      );
    } else {
      await _db.customStatement(
        '''
        UPDATE proof_requirements SET source_version_id = ?, locator = ?, text = ?, obligation = ?,
        confirmed = ?, checked = ?, evidence_note = ? WHERE id = ? AND activity_id = ?
      ''',
        [...fields, id, activity],
      );
    }
  });
}
