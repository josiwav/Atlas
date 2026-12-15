import 'package:drift/drift.dart';

import '../../core/storage/atlas_database.dart';
import '../academic/academic.dart';
import 'activity.dart';
import 'calendar.dart';

class OrganizationRepository {
  OrganizationRepository(this._db, {DateTime Function()? clock})
    : now = clock ?? DateTime.now;
  final AtlasDatabase _db;
  final DateTime Function() now;

  String get _stamp => now().toUtc().toIso8601String();

  static const _activities = '''
    SELECT a.*, c.title AS course,
      (SELECT kind FROM submissions WHERE activity_id = a.id ORDER BY id DESC LIMIT 1) AS delivery
    FROM activities AS a
    JOIN enrollments AS e ON e.id = a.enrollment_id
    JOIN courses AS c ON c.id = e.course_id
  ''';

  Future<List<Activity>> activities(String periodId) async =>
      (await _db
              .customSelect(
                '$_activities WHERE e.period_id = ? ORDER BY a.priority DESC, a.id DESC',
                variables: [Variable(periodId)],
              )
              .get())
          .map(_activity)
          .toList();

  Future<Activity> activity(int id) async => _activity(
    await _db
        .customSelect('$_activities WHERE a.id = ?', variables: [Variable(id)])
        .getSingle(),
  );

  Activity _activity(QueryRow row) {
    final due = row.readNullable<String>('due_value');
    final delivery = row.readNullable<String>('delivery');
    return Activity(
      id: row.read<int>('id'),
      enrollmentId: row.read<String>('enrollment_id'),
      course: row.read<String>('course'),
      title: row.read<String>('title'),
      instructions: row.readNullable<String>('instructions'),
      deadline: due == null
          ? null
          : Deadline(
              value: due,
              zone: row.read<String>('zone'),
              civil: row.read<String>('due_kind') == 'civil',
            ),
      type: row.read<String>('type'),
      priority: row.read<int>('priority'),
      estimate: row.readNullable<int>('estimate_minutes'),
      state: WorkState.values.byName(row.read<String>('work_state')),
      canceled: row.readNullable<String>('canceled_at') != null,
      delivery: delivery == null ? null : Delivery.values.byName(delivery),
    );
  }

  Future<void> _periodOpen(String period) async {
    final row = await _db
        .customSelect(
          'SELECT id FROM periods WHERE id = ? AND archived_at IS NULL',
          variables: [Variable(period)],
        )
        .getSingleOrNull();
    if (row == null) {
      throw const AcademicInputException('Selecciona un período abierto.');
    }
  }

  Future<void> _editableActivity(int id) async {
    final row = await _db
        .customSelect(
          '''
      SELECT a.id FROM activities AS a JOIN enrollments AS e ON e.id = a.enrollment_id
      JOIN periods AS p ON p.id = e.period_id
      WHERE a.id = ? AND a.canceled_at IS NULL AND p.archived_at IS NULL
    ''',
          variables: [Variable(id)],
        )
        .getSingleOrNull();
    if (row == null) {
      throw const AcademicInputException('La actividad es de solo lectura.');
    }
  }

  Future<int> saveActivity({
    int? id,
    required String enrollment,
    required String title,
    String? instructions,
    Deadline? deadline,
    String type = 'Tarea',
    int priority = 0,
    int? estimate,
    int? inboxId,
  }) => _db.transaction(() async {
    final owner = await _db
        .customSelect(
          'SELECT period_id FROM enrollments WHERE id = ?',
          variables: [Variable(enrollment)],
        )
        .getSingleOrNull();
    if (owner == null) {
      throw const AcademicInputException('Selecciona una materia.');
    }
    await _periodOpen(owner.read<String>('period_id'));
    if (estimate != null && estimate <= 0) {
      throw const AcademicInputException(
        'La duración debe ser mayor que cero.',
      );
    }
    final name = requiredText(title, 'el título');
    final kind = requiredText(type, 'el tipo de actividad');
    final timestamp = _stamp;
    final dueKind = deadline == null
        ? null
        : (deadline.civil ? 'civil' : 'instant');
    if (id != null) {
      await _editableActivity(id);
      await _db.customStatement(
        '''
        UPDATE activities SET enrollment_id = ?, title = ?, instructions = ?,
          due_value = ?, due_kind = ?, zone = ?, type = ?, priority = ?,
          estimate_minutes = ?, updated_at = ? WHERE id = ?
      ''',
        [
          enrollment,
          name,
          optionalText(instructions),
          deadline?.value,
          dueKind,
          deadline?.zone,
          kind,
          priority,
          estimate,
          timestamp,
          id,
        ],
      );
      return id;
    }
    final row = await _db
        .customSelect(
          '''
      INSERT INTO activities
        (enrollment_id, title, instructions, due_value, due_kind, zone, type,
         priority, estimate_minutes, work_state, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?, ?) RETURNING id
    ''',
          variables: [
            Variable(enrollment),
            Variable(name),
            Variable(optionalText(instructions)),
            Variable(deadline?.value),
            Variable(dueKind),
            Variable(deadline?.zone),
            Variable(kind),
            Variable(priority),
            Variable(estimate),
            Variable(timestamp),
            Variable(timestamp),
          ],
        )
        .getSingle();
    final created = row.read<int>('id');
    if (inboxId != null) {
      final changed = await _db.customUpdate(
        '''
        UPDATE inbox_items SET classified_activity = ?
        WHERE id = ? AND classified_activity IS NULL AND archived_at IS NULL
      ''',
        variables: [Variable(created), Variable(inboxId)],
      );
      if (changed != 1) {
        throw const AcademicInputException(
          'Esta captura ya se clasificó o se archivó.',
        );
      }
    }
    return created;
  });

