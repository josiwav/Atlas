import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/storage/atlas_database.dart';
import 'core/theme/atlas_theme.dart';
import 'features/academic/academic_repository.dart';
import 'features/academic/academic_screen.dart';
import 'features/settings/settings_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AtlasBootstrap());
}

class AtlasBootstrap extends StatefulWidget {
  const AtlasBootstrap({super.key});

  @override
  State<AtlasBootstrap> createState() => _AtlasBootstrapState();
}

class _AtlasBootstrapState extends State<AtlasBootstrap> {
  late Future<AtlasDatabase> _startup = _open();
  AtlasDatabase? _database;

  Future<AtlasDatabase> _open() async {
    final database = await AtlasDatabase.openPrivate();
    final repository = LocalSettingsRepository(database);
    try {
      await repository.read();
      _database = database;
      return database;
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  @override
  void dispose() {
    _database?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AtlasDatabase>(
      future: _startup,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          final database = snapshot.requireData;
          return AtlasApp(
            settings: LocalSettingsRepository(database),
            academic: AcademicRepository(database),
          );
        }
        return MaterialApp(
          locale: const Locale('es'),
          supportedLocales: const [Locale('es')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: atlasTheme(Brightness.light),
          darkTheme: atlasTheme(Brightness.dark),
          home: Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: snapshot.hasError
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'No se pudieron abrir los datos de ATLAS.',
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: () =>
                                  setState(() => _startup = _open()),
                              child: const Text('Reintentar'),
                            ),
                          ],
                        )
                      : const CircularProgressIndicator(
                          semanticsLabel: 'Abriendo ATLAS',
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class AtlasApp extends StatefulWidget {
  const AtlasApp({super.key, required this.settings, required this.academic});

  final SettingsRepository settings;
  final AcademicRepository academic;

  @override
  State<AtlasApp> createState() => _AtlasAppState();
}

class _AtlasAppState extends State<AtlasApp> {
  late final Future<AtlasSettings> _savedSettings = widget.settings.read();
  AtlasTheme? _selectedTheme;

  Future<void> _updateTheme(AtlasTheme selected) async {
    await widget.settings.updateTheme(selected);
    if (mounted) setState(() => _selectedTheme = selected);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AtlasSettings>(
      future: _savedSettings,
      builder: (context, snapshot) {
        final theme =
            _selectedTheme ?? snapshot.data?.theme ?? AtlasTheme.system;
        return MaterialApp(
          title: 'ATLAS',
          locale: Locale(snapshot.data?.language ?? 'es'),
          supportedLocales: const [Locale('es')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: atlasTheme(Brightness.light),
          darkTheme: atlasTheme(Brightness.dark),
          themeMode: ThemeMode.values.byName(theme.name),
          home: Builder(
            builder: (context) => AcademicScreen(
              repository: widget.academic,
              onSettings: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      AppearanceScreen(theme: theme, updateTheme: _updateTheme),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({
    super.key,
    required this.theme,
    required this.updateTheme,
  });

  final AtlasTheme theme;
  final Future<void> Function(AtlasTheme) updateTheme;

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  late AtlasTheme _selected = widget.theme;
  bool _saving = false;

  Future<void> _select(AtlasTheme theme) async {
    if (_saving || theme == _selected) return;
    setState(() => _saving = true);
    try {
      await widget.updateTheme(theme);
      if (mounted) setState(() => _selected = theme);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar la apariencia.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Apariencia')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              children: [
                Card(
                  child: RadioGroup<AtlasTheme>(
                    groupValue: _selected,
                    onChanged: (selected) {
                      if (selected != null) _select(selected);
                    },
                    child: Column(
                      children: [
                        RadioListTile(
                          value: AtlasTheme.system,
                          title: const Text('Sistema'),
                          enabled: !_saving,
                        ),
                        RadioListTile(
                          value: AtlasTheme.light,
                          title: const Text('Claro'),
                          enabled: !_saving,
                        ),
                        RadioListTile(
                          value: AtlasTheme.dark,
                          title: const Text('Oscuro'),
                          enabled: !_saving,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
