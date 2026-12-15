import 'dart:io';
import 'dart:ui' show Size;

import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:atlas/features/continuity/continuity_repository.dart';
import 'package:atlas/features/grades/grade_repository.dart';
import 'package:atlas/features/library/library_repository.dart';
import 'package:atlas/features/organization/organization_repository.dart';
import 'package:atlas/features/search/global_search.dart';
import 'package:atlas/features/settings/settings_repository.dart';
import 'package:atlas/main.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart';

import 'support/academic_scenario.dart';

void main() {
  setUpAll(initializeTimeZones);
  testWidgets(
    'academic workflow from onboarding to persisted dark mode and search',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final files = Directory.systemTemp.createTempSync('atlas-journey-');
      addTearDown(() => files.delete(recursive: true));
      final database = AtlasDatabase(
        NativeDatabase.memory(
          setup: (engine) => engine.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      addTearDown(database.close);
      final blobs = BlobStore(files);
      final settings = LocalSettingsRepository(database);
      await tester.pumpWidget(
        AtlasApp(
          settings: settings,
          academic: AcademicRepository(database),
          organization: OrganizationRepository(database),
          grades: GradeRepository(database),
          library: LibraryRepository(database, blobs),
          continuity: ContinuityRepository(database, blobs, files),
          search: GlobalSearchRepository(database),
        ),
      );
      await runAcademicScenario(tester);
      expect((await settings.read()).theme, AtlasTheme.dark);
    },
  );
}