  Future<void> updateWork(int id, WorkState state) => _db.transaction(() async {
    await _editableActivity(id);
    await _db.customStatement(
      'UPDATE activities SET work_state = ?, updated_at = ? WHERE id = ?',
      [state.name, _stamp, id],
    );
  });

  Future<void> cancelActivity(int id) => _db.transaction(() async {
    await _editableActivity(id);
    await _db.customStatement(
      'UPDATE activities SET canceled_at = ?, updated_at = ? WHERE id = ?',
      [_stamp, _stamp, id],
    );
  });

  Future<List<Submission>> submissions(int id) async =>
      (await _db
              .customSelect(
                'SELECT * FROM submissions WHERE activity_id = ? ORDER BY id DESC',
                variables: [Variable(id)],
              )
              .get())
          .map(
            (row) => Submission(
              Delivery.values.byName(row.read<String>('kind')),
              DateTime.parse(row.read<String>('occurred_at')),
              row.readNullable<String>('note'),
              row.readNullable<int>('was_late') == 1,
            ),
          )
          .toList();

  Future<void> logDelivery(
    int id,
    Delivery kind,
    DateTime instant,
    String? note,
  ) => _db.transaction(() async {
    await _editableActivity(id);
    final previous = await _db
        .customSelect(
          'SELECT id, kind FROM submissions WHERE activity_id = ? ORDER BY id DESC LIMIT 1',
          variables: [Variable(id)],
        )
        .getSingleOrNull();
    if (kind == Delivery.returned &&
        previous?.read<String>('kind') != Delivery.delivered.name) {
      throw const AcademicInputException(
        'Registra una entrega antes de su devolución.',
      );
    }
    final current = await activity(id);
    final deadline = current.deadline;
    await _db.customStatement(
      '''
      INSERT INTO submissions (activity_id, kind, occurred_at, note, deadline_at, was_late, prior_id)
      VALUES (?, ?, ?, ?, ?, ?, ?)
    ''',
      [
        id,
        kind.name,
        instant.toUtc().toIso8601String(),
        optionalText(note),
        deadline?.boundary.toIso8601String(),
        kind == Delivery.delivered && deadline != null
            ? (deadline.passed(instant) ? 1 : 0)
            : null,
        previous?.read<int>('id'),
      ],
    );
  });

  Future<List<Subtask>> subtasks(int id) async =>
      (await _db
              .customSelect(
                'SELECT * FROM activity_subtasks WHERE activity_id = ? ORDER BY id',
                variables: [Variable(id)],
              )
              .get())
          .map(
            (row) => Subtask(
              row.read<int>('id'),
              row.read<String>('title'),
              row.read<int>('complete') == 1,
            ),
          )
          .toList();

  Future<void> addSubtask(int id, String title) => _db.transaction(() async {
    await _editableActivity(id);
    await _db.customStatement(
      'INSERT INTO activity_subtasks (activity_id, title) VALUES (?, ?)',
      [id, requiredText(title, 'la subtarea')],
    );
  });

  Future<void> toggleSubtask(
    int activityId,
    int id,
    bool value,
  ) => _db.transaction(() async {
    await _editableActivity(activityId);
    await _db.customStatement(
      'UPDATE activity_subtasks SET complete = ? WHERE id = ? AND activity_id = ?',
      [value ? 1 : 0, id, activityId],
    );
  });

