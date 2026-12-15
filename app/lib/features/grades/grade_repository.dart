import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/storage/atlas_database.dart';
import '../academic/academic.dart';
import 'grade_engine.dart';

class GradeVersion {
  const GradeVersion(
    this.id,
    this.version,
    this.mode,
    this.minimum,
    this.maximum,
    this.labels,
    this.pointsExempt,
  );
  final int id;
  final int version;
  final GradeMode mode;
  final Exact? minimum;
  final Exact? maximum;
  final List<String> labels;
  final bool pointsExempt;
}

class GradeComponent {
  const GradeComponent(this.id, this.name, this.input, {this.linkedActivity});
  final int id;
  final String name;
  final GradeInput input;
  final String? linkedActivity;
}

class GradeHistoryEntry {
  const GradeHistoryEntry(this.status, this.value, this.note, this.instant);
  final GradeStatus status;
  final String? value;
  final String? note;
  final DateTime instant;
}

class GradeRepository {
  GradeRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final AtlasDatabase _db;
  final DateTime Function() _now;
  String get _stamp => _now().toUtc().toIso8601String();

  Future<void> _open(String enrollment) async {
    final row = await _db
        .customSelect(
          '''
      SELECT e.id FROM enrollments AS e JOIN periods AS p ON p.id = e.period_id
      WHERE e.id = ? AND p.archived_at IS NULL
    ''',
          variables: [Variable(enrollment)],
        )
        .getSingleOrNull();
    if (row == null) {
      throw const AcademicInputException(
        'Esta inscripción es de solo lectura.',
      );
    }
  }

  Future<List<GradeVersion>> versions(String enrollment) async =>
      (await _db
              .customSelect(
                '''
    SELECT * FROM grade_schemes WHERE enrollment_id = ? ORDER BY version DESC
  ''',
                variables: [Variable(enrollment)],
              )
              .get())
          .map(_version)
          .toList();

  GradeVersion _version(QueryRow row) {
    final minimum = row.readNullable<String>('scale_min');
    final maximum = row.readNullable<String>('scale_max');
    return GradeVersion(
      row.read<int>('id'),
      row.read<int>('version'),
      GradeMode.values.byName(row.read<String>('mode')),
      minimum == null ? null : Exact.parse(minimum),
      maximum == null ? null : Exact.parse(maximum),
      List<String>.from(jsonDecode(row.read<String>('labels')) as List),
      row.read<int>('points_exempt') == 1,
    );
  }

  Future<void> createScheme(
    String enrollment,
    GradeMode mode, {
    String? minimum,
    String? maximum,
    List<String> labels = const [],
    bool pointsExempt = false,
  }) => _db.transaction(() async {
    await _open(enrollment);
    if (mode == GradeMode.weights) {
      if (minimum == null ||
          maximum == null ||
          Exact.parse(maximum).compareTo(Exact.parse(minimum)) <= 0) {
        throw const AcademicInputException(
          'El máximo de la escala debe superar al mínimo.',
        );
      }
    }
    final cleanLabels = labels.map(optionalText).nonNulls.toSet().toList();
    if (mode == GradeMode.qualitative && cleanLabels.isEmpty) {
      throw const AcademicInputException(
        'Añade las etiquetas cualitativas permitidas.',
      );
    }
    final previous = await versions(enrollment);
    await _db.customStatement(
      '''
      INSERT INTO grade_schemes (enrollment_id, version, mode, scale_min, scale_max, labels, points_exempt, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ''',
      [
        enrollment,
        previous.isEmpty ? 1 : previous.first.version + 1,
        mode.name,
        minimum?.trim().replaceAll(',', '.'),
        maximum?.trim().replaceAll(',', '.'),
        jsonEncode(cleanLabels),
        pointsExempt ? 1 : 0,
        _stamp,
      ],
    );
  });

