import 'dart:convert';
import 'dart:io';

import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:atlas/features/grades/grade_engine.dart';
import 'package:atlas/features/grades/grade_repository.dart';
import 'package:atlas/features/organization/organization_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Exact? decimal(Object? value) =>
    value == null ? null : Exact.parse(value as String);

void main() {
  final fixture =
      jsonDecode(
            File(
              '../docs/product/fixtures/grade_cases.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  for (final item in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
    test('matches the packaged oracle for ${item['id']}', () {
      final scale = (item['scale'] as List?) ?? ['0', '100'];
      final summary = calculateGrades(
        mode: GradeMode.values.byName(item['mode'] as String),
        minimum: decimal(scale[0]),
        maximum: decimal(scale[1]),
        inputs: (item['components'] as List)
            .cast<Map<String, dynamic>>()
            .map(
              (value) => GradeInput(
                status: GradeStatus.values.byName(value['state'] as String),
                maximum: decimal(value['max']),
                weight: value['weightBps'] as int?,
                value: decimal(value['value']),
              ),
            )
            .toList(),
      );
      final expected = item['expected'] as Map<String, dynamic>;
      void compare(String key, Exact? actual) {
        if (expected.containsKey(key)) {
          expect(
            actual?.format(),
            decimal(expected[key])?.format(),
            reason: key,
          );
        }
      }

      expect(summary.error != null, expected['status'] == 'incomplete');
      compare('planned', summary.total);
      compare('accumulated', summary.accumulated);
      compare('accumulatedPercent', summary.accumulated);
      compare('coveragePercent', summary.coverage);
      compare('evaluatedPercentDisplay', summary.performance);
      compare('final', summary.finalGrade);
      compare('finalPercent', summary.finalGrade);
      final goal = summary.goal(Exact.integer(70));
      compare('target70Required', goal?.$1);
      compare('target70RequiredPoints', goal?.$1);
      compare('target70RemainingAverageDisplay', goal?.$3);
      if (expected.containsKey('target95Feasible')) {
        expect(
          summary.goal(Exact.integer(95))?.$2,
          expected['target95Feasible'],
        );
      }
    });
  }

  test('keeps zero, corrections and previous versions distinct', () async {
    final database = AtlasDatabase(
      NativeDatabase.memory(
        setup: (db) => db.execute('PRAGMA foreign_keys = ON'),
      ),
    );
    addTearDown(database.close);
    final academic = AcademicRepository(database);
    final grades = GradeRepository(database);
    final program = await academic.saveProgram(name: 'Ciencias');
    final period = await academic.savePeriod(
      programId: program,
      name: 'Mayo',
      kind: 'Intensivo',
      start: DateTime(2026, 5, 1),
      end: DateTime(2026, 5, 19),
    );
    final enrollment = await academic.enroll(periodId: period, title: 'Física');
    await grades.createScheme(enrollment, GradeMode.points);
    final first = (await grades.versions(enrollment)).single;
    final activity = await OrganizationRepository(
      database,
    ).saveActivity(enrollment: enrollment, title: 'Prueba en agenda');
    await grades.addComponent(
      enrollment,
      first,
      'Prueba',
      '30',
      activityId: activity,
    );
    await expectLater(
      grades.addComponent(
        enrollment,
        first,
        'Duplicada',
        '30',
        activityId: activity,
      ),
      throwsException,
    );
    final component = (await grades.components(first)).single;
    expect(component.linkedActivity, 'Prueba en agenda');
    await grades.record(
      enrollment,
      first,
      component,
      GradeStatus.recorded,
      '0',
      null,
    );
    expect(
      (await grades.components(first)).single.input.value?.format(),
      '0.00',
    );
    await grades.record(
      enrollment,
      first,
      component,
      GradeStatus.recorded,
      '24',
      'Corrección',
    );
    expect((await grades.history(component.id)).map((item) => item.value), [
      '24',
      '0',
    ]);
    await expectLater(
      grades.addComponent(enrollment, first, 'Nuevo', '10'),
      throwsException,
    );
    await grades.recordRecovery(
      enrollment,
      first,
      component.id,
      '28',
      'Recuperación informal',
    );
    expect((await grades.observations(component.id)).single.value, '28');
    expect(
      (await grades.components(first)).single.input.value?.format(),
      '24.00',
    );
    await grades.createScheme(
      enrollment,
      GradeMode.qualitative,
      labels: ['Logrado', 'En proceso'],
    );
    final versions = await grades.versions(enrollment);
    expect(versions.map((item) => item.version), [2, 1]);
    expect((await grades.components(versions.first)), isEmpty);
    expect(
      (await grades.components(first)).single.input.value?.format(),
      '24.00',
    );
    await expectLater(
      grades.record(
        enrollment,
        first,
        component,
        GradeStatus.absent,
        null,
        null,
      ),
      throwsException,
    );
  });
}
