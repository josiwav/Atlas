import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:atlas/features/organization/activity.dart';
import 'package:atlas/features/organization/calendar.dart';
import 'package:atlas/features/organization/organization_repository.dart';
import 'package:atlas/features/organization/reminders.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart';

class TestReminderGateway implements ReminderGateway {
  bool allowed = false;
  final scheduled = <int, DateTime>{};

  @override
  Future<bool> hasPermission({required bool request}) async => allowed;

  @override
  Future<void> schedule(int id, DateTime instant) async {
    scheduled[id] = instant;
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async => scheduled.clear();
}

void main() {
  setUpAll(initializeTimeZones);

  test(
    'weekly calendar preserves local time across DST and applies one exception',
    () {
      const event = CalendarEvent(
        id: 1,
        title: 'Clase',
        kind: 'Clase',
        day: '2026-03-01',
        minute: 9 * 60,
        duration: 60,
        allDay: false,
        zone: 'America/New_York',
        until: '2026-03-22',
      );
      final occurrences = expandCalendar(
        event,
        [
          const EventOverride('2026-03-15', '2026-03-16', 10 * 60),
          const EventOverride('2026-03-22', null, null),
        ],
        DateTime.utc(2026, 3, 1),
        DateTime.utc(2026, 3, 24),
      );
      expect(occurrences.map((item) => item.start.toUtc()), [
        DateTime.utc(2026, 3, 1, 14),
        DateTime.utc(2026, 3, 8, 13),
        DateTime.utc(2026, 3, 16, 14),
      ]);
      expect(occurrences.map((item) => item.start.hour), [9, 9, 10]);
      final second = Occurrence(
        event,
        'other',
        occurrences.first.end,
        occurrences.first.end.add(const Duration(hours: 1)),
      );
      expect(overlaps(occurrences.first, second), isFalse);
    },
  );

  test('civil and timed deadlines have distinct exact boundaries', () {
    const civil = Deadline(
      value: '2026-12-15',
      zone: 'America/Managua',
      civil: true,
    );
    const instant = Deadline(
      value: '2026-12-16T06:00:00Z',
      zone: 'America/Managua',
      civil: false,
    );
    expect(civil.boundary, instant.boundary);
    expect(civil.passed(instant.boundary), isTrue);
    expect(instant.passed(instant.boundary), isFalse);
  });

  test(
    'captures once, leaves dates optional and stores delivery history independently',
    () async {
      final database = AtlasDatabase(
        NativeDatabase.memory(
          setup: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      addTearDown(database.close);
      final academic = AcademicRepository(database);
      final organization = OrganizationRepository(database);
      final program = await academic.saveProgram(name: 'Ciencias ambientales');
      final period = await academic.savePeriod(
        programId: program,
        name: 'Bloque 1',
        kind: 'Intensivo',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 22),
      );
      final course = await academic.enroll(periodId: period, title: 'Ecología');
      await organization.capture('Instrucciones de ejemplo');
      final source = (await organization.inbox()).single;
      final id = await organization.saveActivity(
        enrollment: course,
        title: 'Informe',
        instructions: source.text,
        inboxId: source.id,
      );
      await expectLater(
        organization.saveActivity(
          enrollment: course,
          title: 'Duplicada',
          inboxId: source.id,
        ),
        throwsException,
      );
      expect((await organization.activities(period)).length, 1);
      expect((await organization.activity(id)).deadline, isNull);
      expect((await organization.inbox()).single.classified, isTrue);

      await organization.addSubtask(id, 'Redactar');
      final subtask = (await organization.subtasks(id)).single;
      await organization.toggleSubtask(id, subtask.id, true);
      expect((await organization.activity(id)).delivery, isNull);

      const deadline = Deadline(
        value: '2026-12-15T18:00:00Z',
        zone: 'UTC',
        civil: false,
      );
      await organization.saveActivity(
        id: id,
        enrollment: course,
        title: 'Informe',
        deadline: deadline,
      );
      await organization.logDelivery(
        id,
        Delivery.delivered,
        DateTime.utc(2026, 12, 15, 19),
        'Primera entrega',
      );
      expect((await organization.activity(id)).state, WorkState.pending);
      await organization.logDelivery(
        id,
        Delivery.returned,
        DateTime.utc(2026, 12, 16),
        'Corregir tabla',
      );
      expect(
        (await organization.activity(id)).overdue(DateTime.utc(2026, 12, 16)),
        isTrue,
      );
      final log = await organization.submissions(id);
      expect(log.map((item) => item.kind), [
        Delivery.returned,
        Delivery.delivered,
      ]);
      expect(log.last.late, isTrue);
    },
  );

  test(
    'persists drafts and reconciles reminders when permissions or dates change',
    () async {
      final database = AtlasDatabase(
        NativeDatabase.memory(
          setup: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      addTearDown(database.close);
      final gateway = TestReminderGateway();
      final academic = AcademicRepository(database);
      final repository = OrganizationRepository(
        database,
        reminders: gateway,
        clock: () => DateTime.utc(2026, 12, 1),
      );
      final program = await academic.saveProgram(name: 'Ciencias');
      final period = await academic.savePeriod(
        programId: program,
        name: 'Diciembre',
        kind: 'Libre',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 21),
      );
      final enrollment = await academic.enroll(
        periodId: period,
        title: 'Ecología',
      );
      await repository.saveDraft('work', {'title': 'Borrador'});
      expect(await repository.draft('work'), {'title': 'Borrador'});
      final id = await repository.saveActivity(
        enrollment: enrollment,
        title: 'Informe',
        draftKey: 'work',
        deadline: const Deadline(
          value: '2026-12-16T18:00:00Z',
          zone: 'UTC',
          civil: false,
        ),
      );
      expect(await repository.draft('work'), isNull);

      await repository.planReminder(id, 60);
      expect((await repository.reminder(id))?.state, ReminderState.denied);
      expect(gateway.scheduled, isEmpty);
      gateway.allowed = true;
      await repository.reconcileReminders();
      expect(gateway.scheduled[id], DateTime.utc(2026, 12, 16, 17));

      await repository.saveActivity(
        id: id,
        enrollment: enrollment,
        title: 'Informe',
        deadline: const Deadline(
          value: '2026-12-17T20:00:00Z',
          zone: 'UTC',
          civil: false,
        ),
      );
      expect(gateway.scheduled[id], DateTime.utc(2026, 12, 17, 19));
      final log = await database
          .customSelect('SELECT prior_value FROM activity_deadline_changes')
          .getSingle();
      expect(log.read<String>('prior_value'), '2026-12-16T18:00:00Z');
      await repository.cancelActivity(id);
      expect(gateway.scheduled, isEmpty);
      expect((await repository.reminder(id))?.state, ReminderState.canceled);
    },
  );

  test(
    'splitting a weekly series only changes the chosen and later occurrences',
    () async {
      final database = AtlasDatabase(
        NativeDatabase.memory(
          setup: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      addTearDown(database.close);
      final academic = AcademicRepository(database);
      final gateway = TestReminderGateway()..allowed = true;
      final repository = OrganizationRepository(
        database,
        reminders: gateway,
        clock: () => DateTime.utc(2026, 3, 1),
      );
      final program = await academic.saveProgram(name: 'Ciencias');
      final period = await academic.savePeriod(
        programId: program,
        name: 'Marzo',
        kind: 'Libre',
        start: DateTime(2026, 3, 1),
        end: DateTime(2026, 3, 31),
      );
      await repository.addEvent(
        period: period,
        title: 'Clase',
        kind: 'Clase',
        day: DateTime(2026, 3, 7),
        start: 540,
        duration: 60,
        allDay: false,
        zone: 'America/Managua',
        until: DateTime(2026, 3, 28),
      );
      final original = await repository.calendar(
        period,
        DateTime.utc(2026, 3),
        DateTime.utc(2026, 4),
      );
      await repository.planEventReminder(period, original[1], 20);
      final reminder = (await repository.eventReminder(original[1]))!;
      expect(
        gateway.scheduled[-reminder.id],
        DateTime.utc(2026, 3, 14, 14, 40),
      );
      await repository.overrideEvent(period, original.last);
      await repository.splitEvent(
        period,
        original[1],
        DateTime(2026, 3, 15),
        600,
      );
      final changed = await repository.calendar(
        period,
        DateTime.utc(2026, 3),
        DateTime.utc(2026, 4),
      );
      expect(changed.map((event) => event.key), [
        '2026-03-07',
        '2026-03-15',
        '2026-03-22',
      ]);
      expect(changed.map((event) => event.start.hour), [9, 10, 10]);
      expect(
        gateway.scheduled[-reminder.id],
        DateTime.utc(2026, 3, 15, 15, 40),
      );
      await repository.overrideEvent(period, changed[1]);
      expect(gateway.scheduled, isEmpty);
      expect(
        (await repository.eventReminder(changed[1]))?.state,
        ReminderState.canceled,
      );
    },
  );
}