  Future<List<GradeComponent>> components(GradeVersion version) async =>
      (await _db
              .customSelect(
                '''
    SELECT c.*, r.status, r.value, a.title AS linked FROM grade_components AS c
    LEFT JOIN activities AS a ON a.id = c.activity_id
    LEFT JOIN grade_records AS r ON r.id = (
      SELECT id FROM grade_records WHERE component_id = c.id ORDER BY id DESC LIMIT 1
    ) WHERE c.scheme_id = ? ORDER BY c.id
  ''',
                variables: [Variable(version.id)],
              )
              .get())
          .map((row) {
            final maximum = row.readNullable<String>('maximum');
            final value = row.readNullable<String>('value');
            final status = row.readNullable<String>('status');
            return GradeComponent(
              row.read<int>('id'),
              row.read<String>('name'),
              GradeInput(
                status: status == null
                    ? GradeStatus.pending
                    : GradeStatus.values.byName(status),
                maximum: maximum == null ? null : Exact.parse(maximum),
                weight: row.readNullable<int>('weight'),
                value: value != null && version.mode != GradeMode.qualitative
                    ? Exact.parse(value)
                    : null,
                label: version.mode == GradeMode.qualitative ? value : null,
              ),
              linkedActivity: row.readNullable<String>('linked'),
            );
          })
          .toList();

  Future<void> _active(String enrollment, GradeVersion version) async {
    await _open(enrollment);
    final schemes = await versions(enrollment);
    if (schemes.isEmpty || schemes.first.id != version.id) {
      throw const AcademicInputException(
        'El esquema histórico es de solo lectura.',
      );
    }
  }

  Future<void> addComponent(
    String enrollment,
    GradeVersion version,
    String title,
    String? amount, {
    int? activityId,
  }) => _db.transaction(() async {
    await _active(enrollment, version);
    if (activityId != null) {
      final activity = await _db
          .customSelect(
            '''
        SELECT id FROM activities WHERE id = ? AND enrollment_id = ? AND canceled_at IS NULL
      ''',
            variables: [Variable(activityId), Variable(enrollment)],
          )
          .getSingleOrNull();
      if (activity == null) {
        throw const AcademicInputException(
          'La actividad no pertenece a esta materia.',
        );
      }
      final duplicate = await _db
          .customSelect(
            '''
        SELECT id FROM grade_components WHERE scheme_id = ? AND activity_id = ?
      ''',
            variables: [Variable(version.id), Variable(activityId)],
          )
          .getSingleOrNull();
      if (duplicate != null) {
        throw const AcademicInputException(
          'La actividad ya está vinculada en este esquema.',
        );
      }
    }

    final rows = await _db
        .customSelect(
          '''
        SELECT r.id FROM grade_records AS r JOIN grade_components AS c ON c.id = r.component_id
        WHERE c.scheme_id = ? LIMIT 1
      ''',
          variables: [Variable(version.id)],
        )
        .getSingleOrNull();
    if (rows != null) {
      throw const AcademicInputException(
        'Crea una nueva versión para cambiar la regla después de usarla.',
      );
    }
    String? maximum;
    int? weight;
    if (version.mode != GradeMode.qualitative) {
      final value = Exact.parse(amount ?? '');
      if (value.compareTo(Exact.integer(0)) <= 0) {
        throw const AcademicInputException('El valor debe ser mayor que cero.');
      }
      if (version.mode == GradeMode.points) {
        maximum = amount!.trim().replaceAll(',', '.');
      } else {
        final scaled = value * Exact.integer(100);
        if (scaled.denominator != BigInt.one ||
            scaled.compareTo(Exact.integer(10000)) > 0) {
          throw const AcademicInputException(
            'El peso admite hasta dos decimales y no puede superar 100 %.',
          );
        }
        weight = scaled.numerator.toInt();
      }
    }
    await _db.customStatement(
      'INSERT INTO grade_components (scheme_id, name, maximum, weight, activity_id) VALUES (?, ?, ?, ?, ?)',
      [
        version.id,
        requiredText(title, 'el nombre'),
        maximum,
        weight,
        activityId,
      ],
    );
  });

