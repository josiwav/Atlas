import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/academic/academic.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AtlasDatabase database;
  late AcademicRepository repository;

  setUp(() {
    database = AtlasDatabase(
      NativeDatabase.memory(
        setup: (db) {
          db.execute('PRAGMA foreign_keys = ON');
        },
      ),
    );
    repository = AcademicRepository(database);
  });

  tearDown(() => database.close());

  Future<String> createPeriod(String name, {String? program}) async {
    final id =
        program ??
        await repository.saveProgram(
          name: name,
          modality: 'Híbrida',
          regime: 'Dominical',
        );
    return repository.savePeriod(
      programId: id,
      name: 'Intensivo',
      kind: 'Libre',
      start: DateTime(2026, 4, 1),
      end: DateTime(2026, 4, 19),
    );
  }

  test(
    'recovers onboarding draft and creates an optional-credit intensive course',
    () async {
      await repository.saveDraft({'program': 'Ingeniería'});
      expect(await repository.readDraft(), {'program': 'Ingeniería'});
      await repository.finishOnboarding(
        profileName: 'Persona de prueba',
        programName: 'Ingeniería',
        periodName: 'Abril',
        periodKind: 'Intensivo',
        start: DateTime(2026, 4, 1),
        end: DateTime(2026, 4, 19),
      );
      final state = await repository.load();
      expect(state.activePeriod?.start, '2026-04-01');
      expect(state.profileName, 'Persona de prueba');
      expect(await repository.readDraft(), isEmpty);
      await repository.enroll(
        periodId: state.activePeriod!.id,
        title: 'Física',
      );
      expect(
        (await repository.load()).enrollments.single.course.credits,
        isNull,
      );
    },
  );

  test(
    'isolates overlapping programs and preserves attempts across periods',
    () async {
      final firstPeriod = await createPeriod('Ingeniería');
      final firstProgram = (await repository.load()).activeProgram!;
      await repository.enroll(
        periodId: firstPeriod,
        title: 'Física',
        credits: '3,5',
      );
      final first = (await repository.load()).enrollments.single;
      final secondProgramPeriod = await createPeriod('Arte');
      await repository.enroll(periodId: secondProgramPeriod, title: 'Modelado');
      await expectLater(
        repository.enroll(
          periodId: secondProgramPeriod,
          courseId: first.course.id,
        ),
        throwsA(isA<Exception>()),
      );
      expect(
        (await repository.load()).enrollments.single.course.title,
        'Modelado',
      );
      final secondPeriod = await createPeriod(
        'Ingeniería',
        program: firstProgram.id,
      );
      await repository.enroll(
        periodId: secondPeriod,
        courseId: first.course.id,
      );
      expect((await repository.load()).enrollments.single.attempt, 2);
      expect(
        (await repository.enrollmentsFor(firstPeriod)).single.id,
        first.id,
      );
    },
  );

  test(
    'invalid onboarding and overlapping availability preserve previous data',
    () async {
      await repository.saveDraft({'program': 'Filosofía'});
      await expectLater(
        repository.finishOnboarding(
          programName: 'Filosofía',
          periodName: 'Abril',
          periodKind: 'Libre',
          start: DateTime(2026, 4, 20),
          end: DateTime(2026, 4, 19),
        ),
        throwsA(isA<AcademicInputException>()),
      );
      expect((await repository.load()).programs, isEmpty);
      expect(await repository.readDraft(), {'program': 'Filosofía'});

      final id = await repository.saveProgram(name: 'Filosofía');
      await repository.replaceStudyPreferences(
        id,
        ['Lectura'],
        [StudyWindow(7, 540, 600)],
      );
      await expectLater(
        repository.replaceStudyPreferences(
          id,
          ['Fichas'],
          [StudyWindow(7, 540, 600), StudyWindow(7, 580, 610)],
        ),
        throwsA(isA<AcademicInputException>()),
      );
      final snapshot = await repository.load();
      expect(snapshot.methods, ['Lectura']);
      expect(snapshot.availability.single.weekday, 7);
    },
  );
}
