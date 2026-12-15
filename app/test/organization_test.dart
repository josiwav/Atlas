import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:atlas/features/organization/activity.dart';
import 'package:atlas/features/organization/calendar.dart';
import 'package:atlas/features/organization/organization_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart';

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
}