  Future<List<(int, String)>> availableActivities(String enrollment) async =>
      (await _db
              .customSelect(
                'SELECT id, title FROM activities WHERE enrollment_id = ? AND canceled_at IS NULL ORDER BY title',
                variables: [Variable(enrollment)],
              )
              .get())
          .map((row) => (row.read<int>('id'), row.read<String>('title')))
          .toList();

  Future<List<GradeHistoryEntry>> observations(int component) async =>
      (await _db
              .customSelect(
                'SELECT * FROM grade_observations WHERE component_id = ? ORDER BY id DESC',
                variables: [Variable(component)],
              )
              .get())
          .map(
            (row) => GradeHistoryEntry(
              GradeStatus.recorded,
              row.read<String>('result'),
              row.read<String>('note'),
              DateTime.parse(row.read<String>('created_at')),
            ),
          )
          .toList();

  Future<void> recordRecovery(
    String enrollment,
    GradeVersion version,
    int component,
    String result,
    String note,
  ) => _db.transaction(() async {
    await _active(enrollment, version);
    if (!(await components(version)).any((item) => item.id == component)) {
      throw const AcademicInputException('Componente fuera del esquema.');
    }
    await _db.customStatement(
      '''
        INSERT INTO grade_observations (component_id, result, note, created_at) VALUES (?, ?, ?, ?)
      ''',
      [
        component,
        requiredText(result, 'el resultado'),
        requiredText(note, 'la observación'),
        _stamp,
      ],
    );
  });

  Future<List<GradeHistoryEntry>> history(int component) async =>
      (await _db
              .customSelect(
                '''
    SELECT * FROM grade_records WHERE component_id = ? ORDER BY id DESC
  ''',
                variables: [Variable(component)],
              )
              .get())
          .map(
            (row) => GradeHistoryEntry(
              GradeStatus.values.byName(row.read<String>('status')),
              row.readNullable<String>('value'),
              row.readNullable<String>('note'),
              DateTime.parse(row.read<String>('created_at')),
            ),
          )
          .toList();

  Future<void> record(
    String enrollment,
    GradeVersion version,
    GradeComponent component,
    GradeStatus status,
    String? amount,
    String? note,
  ) => _db.transaction(() async {
    await _active(enrollment, version);
    final current = (await components(
      version,
    )).where((item) => item.id == component.id).firstOrNull;
    if (current == null) {
      throw const AcademicInputException('Componente fuera del esquema.');
    }
    String? value;
    if (status == GradeStatus.recorded) {
      if (version.mode == GradeMode.qualitative) {
        value = optionalText(amount);
        if (!version.labels.contains(value)) {
          throw const AcademicInputException('Elige una etiqueta del esquema.');
        }
      } else {
        final parsed = Exact.parse(amount ?? '');
        final min = version.mode == GradeMode.points
            ? Exact.integer(0)
            : version.minimum!;
        final max = version.mode == GradeMode.points
            ? current.input.maximum!
            : version.maximum!;
        if (parsed.compareTo(min) < 0 || parsed.compareTo(max) > 0) {
          throw const AcademicInputException(
            'El valor está fuera de la escala.',
          );
        }
        value = amount!.trim().replaceAll(',', '.');
      }
    }
    final previous = await _db
        .customSelect(
          '''
      SELECT id FROM grade_records WHERE component_id = ? ORDER BY id DESC LIMIT 1
    ''',
          variables: [Variable(component.id)],
        )
        .getSingleOrNull();
    await _db.customStatement(
      '''
      INSERT INTO grade_records (component_id, status, value, note, created_at, supersedes_id)
      VALUES (?, ?, ?, ?, ?, ?)
    ''',
      [
        component.id,
        status.name,
        value,
        optionalText(note),
        _stamp,
        previous?.read<int>('id'),
      ],
    );
  });
}