  Future<List<InboxItem>> inbox() async =>
      (await _db
              .customSelect('SELECT * FROM inbox_items ORDER BY id DESC')
              .get())
          .map(
            (row) => InboxItem(
              row.read<int>('id'),
              row.read<String>('text'),
              row.readNullable<int>('classified_activity') != null,
              row.readNullable<String>('archived_at') != null,
            ),
          )
          .toList();

  Future<void> capture(String text) => _db.customStatement(
    'INSERT INTO inbox_items (text, created_at) VALUES (?, ?)',
    [requiredText(text, 'el texto'), _stamp],
  );

  Future<void> archiveCapture(int id) => _db.customStatement(
    'UPDATE inbox_items SET archived_at = ? WHERE id = ? AND archived_at IS NULL',
    [_stamp, id],
  );

  Future<List<Occurrence>> calendar(
    String period,
    DateTime from,
    DateTime to,
  ) async {
    final rows = await _db
        .customSelect(
          '''
      SELECT * FROM events WHERE period_id = ? ORDER BY id
    ''',
          variables: [Variable(period)],
        )
        .get();
    final exceptions = await _db
        .customSelect(
          '''
      SELECT x.* FROM event_exceptions AS x JOIN events AS e ON e.id = x.event_id
      WHERE e.period_id = ?
    ''',
          variables: [Variable(period)],
        )
        .get();
    final overrides = <int, List<EventOverride>>{};
    for (final row in exceptions) {
      (overrides[row.read<int>('event_id')] ??= []).add(
        EventOverride(
          row.read<String>('original_date'),
          row.readNullable<String>('override_date'),
          row.readNullable<int>('override_minute'),
        ),
      );
    }
    final result = <Occurrence>[];
    for (final row in rows) {
      final event = CalendarEvent(
        id: row.read<int>('id'),
        title: row.read<String>('title'),
        kind: row.read<String>('kind'),
        day: row.read<String>('first_date'),
        minute: row.read<int>('start_minute'),
        duration: row.read<int>('duration_minutes'),
        allDay: row.read<int>('all_day') == 1,
        zone: row.read<String>('zone'),
        until: row.readNullable<String>('series_end'),
      );
      result.addAll(expandCalendar(event, overrides[event.id] ?? [], from, to));
    }
    return result..sort((a, b) => a.start.compareTo(b.start));
  }

  Future<void> addEvent({
    required String period,
    required String title,
    required String kind,
    required DateTime day,
    required int start,
    required int duration,
    required bool allDay,
    required String zone,
    DateTime? until,
  }) => _db.transaction(() async {
    await _periodOpen(period);
    if (duration <= 0 || duration > 31 * 1440) {
      throw const AcademicInputException(
        'La duración debe estar entre un minuto y 31 días.',
      );
    }
    if (until != null && civilDate(until).compareTo(civilDate(day)) < 0) {
      throw const AcademicInputException(
        'El final de la serie debe ser igual o posterior al inicio.',
      );
    }
    localMinute(day, start, zone);
    await _db.customStatement(
      '''
      INSERT INTO events (period_id, title, kind, first_date, start_minute, duration_minutes,
        all_day, zone, series_end) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''',
      [
        period,
        requiredText(title, 'el título'),
        requiredText(kind, 'el tipo'),
        civilDate(day),
        start,
        duration,
        allDay ? 1 : 0,
        zone,
        until == null ? null : civilDate(until),
      ],
    );
  });

  Future<void> overrideEvent(
    String period,
    Occurrence occurrence, {
    DateTime? day,
    int? minute,
  }) => _db.transaction(() async {
    await _periodOpen(period);
    final event = await _db
        .customSelect(
          'SELECT id FROM events WHERE id = ? AND period_id = ?',
          variables: [Variable(occurrence.event.id), Variable(period)],
        )
        .getSingleOrNull();
    if (event == null) {
      throw const AcademicInputException(
        'El evento no pertenece al período actual.',
      );
    }
    await _db.customStatement(
      '''
      INSERT INTO event_exceptions (event_id, original_date, override_date, override_minute) VALUES (?, ?, ?, ?)
      ON CONFLICT(event_id, original_date) DO UPDATE
        SET override_date = excluded.override_date, override_minute = excluded.override_minute
    ''',
      [
        occurrence.event.id,
        occurrence.key,
        day == null ? null : civilDate(day),
        minute,
      ],
    );
  });
}
