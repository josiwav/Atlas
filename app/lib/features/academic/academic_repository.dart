import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/storage/atlas_database.dart';
import 'academic.dart';

class AcademicRepository {
  AcademicRepository(this._database, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AtlasDatabase _database;
  final DateTime Function() _now;
  final Random _random = Random.secure();

  String _id() {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  String get _timestamp => _now().toUtc().toIso8601String();

  Future<AcademicSnapshot> load({
    String? periodId,
  }) => _database.transaction(() async {
    final context = periodId == null
        ? await _database
              .customSelect('SELECT * FROM academic_context')
              .getSingleOrNull()
        : await _database
              .customSelect(
                'SELECT program_id, id AS period_id FROM periods WHERE id = ?',
                variables: [Variable(periodId)],
              )
              .getSingleOrNull();
    final programs =
        (await _database
                .customSelect('SELECT * FROM programs ORDER BY name, id')
                .get())
            .map(_program)
            .toList();
    final activeProgram = programs
        .where((program) => program.id == context?.read<String>('program_id'))
        .firstOrNull;
    final periods = activeProgram == null
        ? <Period>[]
        : await _periods(activeProgram.id);
    final activePeriod = periods
        .where(
          (period) => period.id == context?.readNullable<String>('period_id'),
        )
        .firstOrNull;
    final courses = activeProgram == null
        ? <CourseDefinition>[]
        : (await _database
                  .customSelect(
                    'SELECT id AS course_id, title, code, credits FROM courses WHERE program_id = ? ORDER BY title',
                    variables: [Variable(activeProgram.id)],
                  )
                  .get())
              .map(_course)
              .toList();
    final profile = await _database
        .customSelect('SELECT display_name FROM profile')
        .getSingleOrNull();
    final methods = activeProgram == null
        ? <String>[]
        : (await _database
                  .customSelect(
                    'SELECT label FROM study_methods WHERE program_id = ? ORDER BY label',
                    variables: [Variable(activeProgram.id)],
                  )
                  .get())
              .map((row) => row.read<String>('label'))
              .toList();
    final windows = activeProgram == null
        ? <StudyWindow>[]
        : (await _database
                  .customSelect(
                    'SELECT * FROM study_windows WHERE program_id = ? ORDER BY weekday, starts_minute',
                    variables: [Variable(activeProgram.id)],
                  )
                  .get())
              .map(
                (row) => StudyWindow(
                  row.read<int>('weekday'),
                  row.read<int>('starts_minute'),
                  row.read<int>('ends_minute'),
                ),
              )
              .toList();
    return AcademicSnapshot(
      programs: programs,
      periods: periods,
      courses: courses,
      enrollments: activePeriod == null
          ? []
          : await enrollmentsFor(activePeriod.id),
      activeProgram: activeProgram,
      activePeriod: activePeriod,
      profileName: profile?.readNullable<String>('display_name'),
      methods: methods,
      availability: windows,
    );
  });

  Future<List<Period>> _periods(String programId) async {
    final rows = await _database
        .customSelect(
          'SELECT * FROM periods WHERE program_id = ? ORDER BY starts_on DESC, name',
          variables: [Variable(programId)],
        )
        .get();
    return rows
        .map(
          (row) => Period(
            id: row.read<String>('id'),
            programId: programId,
            name: row.read<String>('name'),
            kind: row.read<String>('kind'),
            start: row.read<String>('starts_on'),
            end: row.read<String>('ends_on'),
            archived: row.readNullable<String>('archived_at') != null,
          ),
        )
        .toList();
  }

  Future<List<Enrollment>> enrollmentsFor(String periodId) async {
    final rows = await _database
        .customSelect(
          '''
      SELECT e.*, c.title, c.code, c.credits
      FROM enrollments AS e JOIN courses AS c ON c.id = e.course_id
      WHERE e.period_id = ? ORDER BY c.title, e.attempt
    ''',
          variables: [Variable(periodId)],
        )
        .get();
    return rows
        .map(
          (row) => Enrollment(
            id: row.read<String>('id'),
            course: _course(row),
            periodId: periodId,
            attempt: row.read<int>('attempt'),
            state: row.read<String>('state'),
            teacher: row.readNullable<String>('teacher'),
            contact: row.readNullable<String>('contact'),
          ),
        )
        .toList();
  }

  Program _program(QueryRow row) => Program(
    id: row.read<String>('id'),
    name: row.read<String>('name'),
    institution: row.readNullable<String>('institution'),
    modality: row.readNullable<String>('modality'),
    regime: row.readNullable<String>('regime'),
    shift: row.readNullable<String>('shift'),
  );

  CourseDefinition _course(QueryRow row) => CourseDefinition(
    id: row.read<String>('course_id'),
    title: row.read<String>('title'),
    code: row.readNullable<String>('code'),
    credits: row.readNullable<String>('credits'),
  );

  Future<Map<String, String>> readDraft() async {
    final row = await _database
        .customSelect('SELECT fields FROM onboarding_draft WHERE slot = 1')
        .getSingleOrNull();
    if (row == null) return {};
    return Map<String, String>.from(
      jsonDecode(row.read<String>('fields')) as Map,
    );
  }

  Future<void> saveDraft(
    Map<String, String> fields,
  ) => _database.customStatement(
    'INSERT INTO onboarding_draft VALUES (1, ?) ON CONFLICT(slot) DO UPDATE SET fields = excluded.fields',
    [jsonEncode(fields)],
  );

  Future<void> setProfileName(String? name) async {
    await _database.customStatement(
      '''
      INSERT INTO profile (id, display_name) VALUES (?, ?)
      ON CONFLICT(singleton) DO UPDATE SET display_name = excluded.display_name
    ''',
      [_id(), optionalText(name)],
    );
  }

  Future<String> saveProgram({
    String? id,
    required String name,
    String? institution,
    String? modality,
    String? regime,
    String? shift,
  }) => _database.transaction(() async {
    final title = requiredText(name, 'el nombre del programa');
    final programId = id ?? _id();
    final profile = await _database
        .customSelect('SELECT id FROM profile')
        .getSingleOrNull();
    if (profile == null) await setProfileName(null);
    final owner =
        (await _database.customSelect('SELECT id FROM profile').getSingle())
            .read<String>('id');
    final now = _timestamp;
    await _database.customStatement(
      '''
      INSERT INTO programs (id, profile_id, name, institution, modality, regime, shift, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET name = excluded.name, institution = excluded.institution,
        modality = excluded.modality, regime = excluded.regime, shift = excluded.shift, updated_at = excluded.updated_at
    ''',
      [
        programId,
        owner,
        title,
        optionalText(institution),
        optionalText(modality),
        optionalText(regime),
        optionalText(shift),
        now,
        now,
      ],
    );
    if (id == null) await selectContext(programId, null);
    return programId;
  });

  Future<String> savePeriod({
    String? id,
    required String programId,
    required String name,
    required String kind,
    required DateTime start,
    required DateTime end,
  }) => _database.transaction(() async {
    final begins = civilDate(start);
    final ends = civilDate(end);
    if (begins.compareTo(ends) > 0) {
      throw const AcademicInputException(
        'La fecha de fin debe ser igual o posterior al inicio.',
      );
    }
    if (id != null) await _requireOpenPeriod(id);
    final periodId = id ?? _id();
    final now = _timestamp;
    await _database.customStatement(
      '''
      INSERT INTO periods (id, program_id, name, kind, starts_on, ends_on, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET name = excluded.name, kind = excluded.kind,
        starts_on = excluded.starts_on, ends_on = excluded.ends_on, updated_at = excluded.updated_at
    ''',
      [
        periodId,
        programId,
        requiredText(name, 'el nombre del período'),
        requiredText(kind, 'el tipo de período'),
        begins,
        ends,
        now,
        now,
      ],
    );
    await selectContext(programId, periodId);
    return periodId;
  });

  Future<void> finishOnboarding({
    String? profileName,
    required String programName,
    String? institution,
    String? modality,
    String? regime,
    String? shift,
    required String periodName,
    required String periodKind,
    required DateTime start,
    required DateTime end,
  }) => _database.transaction(() async {
    await setProfileName(profileName);
    final program = await saveProgram(
      name: programName,
      institution: institution,
      modality: modality,
      regime: regime,
      shift: shift,
    );
    await savePeriod(
      programId: program,
      name: periodName,
      kind: periodKind,
      start: start,
      end: end,
    );
    await _database.customStatement(
      'DELETE FROM onboarding_draft WHERE slot = 1',
    );
  });

  Future<void> selectContext(String programId, String? periodId) =>
      _database.customStatement(
        '''
    INSERT INTO academic_context (id, program_id, period_id) VALUES (1, ?, ?)
    ON CONFLICT(id) DO UPDATE SET program_id = excluded.program_id, period_id = excluded.period_id
  ''',
        [programId, periodId],
      );

  Future<Period> _requireOpenPeriod(String periodId) async {
    final row = await _database
        .customSelect(
          'SELECT program_id FROM periods WHERE id = ? AND archived_at IS NULL',
          variables: [Variable(periodId)],
        )
        .getSingleOrNull();
    if (row == null) {
      throw const AcademicInputException('Selecciona un período abierto.');
    }
    final periods = await _periods(row.read<String>('program_id'));
    return periods.firstWhere((period) => period.id == periodId);
  }

  Future<String> enroll({
    required String periodId,
    String? courseId,
    String? title,
    String? code,
    String? credits,
    String? teacher,
    String? contact,
  }) => _database.transaction(() async {
    final period = await _requireOpenPeriod(periodId);
    final selected = courseId ?? _id();
    final timestamp = _timestamp;
    if (courseId == null) {
      final creditValue = optionalText(credits)?.replaceAll(',', '.');
      if (creditValue != null &&
          !RegExp(r'^\d+(\.\d+)?$').hasMatch(creditValue)) {
        throw const AcademicInputException(
          'Los créditos deben ser un número no negativo.',
        );
      }
      await _database.customStatement(
        '''
        INSERT INTO courses (id, program_id, title, code, credits, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?)
      ''',
        [
          selected,
          period.programId,
          requiredText(title ?? '', 'el nombre de la materia'),
          optionalText(code),
          creditValue,
          timestamp,
          timestamp,
        ],
      );
    }
    final attempt = await _database
        .customSelect(
          'SELECT COALESCE(MAX(attempt), 0) AS previous FROM enrollments WHERE course_id = ?',
          variables: [Variable(selected)],
        )
        .getSingle();
    final id = _id();
    await _database.customStatement(
      '''
      INSERT INTO enrollments
        (id, program_id, period_id, course_id, attempt, teacher, contact, state, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, 'in_progress', ?, ?)
    ''',
      [
        id,
        period.programId,
        period.id,
        selected,
        attempt.read<int>('previous') + 1,
        optionalText(teacher),
        optionalText(contact),
        timestamp,
        timestamp,
      ],
    );
    return id;
  });

  Future<void> updateEnrollment({
    required Enrollment enrollment,
    required String title,
    String? code,
    String? credits,
    String? teacher,
    String? contact,
  }) => _database.transaction(() async {
    await _requireOpenPeriod(enrollment.periodId);
    final creditValue = optionalText(credits)?.replaceAll(',', '.');
    if (creditValue != null &&
        !RegExp(r'^\d+(\.\d+)?$').hasMatch(creditValue)) {
      throw const AcademicInputException(
        'Los créditos deben ser un número no negativo.',
      );
    }
    final timestamp = _timestamp;
    await _database.customStatement(
      '''
      UPDATE courses SET title = ?, code = ?, credits = ?, updated_at = ? WHERE id = ?
    ''',
      [
        requiredText(title, 'el nombre de la materia'),
        optionalText(code),
        creditValue,
        timestamp,
        enrollment.course.id,
      ],
    );
    await _database.customStatement(
      '''
      UPDATE enrollments SET teacher = ?, contact = ?, updated_at = ? WHERE id = ?
    ''',
      [optionalText(teacher), optionalText(contact), timestamp, enrollment.id],
    );
  });

  Future<void> replaceStudyPreferences(
    String programId,
    List<String> methods,
    List<StudyWindow> windows,
  ) async {
    final ordered = [...windows]
      ..sort((a, b) {
        final day = a.weekday.compareTo(b.weekday);
        return day == 0 ? a.start.compareTo(b.start) : day;
      });
    for (var index = 1; index < ordered.length; index++) {
      final previous = ordered[index - 1];
      final next = ordered[index];
      if (previous.weekday == next.weekday && previous.end > next.start) {
        throw const AcademicInputException(
          'Hay intervalos de disponibilidad superpuestos.',
        );
      }
    }
    await _database.transaction(() async {
      await _database.customStatement(
        'DELETE FROM study_methods WHERE program_id = ?',
        [programId],
      );
      await _database.customStatement(
        'DELETE FROM study_windows WHERE program_id = ?',
        [programId],
      );
      for (final method in methods.map(optionalText).nonNulls.toSet()) {
        await _database.customStatement(
          'INSERT INTO study_methods VALUES (?, ?)',
          [programId, method],
        );
      }
      for (final window in ordered) {
        await _database.customStatement(
          'INSERT INTO study_windows VALUES (?, ?, ?, ?)',
          [programId, window.weekday, window.start, window.end],
        );
      }
    });
  }
}
