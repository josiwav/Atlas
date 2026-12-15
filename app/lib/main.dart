import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'core/app_version.dart';
import 'core/storage/atlas_database.dart';
import 'core/theme/atlas_theme.dart';
import 'features/academic/academic_repository.dart';
import 'features/academic/academic_screen.dart';
import 'features/continuity/continuity_repository.dart';
import 'features/continuity/continuity_screen.dart';
import 'features/grades/grade_repository.dart';
import 'features/library/library_repository.dart';
import 'features/library/library_screen.dart';
import 'features/organization/organization_repository.dart';
import 'features/organization/organization_screen.dart';
import 'features/search/global_search.dart';
import 'features/settings/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  try {
    final current = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(current.identifier));
  } catch (_) {
    tz.setLocalLocation(tz.UTC);
  }
  runApp(const AtlasBootstrap());
}

class AtlasBootstrap extends StatefulWidget {
  const AtlasBootstrap({super.key});

  @override
  State<AtlasBootstrap> createState() => _AtlasBootstrapState();
}

class _AtlasBootstrapState extends State<AtlasBootstrap> {
  late Future<(AtlasDatabase, Directory)> _startup = _open();
  AtlasDatabase? _database;

  Future<(AtlasDatabase, Directory)> _open() async {
    final root = await getApplicationSupportDirectory();
    final database = AtlasDatabase.open(
      File(p.join(root.path, 'atlas.sqlite')),
    );
    final repository = LocalSettingsRepository(database);
    try {
      await repository.read();
      _database = database;
      return (database, root);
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
    return FutureBuilder<(AtlasDatabase, Directory)>(
      future: _startup,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          final (database, root) = snapshot.requireData;
          final blobs = BlobStore(Directory(p.join(root.path, 'assets')));
          final organization = OrganizationRepository(database);
          return AtlasApp(
            settings: LocalSettingsRepository(database),
            academic: AcademicRepository(database),
            organization: organization,
            grades: GradeRepository(database),
            library: LibraryRepository(database, blobs),
            search: GlobalSearchRepository(database),
            continuity: ContinuityRepository(
              database,
              blobs,
              Directory(p.join(root.path, 'backups')),
              onPeriodChange: organization.reconcileReminders,
            ),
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
                              onPressed: () => setState(() {
                                _startup = _open();
                              }),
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
  const AtlasApp({
    super.key,
    required this.settings,
    required this.academic,
    required this.organization,
    required this.grades,
    required this.library,
    required this.continuity,
    required this.search,
  });

  final SettingsRepository settings;
  final AcademicRepository academic;
  final OrganizationRepository organization;
  final GradeRepository grades;
  final LibraryRepository library;
  final ContinuityRepository continuity;
  final GlobalSearchRepository search;

  @override
  State<AtlasApp> createState() => _AtlasAppState();
}

class _AtlasAppState extends State<AtlasApp> with WidgetsBindingObserver {
  late Future<AtlasSettings> _savedSettings = widget.settings.read();
  AtlasTheme? _selectedTheme;
  int _restoreGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reconcile();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reconcile();
  }

  Future<void> _reconcile() async {
    try {
      await widget.organization.reconcileReminders();
    } catch (_) {
      // Reminder reconciliation is independent of opening academic data.
    }
  }

  Future<void> _updateTheme(AtlasTheme selected) async {
    await widget.settings.updateTheme(selected);
    if (mounted) setState(() => _selectedTheme = selected);
  }

  Future<void> _clearRestoredNotifications() async {
    try {
      await widget.organization.clearSystemReminders();
    } catch (_) {
      if (mounted) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger?.showSnackBar(
          const SnackBar(
            content: Text('Revisa los avisos de ATLAS en el dispositivo.'),
          ),
        );
      }
    }
  }

  void _restoreState() {
    _clearRestoredNotifications();
    setState(() {
      _savedSettings = widget.settings.read();
      _selectedTheme = null;
      _restoreGeneration++;
    });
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
            builder: (context) => _MobileNavigation(
              key: ValueKey(_restoreGeneration),
              academic: widget.academic,
              organization: widget.organization,
              grades: widget.grades,
              library: widget.library,
              continuity: widget.continuity,
              search: widget.search,
              onSettings: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AppearanceScreen(
                    theme: theme,
                    updateTheme: _updateTheme,
                    readTheme: () async => (await widget.settings.read()).theme,
                    onData: (routeContext) =>
                        Navigator.of(routeContext).push<void>(
                          MaterialPageRoute(
                            builder: (_) => DataScreen(
                              repository: widget.continuity,
                              onRestored: _restoreState,
                            ),
                          ),
                        ),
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

class _MobileNavigation extends StatefulWidget {
  const _MobileNavigation({
    super.key,
    required this.academic,
    required this.organization,
    required this.grades,
    required this.library,
    required this.continuity,
    required this.search,
    required this.onSettings,
  });

  final AcademicRepository academic;
  final OrganizationRepository organization;
  final GradeRepository grades;
  final LibraryRepository library;
  final ContinuityRepository continuity;
  final GlobalSearchRepository search;
  final VoidCallback onSettings;

  @override
  State<_MobileNavigation> createState() => _MobileNavigationState();
}

class _MobileNavigationState extends State<_MobileNavigation> {
  int destination = 2;
  bool _userSelected = false;

  @override
  void initState() {
    super.initState();
    _initialDestination();
  }

  Future<void> _initialDestination() async {
    try {
      final current = await widget.academic.load();
      if (mounted && !_userSelected && current.activePeriod != null) {
        setState(() => destination = 0);
      }
    } catch (_) {
      // The initial screen displays the data-loading error and can retry it.
    }
  }

  void _selectDestination(int index) => setState(() {
    _userSelected = true;
    destination = index;
  });

  Future<void> _openHit(BuildContext context, SearchHit hit) async {
    final Widget page;
    switch (hit.kind) {
      case SearchKind.document:
        final document = (await widget.library.documents()).firstWhere(
          (item) => item.id == int.parse(hit.id),
        );
        page = DocumentScreen(repository: widget.library, document: document);
      case SearchKind.activity:
        final data = await widget.academic.load(periodId: hit.period);
        page = ActivityDetails(
          id: int.parse(hit.id),
          data: data,
          repository: widget.organization,
          library: widget.library,
        );
      case SearchKind.course:
        final data = await widget.academic.load(periodId: hit.period);
        final enrollment = data.enrollments.firstWhere(
          (item) => item.id == hit.id,
        );
        page = CourseDetailsScreen(
          period: data.activePeriod!,
          item: enrollment,
          grades: widget.grades,
          library: widget.library,
        );
    }
    if (!context.mounted) return;
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  void _openSearch() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) =>
          GlobalSearchScreen(repository: widget.search, open: _openHit),
    ),
  );

  @override
  Widget build(BuildContext context) {
    const destinations = [
      NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Inicio'),
      NavigationDestination(
        icon: Icon(Icons.calendar_month_outlined),
        label: 'Agenda',
      ),
      NavigationDestination(
        icon: Icon(Icons.school_outlined),
        label: 'Materias',
      ),
      NavigationDestination(
        icon: Icon(Icons.folder_outlined),
        label: 'Biblioteca',
      ),
    ];
    final body = switch (destination) {
      0 || 1 => OrganizationScreen(
        key: ValueKey(destination),
        academic: widget.academic,
        repository: widget.organization,
        library: widget.library,
        home: destination == 0,
        onSearch: _openSearch,
      ),
      3 => LibraryScreen(repository: widget.library, onSearch: _openSearch),
      _ => AcademicScreen(
        repository: widget.academic,
        grades: widget.grades,
        library: widget.library,
        continuity: widget.continuity,
        onSearch: _openSearch,
        onSettings: widget.onSettings,
      ),
    };
    if (MediaQuery.sizeOf(context).width >= 600) {
      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              child: NavigationRail(
                selectedIndex: destination,
                onDestinationSelected: _selectDestination,
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final item in destinations)
                    NavigationRailDestination(
                      icon: item.icon,
                      label: Text(item.label),
                    ),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: destination,
        onDestinationSelected: _selectDestination,
        destinations: destinations,
      ),
    );
  }
}

class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({
    super.key,
    required this.theme,
    required this.updateTheme,
    required this.readTheme,
    required this.onData,
  });

  final AtlasTheme theme;
  final Future<void> Function(AtlasTheme) updateTheme;
  final Future<void> Function(BuildContext) onData;
  final Future<AtlasTheme> Function() readTheme;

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
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  icon: const Icon(Icons.archive_outlined),
                  label: const Text('Datos y copias de seguridad'),
                  onPressed: () async {
                    await widget.onData(context);
                    final updated = await widget.readTheme();
                    if (mounted) setState(() => _selected = updated);
                  },
                ),
                TextButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'ATLAS',
                    applicationVersion: atlasVersion,
                  ),
                  child: const Text('Licencias'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
