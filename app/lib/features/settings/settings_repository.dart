import 'package:drift/drift.dart';

import '../../core/storage/atlas_database.dart';

enum AtlasTheme { system, light, dark }

class AtlasSettings {
  const AtlasSettings({required this.theme, required this.language});

  final AtlasTheme theme;
  final String language;
}

abstract interface class SettingsRepository {
  Future<AtlasSettings> read();
  Future<void> updateTheme(AtlasTheme theme);
}

class LocalSettingsRepository implements SettingsRepository {
  LocalSettingsRepository(this._database);

  final AtlasDatabase _database;

  @override
  Future<AtlasSettings> read() async {
    final settings = await _database
        .customSelect('SELECT theme, language FROM settings WHERE id = 1')
        .getSingle();
    return AtlasSettings(
      theme: AtlasTheme.values.byName(settings.read<String>('theme')),
      language: settings.read<String>('language'),
    );
  }

  @override
  Future<void> updateTheme(AtlasTheme theme) async {
    await _database.customUpdate(
      'UPDATE settings SET theme = ? WHERE id = 1',
      variables: [Variable(theme.name)],
    );
  }
}
