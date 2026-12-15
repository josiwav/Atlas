import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/storage/atlas_database.dart';
import '../academic/academic.dart';
import 'activity.dart';
import 'calendar.dart';
import 'reminders.dart';

class OrganizationRepository {
  OrganizationRepository(
    this._db, {
    DateTime Function()? clock,
    ReminderGateway? reminders,
  }) : now = clock ?? DateTime.now,
       _reminders = reminders ?? DeviceReminders();
  final AtlasDatabase _db;
  final DateTime Function() now;
  final ReminderGateway _reminders;
  Future<void> _scheduleQueue = Future<void>.value();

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
    String? draftKey,
  }) async {
    final saved = await _db.transaction(() async {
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
        final previous = (await activity(id)).deadline;
        if (previous?.value != deadline?.value ||
            previous?.zone != deadline?.zone ||
            previous?.civil != deadline?.civil) {
          await _db.customStatement(
            '''
          INSERT INTO activity_deadline_changes (activity_id, prior_value, prior_kind, prior_zone, changed_at)
          VALUES (?, ?, ?, ?, ?)
        ''',
            [
              id,
              previous?.value,
              previous == null ? null : (previous.civil ? 'civil' : 'instant'),
              previous?.zone,
              timestamp,
            ],
          );
        }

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
        if (draftKey != null) await discardDraft(draftKey);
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

        await _db.customStatement(
          '''
        INSERT INTO activity_documents (activity_id, version_id)
        SELECT ?, version_id FROM inbox_documents WHERE inbox_id = ?
      ''',
          [created, inboxId],
        );
      }
      if (draftKey != null) await discardDraft(draftKey);
      return created;
    });
    if (id != null) await _refreshReminder(saved);
    return saved;
  }

  Future<void> updateWork(int id, WorkState state) => _db.transaction(() async {
    await _editableActivity(id);
    await _db.customStatement(
      'UPDATE activities SET work_state = ?, updated_at = ? WHERE id = ?',
      [state.name, _stamp, id],
    );
  });

  Future<void> cancelActivity(int id) async {
    await _db.transaction(() async {
      await _editableActivity(id);
      await _db.customStatement(
        'UPDATE activities SET canceled_at = ?, updated_at = ? WHERE id = ?',
        [_stamp, _stamp, id],
      );
    });
    await _refreshReminder(id);
  }

  Future<Map<String, dynamic>?> draft(String key) async {
    final row = await _db
        .customSelect(
          'SELECT fields FROM activity_drafts WHERE key = ?',
          variables: [Variable(key)],
        )
        .getSingleOrNull();
    return row == null
        ? null
        : Map<String, dynamic>.from(
            jsonDecode(row.read<String>('fields')) as Map,
          );
  }

  Future<void> saveDraft(String key, Map<String, Object?> fields) =>
      _db.customStatement(
        '''
    INSERT INTO activity_drafts (key, fields) VALUES (?, ?)
    ON CONFLICT(key) DO UPDATE SET fields = excluded.fields
  ''',
        [key, jsonEncode(fields)],
      );

  Future<void> discardDraft(String key) =>
      _db.customStatement('DELETE FROM activity_drafts WHERE key = ?', [key]);

  Future<ActivityReminder?> reminder(int activityId) async {
    final row = await _db
        .customSelect(
          'SELECT * FROM reminders WHERE activity_id = ?',
          variables: [Variable(activityId)],
        )
        .getSingleOrNull();
    return row == null
        ? null
        : ActivityReminder(
            activityId,
            row.read<int>('offset_minutes'),
            DateTime.parse(row.read<String>('utc_instant')),
            ReminderState.values.byName(row.read<String>('state')),
          );
  }

  Future<void> planReminder(int activityId, int minutes) async {
    await _editableActivity(activityId);
    if (minutes < 0 || minutes > 10080) {
      throw const AcademicInputException(
        'Elige un intervalo de hasta siete días.',
      );
    }
    final instant = (await activity(
      activityId,
    )).deadline?.boundary.subtract(Duration(minutes: minutes));
    if (instant == null || !instant.isAfter(now())) {
      throw const AcademicInputException(
        'El recordatorio necesita una fecha futura.',
      );
    }
    await _db.customStatement(
      '''
      INSERT INTO reminders (activity_id, utc_instant, state, offset_minutes) VALUES (?, ?, 'pending', ?)
      ON CONFLICT (activity_id) DO UPDATE SET utc_instant = excluded.utc_instant,
        offset_minutes = excluded.offset_minutes, state = 'pending'
    ''',
      [activityId, instant.toIso8601String(), minutes],
    );
    await _refreshReminder(activityId, request: true);
  }

  Future<void> cancelReminder(int id) => _enqueue(() async {
    if (await reminder(id) == null) return;
    try {
      await _reminders.cancel(id);
      await _db.customStatement(
        "UPDATE reminders SET state = 'canceled' WHERE activity_id = ?",
        [id],
      );
    } catch (_) {
      await _db.customStatement(
        "UPDATE reminders SET state = 'error' WHERE activity_id = ?",
        [id],
      );
      throw const AcademicInputException(
        'No se pudo cancelar el aviso en el sistema.',
      );
    }
  });

  Future<void> _enqueue(Future<void> Function() task) {
    final work = _scheduleQueue.then((_) => task());
    _scheduleQueue = work.then((_) {}, onError: (Object _) {});
    return work;
  }

  Future<void> _refreshReminder(int id, {bool request = false}) => _enqueue(
    () async {
      final saved = await reminder(id);
      if (saved == null || saved.state == ReminderState.canceled) return;
      final item = await activity(id);
      final instant = item.deadline?.boundary.subtract(
        Duration(minutes: saved.offset),
      );
      final period = await _db
          .customSelect(
            '''
      SELECT p.archived_at FROM periods p JOIN enrollments e ON e.period_id = p.id WHERE e.id = ?
    ''',
            variables: [Variable(item.enrollmentId)],
          )
          .getSingle();
      ReminderState state;
      try {
        await _reminders.cancel(id);
        if (item.canceled ||
            instant == null ||
            !instant.isAfter(now()) ||
            item.delivery == Delivery.delivered ||
            period.readNullable<String>('archived_at') != null) {
          state = ReminderState.canceled;
        } else if (!await _reminders.hasPermission(request: request)) {
          state = ReminderState.denied;
        } else {
          await _reminders.schedule(id, instant);
          state = ReminderState.scheduled;
        }
      } catch (_) {
        state = ReminderState.error;
      }
      await _db.customStatement(
        'UPDATE reminders SET state = ?, utc_instant = ? WHERE activity_id = ?',
        [state.name, (instant ?? saved.instant).toIso8601String(), id],
      );
    },
  );

  Future<void> reconcileReminders() async {
    final rows = await _db
        .customSelect(
          "SELECT activity_id FROM reminders WHERE state <> 'canceled'",
        )
        .get();
    for (final row in rows) {
      await _refreshReminder(row.read<int>('activity_id'));
    }
    await _reconcileEventReminders();
  }

  Future<EventReminder?> eventReminder(Occurrence occurrence) async {
    final row = await _db
        .customSelect(
          'SELECT * FROM event_reminders WHERE event_id = ? AND occurrence_key = ?',
          variables: [Variable(occurrence.event.id), Variable(occurrence.key)],
        )
        .getSingleOrNull();
    return row == null
        ? null
        : EventReminder(
            row.read<int>('id'),
            row.read<int>('offset_minutes'),
            DateTime.parse(row.read<String>('utc_instant')),
            ReminderState.values.byName(row.read<String>('state')),
          );
  }

  Future<void> planEventReminder(
    String period,
    Occurrence occurrence,
    int minutes,
  ) async {
    await _periodOpen(period);
    final owner = await _db
        .customSelect(
          'SELECT id FROM events WHERE id = ? AND period_id = ?',
          variables: [Variable(occurrence.event.id), Variable(period)],
        )
        .getSingleOrNull();
    if (owner == null) {
      throw const AcademicInputException(
        'El evento no pertenece al período actual.',
      );
    }

    final instant = occurrence.start.toUtc().subtract(
      Duration(minutes: minutes),
    );
    if (minutes < 0 || minutes > 10080 || !instant.isAfter(now())) {
      throw const AcademicInputException(
        'El recordatorio debe quedar en el futuro, hasta siete días antes del evento.',
      );
    }
    final row = await _db
        .customSelect(
          '''
      INSERT INTO event_reminders (event_id, occurrence_key, offset_minutes, utc_instant, state)
      VALUES (?, ?, ?, ?, 'pending')
      ON CONFLICT (event_id, occurrence_key) DO UPDATE SET offset_minutes = excluded.offset_minutes,
        utc_instant = excluded.utc_instant, state = 'pending'
      RETURNING id
    ''',
          variables: [
            Variable(occurrence.event.id),
            Variable(occurrence.key),
            Variable(minutes),
            Variable(instant.toIso8601String()),
          ],
        )
        .getSingle();
    await _refreshEventReminder(row.read<int>('id'), request: true);
  }

  Future<void> cancelEventReminder(int id) => _enqueue(() async {
    try {
      await _reminders.cancel(-id);
      await _db.customStatement(
        "UPDATE event_reminders SET state = 'canceled' WHERE id = ?",
        [id],
      );
    } catch (_) {
      await _db.customStatement(
        "UPDATE event_reminders SET state = 'error' WHERE id = ?",
        [id],
      );
      throw const AcademicInputException(
        'No se pudo cancelar el aviso en el sistema.',
      );
    }
  });

  Future<void> _refreshEventReminder(int id, {bool request = false}) =>
      _enqueue(() async {
        final row = await _db
            .customSelect(
              '''
      SELECT r.*, e.first_date, e.series_end, e.start_minute, e.zone, p.archived_at,
        x.original_date AS exception_key, x.override_date, x.override_minute
      FROM event_reminders r JOIN events e ON e.id = r.event_id
      JOIN periods p ON p.id = e.period_id LEFT JOIN event_exceptions x
        ON x.event_id = r.event_id AND x.original_date = r.occurrence_key
      WHERE r.id = ?
    ''',
              variables: [Variable(id)],
            )
            .getSingleOrNull();
        if (row == null ||
            row.read<String>('state') == ReminderState.canceled.name) {
          return;
        }
        final key = row.read<String>('occurrence_key');
        final occurrenceDay = row.readNullable<String>('exception_key') == null
            ? key
            : row.readNullable<String>('override_date');
        final start =
            row.readNullable<int>('override_minute') ??
            row.read<int>('start_minute');
        final instant = occurrenceDay == null
            ? null
            : localMinute(
                DateTime.parse(occurrenceDay),
                start,
                row.read<String>('zone'),
              ).toUtc().subtract(
                Duration(minutes: row.read<int>('offset_minutes')),
              );
        final first = row.read<String>('first_date');
        final last = row.readNullable<String>('series_end') ?? first;
        final distance = DateTime.parse(
          '${key}T00:00:00Z',
        ).difference(DateTime.parse('${first}T00:00:00Z')).inDays;
        ReminderState state;
        try {
          await _reminders.cancel(-id);
          if (instant == null ||
              !instant.isAfter(now()) ||
              row.readNullable<String>('archived_at') != null ||
              key.compareTo(first) < 0 ||
              key.compareTo(last) > 0 ||
              distance % 7 != 0) {
            state = ReminderState.canceled;
          } else if (!await _reminders.hasPermission(request: request)) {
            state = ReminderState.denied;
          } else {
            await _reminders.schedule(-id, instant);
            state = ReminderState.scheduled;
          }
        } catch (_) {
          state = ReminderState.error;
        }
        await _db.customStatement(
          'UPDATE event_reminders SET state = ?, utc_instant = ? WHERE id = ?',
          [
            state.name,
            instant?.toIso8601String() ?? row.read<String>('utc_instant'),
            id,
          ],
        );
      });

  Future<void> _reconcileEventReminders() async {
    final rows = await _db
        .customSelect(
          "SELECT id FROM event_reminders WHERE state <> 'canceled'",
        )
        .get();
    for (final row in rows) {
      await _refreshEventReminder(row.read<int>('id'));
    }
  }

  Future<void> clearSystemReminders() => _enqueue(_reminders.cancelAll);

  Future<void> captureDocument(int versionId, String label) =>
      _db.transaction(() async {
        final source = await _db
            .customSelect(
              '''
      SELECT v.id FROM file_versions v JOIN documents d ON d.id = v.document_id
      WHERE v.id = ? AND d.trashed_at IS NULL
    ''',
              variables: [Variable(versionId)],
            )
            .getSingleOrNull();
        if (source == null) {
          throw const AcademicInputException(
            'El documento ya no está disponible.',
          );
        }
        final row = await _db
            .customSelect(
              '''
      INSERT INTO inbox_items (text, created_at) VALUES (?, ?) RETURNING id
    ''',
              variables: [
                Variable(requiredText(label, 'el título')),
                Variable(_stamp),
              ],
            )
            .getSingle();
        await _db.customStatement('INSERT INTO inbox_documents VALUES (?, ?)', [
          row.read<int>('id'),
          versionId,
        ]);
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
  ) async {
    await _db.transaction(() async {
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
    await _refreshReminder(id);
  }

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

  Future<void> splitEvent(
    String period,
    Occurrence occurrence,
    DateTime replacement,
    int minute,
  ) async {
    await _db.transaction(() async {
      await _periodOpen(period);
      final event = occurrence.event;
      final previousEnd = event.until;
      if (previousEnd == null) {
        throw const AcademicInputException('El evento no tiene una serie.');
      }
      final row = await _db
          .customSelect(
            'SELECT id FROM events WHERE id = ? AND period_id = ?',
            variables: [Variable(event.id), Variable(period)],
          )
          .getSingleOrNull();
      if (row == null) {
        throw const AcademicInputException(
          'El evento no pertenece al período actual.',
        );
      }
      final day = civilDate(replacement);
      final oldDay = DateTime.parse('${occurrence.key}T00:00:00Z');
      final shift = DateTime.parse(
        '${day}T00:00:00Z',
      ).difference(oldDay).inDays;
      final end = civilDate(addCivilDays(DateTime.parse(previousEnd), shift));
      final pending = await _db
          .customSelect(
            'SELECT * FROM event_exceptions WHERE event_id = ? AND original_date >= ?',
            variables: [Variable(event.id), Variable(occurrence.key)],
          )
          .get();
      await _db.customStatement(
        'DELETE FROM event_exceptions WHERE event_id = ? AND original_date >= ?',
        [event.id, occurrence.key],
      );
      final int target;
      if (occurrence.key == event.day) {
        target = event.id;
        await _db.customStatement(
          'UPDATE events SET first_date = ?, start_minute = ?, series_end = ? WHERE id = ?',
          [day, minute, end, target],
        );
      } else {
        await _db.customStatement(
          'UPDATE events SET series_end = ? WHERE id = ?',
          [civilDate(addCivilDays(oldDay, -1)), event.id],
        );
        final newEvent = await _db
            .customSelect(
              '''
            INSERT INTO events (period_id, enrollment_id, title, kind, first_date, start_minute,
              duration_minutes, all_day, zone, series_end)
            SELECT period_id, enrollment_id, title, kind, ?, ?, duration_minutes, all_day, zone, ?
            FROM events WHERE id = ? RETURNING id
          ''',
              variables: [
                Variable(day),
                Variable(minute),
                Variable(end),
                Variable(event.id),
              ],
            )
            .getSingle();
        target = newEvent.read<int>('id');
      }

      final schedules = await _db
          .customSelect(
            '''
      SELECT id, occurrence_key FROM event_reminders WHERE event_id = ? AND occurrence_key >= ?
    ''',
            variables: [Variable(event.id), Variable(occurrence.key)],
          )
          .get();
      for (final reminder in schedules) {
        final id = reminder.read<int>('id');
        await _db.customStatement(
          "UPDATE event_reminders SET occurrence_key = 'moving-' || id WHERE id = ?",
          [id],
        );
      }
      for (final reminder in schedules) {
        final shifted = civilDate(
          addCivilDays(
            DateTime.parse(reminder.read<String>('occurrence_key')),
            shift,
          ),
        );
        await _db.customStatement(
          'UPDATE event_reminders SET event_id = ?, occurrence_key = ? WHERE id = ?',
          [target, shifted, reminder.read<int>('id')],
        );
      }
      for (final exception in pending) {
        final original = exception.read<String>('original_date');
        if (original == occurrence.key) continue;
        await _db.customStatement(
          'INSERT INTO event_exceptions VALUES (?, ?, ?, ?)',
          [
            target,
            civilDate(addCivilDays(DateTime.parse(original), shift)),
            exception.readNullable<String>('override_date'),
            exception.readNullable<int>('override_minute'),
          ],
        );
      }
    });
    await _reconcileEventReminders();
  }

  Future<void> overrideEvent(
    String period,
    Occurrence occurrence, {
    DateTime? day,
    int? minute,
  }) async {
    await _db.transaction(() async {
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
    final saved = await eventReminder(occurrence);
    if (saved != null) await _refreshEventReminder(saved.id);
  }
}
