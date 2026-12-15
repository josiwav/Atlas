import 'dart:io';

import 'package:atlas/core/storage/atlas_database.dart';
import 'package:atlas/features/continuity/continuity_repository.dart';
import 'package:atlas/features/academic/academic_repository.dart';
import 'package:atlas/features/grades/grade_repository.dart';
import 'package:atlas/features/library/library_repository.dart';
import 'package:atlas/features/organization/organization_repository.dart';
import 'package:drift/native.dart';
import 'package:atlas/features/search/global_search.dart';
import 'package:atlas/features/settings/settings_repository.dart';
import 'package:atlas/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

class MemorySettings implements SettingsRepository {
  AtlasTheme value = AtlasTheme.system;

  @override
  Future<AtlasSettings> read() async =>
      AtlasSettings(theme: value, language: 'es');

  @override
  Future<void> updateTheme(AtlasTheme theme) async => value = theme;
}

void main() {
  test(
    'preserves settings from v1 and persists changes after reopening',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'atlas-settings-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File(p.join(directory.path, 'atlas.sqlite'));
      final fixture = sqlite3.open(file.path);
      try {
        fixture.execute(
          'CREATE TABLE settings (id INTEGER PRIMARY KEY, theme TEXT NOT NULL)',
        );
        fixture.execute("INSERT INTO settings VALUES (1, 'dark')");
        fixture.userVersion = 1;
      } finally {
        fixture.close();
      }

      final database = AtlasDatabase.open(file);
      try {
        final settings = LocalSettingsRepository(database);
        expect((await settings.read()).theme, AtlasTheme.dark);
        expect((await settings.read()).language, 'es');
        await settings.updateTheme(AtlasTheme.light);
      } finally {
        await database.close();
      }
      final reopened = AtlasDatabase.open(file);
      try {
        expect(
          (await LocalSettingsRepository(reopened).read()).theme,
          AtlasTheme.light,
        );
      } finally {
        await reopened.close();
      }
    },
  );

  testWidgets('switches theme at twice the text size on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final settings = MemorySettings();
    final database = AtlasDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final assets = Directory.systemTemp.createTempSync('atlas-theme-assets-');
    addTearDown(() => assets.delete(recursive: true));
    await tester.pumpWidget(
      AtlasApp(
        settings: settings,
        academic: AcademicRepository(database),
        organization: OrganizationRepository(database),
        grades: GradeRepository(database),
        library: LibraryRepository(database, BlobStore(assets)),
        continuity: ContinuityRepository(database, BlobStore(assets), assets),
        search: GlobalSearchRepository(database),
      ),
    );
    await tester.tap(find.byTooltip('Apariencia'));
    await tester.pumpAndSettle();
    final dark = find.text('Oscuro');
    await tester.scrollUntilVisible(dark.hitTestable(), 120);
    await tester.pumpAndSettle();
    await tester.tap(dark);
    await tester.pumpAndSettle();
    expect(settings.value, AtlasTheme.dark);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(tester.takeException(), isNull);
  });
}
