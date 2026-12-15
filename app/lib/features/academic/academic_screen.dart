import 'package:flutter/material.dart';

import '../continuity/continuity_repository.dart';
import '../continuity/continuity_screen.dart';
import '../grades/grade_repository.dart';
import '../grades/grades_screen.dart';
import '../library/library_repository.dart';
import '../library/library_screen.dart';
import 'academic.dart';
import 'academic_repository.dart';

class AcademicScreen extends StatefulWidget {
  const AcademicScreen({
    super.key,
    required this.repository,
    required this.grades,
    required this.library,
    required this.continuity,
    required this.onSettings,
    required this.onSearch,
  });

  final AcademicRepository repository;
  final GradeRepository grades;
  final LibraryRepository library;
  final ContinuityRepository continuity;
  final VoidCallback onSettings;
  final VoidCallback onSearch;

  @override
  State<AcademicScreen> createState() => _AcademicScreenState();
}

class _AcademicScreenState extends State<AcademicScreen> {
  late Future<AcademicSnapshot> _snapshot = widget.repository.load();

  void _refresh() => setState(() {
    _snapshot = widget.repository.load();
  });

  Future<void> _change(Future<void> Function() operation) async {
    try {
      await operation();
      if (mounted) _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo cambiar el contexto académico.'),
          ),
        );
      }
    }
  }

  Future<void> _open(Widget screen) async {
    final changed = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => screen));
    if (mounted && changed == true) _refresh();
  }

  Future<void> _onboard() async {
    try {
      final saved = await widget.repository.readDraft();
      if (!mounted) return;
      final profile = saved['profile'] ?? '';
      await _open(
        AcademicEditor(
          title: 'Configuración académica',
          fields: _programFields(profile: profile, draft: saved),
          dates: true,
          values: saved,
          saveDraft: widget.repository.saveDraft,
          save: (values, start, end) => widget.repository.finishOnboarding(
            profileName: values['profile'],
            programName: values['program'] ?? '',
            institution: values['institution'],
            modality: values['modality'],
            regime: values['regime'],
            shift: values['shift'],
            periodName: values['period'] ?? '',
            periodKind: values['kind'] ?? '',
            start: start!,
            end: end!,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo recuperar el borrador.')),
        );
      }
    }
  }

  void _editProgram([Program? program]) {
    _open(
      AcademicEditor(
        title: program == null ? 'Nuevo programa' : 'Editar programa',
        fields: _programFields(program: program),
        save: (values, _, _) async {
          await widget.repository.saveProgram(
            id: program?.id,
            name: values['program'] ?? '',
            institution: values['institution'],
            modality: values['modality'],
            regime: values['regime'],
            shift: values['shift'],
          );
        },
      ),
    );
  }

  List<EditorField> _programFields({
    Program? program,
    String? profile,
    Map<String, String>? draft,
  }) => [
    if (profile != null)
      EditorField('profile', 'Tu nombre (opcional)', initial: profile),
    EditorField('program', 'Nombre del programa', initial: program?.name),
    EditorField(
      'institution',
      'Institución (opcional)',
      initial: program?.institution,
    ),
    EditorField('modality', 'Modalidad (opcional)', initial: program?.modality),
    EditorField(
      'regime',
      'Régimen de asistencia (opcional)',
      initial: program?.regime,
    ),
    EditorField('shift', 'Turno (opcional)', initial: program?.shift),
    if (draft != null) ...[
      const EditorField('period', 'Nombre del período'),
      const EditorField(
        'kind',
        'Tipo de período',
        hint: 'Semestre, intensivo u otro',
      ),
    ],
  ];

  void _editPeriod(Program program, [Period? period]) {
    _open(
      AcademicEditor(
        title: period == null ? 'Nuevo período' : 'Editar período',
        fields: [
          EditorField('period', 'Nombre del período', initial: period?.name),
          EditorField(
            'kind',
            'Tipo de período',
            initial: period?.kind,
            hint: 'Semestre, intensivo u otro',
          ),
        ],
        dates: true,
        values: {
          if (period != null) ...{'start': period.start, 'end': period.end},
        },
        save: (values, start, end) async {
          await widget.repository.savePeriod(
            id: period?.id,
            programId: program.id,
            name: values['period'] ?? '',
            kind: values['kind'] ?? '',
            start: start!,
            end: end!,
          );
        },
      ),
    );
  }

  void _editCourse(
    Period period, {
    CourseDefinition? definition,
    Enrollment? enrollment,
  }) {
    final course = enrollment?.course;
    _open(
      AcademicEditor(
        title: enrollment != null
            ? 'Editar materia'
            : (definition?.title ?? 'Nueva materia'),
        fields: [
          if (definition == null) ...[
            EditorField(
              'title',
              'Nombre de la materia',
              initial: course?.title,
            ),
            EditorField('code', 'Código (opcional)', initial: course?.code),
            EditorField(
              'credits',
              'Créditos (opcional)',
              initial: course?.credits,
            ),
          ],
          EditorField(
            'teacher',
            'Docente (opcional)',
            initial: enrollment?.teacher,
          ),
          EditorField(
            'contact',
            'Contacto (opcional)',
            initial: enrollment?.contact,
          ),
        ],
        save: (values, _, _) async {
          if (enrollment != null) {
            await widget.repository.updateEnrollment(
              enrollment: enrollment,
              title: values['title'] ?? '',
              code: values['code'],
              credits: values['credits'],
              teacher: values['teacher'],
              contact: values['contact'],
            );
          } else {
            await widget.repository.enroll(
              periodId: period.id,
              courseId: definition?.id,
              title: values['title'],
              code: values['code'],
              credits: values['credits'],
              teacher: values['teacher'],
              contact: values['contact'],
            );
          }
        },
      ),
    );
  }

  Future<void> _courseDetails(Period period, Enrollment item) {
    return _open(
      CourseDetailsScreen(
        period: period,
        item: item,
        grades: widget.grades,
        library: widget.library,
        onEdit: period.archived
            ? null
            : () {
                Navigator.of(context).pop();
                _editCourse(period, enrollment: item);
              },
      ),
    );
  }

  void _study(AcademicSnapshot data) {
    final program = data.activeProgram!;
    _open(
      StudyEditor(
        repository: widget.repository,
        program: program,
        methods: data.methods,
        windows: data.availability,
      ),
    );
  }

  void _profile(AcademicSnapshot data) {
    _open(
      AcademicEditor(
        title: 'Perfil local',
        fields: [
          EditorField(
            'profile',
            'Tu nombre (opcional)',
            initial: data.profileName,
          ),
        ],
        save: (values, _, _) =>
            widget.repository.setProfileName(values['profile']),
      ),
    );
  }

  Future<void> _history(AcademicSnapshot data) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Trayectoria')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                for (final period in data.periods)
                  Card(
                    child: ExpansionTile(
                      title: Text(period.name),
                      subtitle: Text(
                        '${period.kind} · ${period.start} – ${period.end}',
                      ),
                      children: [
                        FutureBuilder(
                          future: widget.repository.enrollmentsFor(period.id),
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return const ListTile(
                                title: Text('No se pudo cargar este período.'),
                              );
                            }
                            if (!snapshot.hasData) {
                              return const LinearProgressIndicator();
                            }
                            if (snapshot.requireData.isEmpty) {
                              return const ListTile(
                                title: Text('Sin materias.'),
                              );
                            }
                            return Column(
                              children: [
                                for (final item in snapshot.requireData)
                                  ListTile(
                                    title: Text(item.course.title),
                                    subtitle: Text('Intento ${item.attempt}'),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ATLAS'),
        actions: [
          IconButton(
            onPressed: widget.onSearch,
            tooltip: 'Buscar',
            icon: const Icon(Icons.search),
          ),
          IconButton(
            onPressed: widget.onSettings,
            tooltip: 'Apariencia',
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder(
          future: _snapshot,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: FilledButton(
                  onPressed: _refresh,
                  child: const Text('Reintentar cargar materias'),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Cargando materias',
                ),
              );
            }
            final data = snapshot.requireData;
            final program = data.activeProgram;
            final period = data.activePeriod;
            final theme = Theme.of(context);
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (program == null) ...[
                      const AtlasWelcome(),
                      FilledButton(
                        onPressed: _onboard,
                        child: const Text('Empezar'),
                      ),
                    ] else ...[
                      Text('Materias', style: theme.textTheme.headlineLarge),
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Programa',
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    value: program.id,
                                    items: [
                                      for (final item in data.programs)
                                        DropdownMenuItem(
                                          value: item.id,
                                          child: Text(
                                            item.name,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                    onChanged: (value) {
                                      if (value != null) {
                                        _change(
                                          () => widget.repository.selectContext(
                                            value,
                                            null,
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Período',
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    isExpanded: true,
                                    value: period?.id,
                                    hint: const Text('Seleccionar período'),
                                    items: [
                                      for (final item in data.periods)
                                        DropdownMenuItem(
                                          value: item.id,
                                          child: Text(
                                            item.name,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                    onChanged: (value) => _change(
                                      () => widget.repository.selectContext(
                                        program.id,
                                        value,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                children: [
                                  TextButton(
                                    onPressed: _editProgram,
                                    child: const Text('Nuevo programa'),
                                  ),
                                  TextButton(
                                    onPressed: () => _editProgram(program),
                                    child: const Text('Editar programa'),
                                  ),
                                  TextButton(
                                    onPressed: () => _editPeriod(program),
                                    child: const Text('Nuevo período'),
                                  ),
                                  if (period != null && !period.archived)
                                    TextButton(
                                      onPressed: () =>
                                          _editPeriod(program, period),
                                      child: const Text('Editar período'),
                                    ),
                                  if (period != null)
                                    TextButton(
                                      onPressed: () => _open(
                                        PeriodClosureScreen(
                                          period: period,
                                          repository: widget.continuity,
                                        ),
                                      ),
                                      child: Text(
                                        period.archived
                                            ? 'Reabrir período'
                                            : 'Archivar período',
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (period == null)
                        const Text(
                          'Selecciona o crea un período para ver sus materias.',
                        )
                      else ...[
                        Text(
                          '${period.kind} · ${period.start} – ${period.end}',
                        ),
                        const SizedBox(height: 12),
                        if (data.enrollments.isEmpty)
                          const Text(
                            'Aún no has inscrito materias en este período.',
                          ),
                        for (final item in data.enrollments)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Card(
                              child: ListTile(
                                leading: const Icon(Icons.school_outlined),
                                title: Text(item.course.title),
                                subtitle: Text(
                                  [
                                    'Intento ${item.attempt}',
                                    ?item.teacher,
                                  ].join(' · '),
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => _courseDetails(period, item),
                              ),
                            ),
                          ),
                        if (!period.archived) ...[
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () => _editCourse(period),
                            icon: const Icon(Icons.add),
                            label: const Text('Nueva materia'),
                          ),
                          if (data.courses.isNotEmpty)
                            OutlinedButton(
                              onPressed: () async {
                                final course =
                                    await showDialog<CourseDefinition>(
                                      context: context,
                                      builder: (_) => SimpleDialog(
                                        title: const Text(
                                          'Inscribir una materia existente',
                                        ),
                                        children: [
                                          for (final item in data.courses)
                                            SimpleDialogOption(
                                              onPressed: () => Navigator.of(
                                                context,
                                              ).pop(item),
                                              child: Text(item.title),
                                            ),
                                        ],
                                      ),
                                    );
                                if (mounted && course != null) {
                                  _editCourse(period, definition: course);
                                }
                              },
                              child: const Text('Inscribir materia existente'),
                            ),
                        ],
                      ],
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 12,
                        children: [
                          TextButton(
                            onPressed: () => _history(data),
                            child: const Text('Trayectoria'),
                          ),
                          TextButton(
                            onPressed: () => _study(data),
                            child: const Text('Métodos y disponibilidad'),
                          ),
                          TextButton(
                            onPressed: () => _profile(data),
                            child: const Text('Perfil local'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class CourseDetailsScreen extends StatelessWidget {
  const CourseDetailsScreen({
    super.key,
    required this.period,
    required this.item,
    required this.grades,
    required this.library,
    this.onEdit,
  });

  final Period period;
  final Enrollment item;
  final GradeRepository grades;
  final LibraryRepository library;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(item.course.title)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(period.name, style: Theme.of(context).textTheme.titleLarge),
          ListTile(
            title: Text('Intento ${item.attempt}'),
            subtitle: Text(
              [?item.teacher, ?item.contact, ?item.course.code].join(' · '),
            ),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.bar_chart),
            label: const Text('Ver calificaciones'),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => GradesScreen(
                  enrollment: item,
                  repository: grades,
                  readOnly: period.archived,
                ),
              ),
            ),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => LibraryLinksScreen(
                  repository: library,
                  enrollment: item.id,
                  editable: !period.archived,
                ),
              ),
            ),
            child: const Text('Documentos de la materia'),
          ),
          if (onEdit != null)
            OutlinedButton(
              onPressed: onEdit,
              child: const Text('Editar materia'),
            ),
        ],
      ),
    ),
  );
}

class AtlasWelcome extends StatelessWidget {
  const AtlasWelcome({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(36),
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Center(
            child: CustomPaint(
              size: const Size.square(92),
              painter: _AtlasMark(theme.colorScheme.primary),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Tu aprendizaje, tu recorrido',
          style: theme.textTheme.headlineLarge,
        ),
        const SizedBox(height: 12),
        const Text(
          'Organiza tus materias a tu manera. Puedes empezar sin cuenta y sin conexión.',
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _AtlasMark extends CustomPainter {
  _AtlasMark(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64, size.height / 64);
    final marker = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5.3;
    canvas.drawPath(
      Path()
        ..moveTo(14, 45)
        ..lineTo(31.8, 11)
        ..lineTo(50, 45)
        ..moveTo(22, 31)
        ..lineTo(42, 31),
      marker,
    );
    final gold = Paint()
      ..color = const Color(0xffd9a441)
      ..strokeCap = StrokeCap.round;
    final arc = Path()
      ..moveTo(13, 45)
      ..cubicTo(23, 32, 35, 26, 49, 24);
    canvas.drawPath(
      arc,
      gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.3,
    );
    canvas.drawCircle(
      const Offset(50, 24),
      3.6,
      gold..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_AtlasMark oldDelegate) => oldDelegate.color != color;
}

class EditorField {
  const EditorField(this.key, this.label, {this.initial, this.hint});
  final String key;
  final String label;
  final String? initial;
  final String? hint;
}

class AcademicEditor extends StatefulWidget {
  const AcademicEditor({
    super.key,
    required this.title,
    required this.fields,
    required this.save,
    this.dates = false,
    this.values = const {},
    this.saveDraft,
  });

  final String title;
  final List<EditorField> fields;
  final bool dates;
  final Map<String, String> values;
  final Future<void> Function(Map<String, String>, DateTime?, DateTime?) save;
  final Future<void> Function(Map<String, String>)? saveDraft;

  @override
  State<AcademicEditor> createState() => _AcademicEditorState();
}

class _AcademicEditorState extends State<AcademicEditor> {
  late final controllers = {
    for (final field in widget.fields)
      field.key: TextEditingController(
        text: widget.values[field.key] ?? field.initial,
      ),
  };
  late DateTime? start = DateTime.tryParse(widget.values['start'] ?? '');
  late DateTime? end = DateTime.tryParse(widget.values['end'] ?? '');
  String? error;
  bool busy = false;

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(bool isStart) async {
    final value = await showDatePicker(
      context: context,
      initialDate: (isStart ? start : end) ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (!mounted || value == null) return;
    setState(() {
      if (isStart) {
        start = value;
      } else {
        end = value;
      }
    });
  }

  Future<void> _save({bool draft = false}) async {
    if (busy) return;
    if (widget.dates && !draft && (start == null || end == null)) {
      setState(() => error = 'Selecciona las dos fechas del período.');
      return;
    }
    final values = {
      for (final field in controllers.entries) field.key: field.value.text,
      if (start != null) 'start': civilDate(start!),
      if (end != null) 'end': civilDate(end!),
    };
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (draft) {
        await widget.saveDraft!(values);
      } else {
        await widget.save(values, start, end);
      }
      if (mounted) Navigator.of(context).pop(!draft);
    } on AcademicInputException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No se pudo guardar. Tus cambios siguen en el formulario.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            for (final field in widget.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: controllers[field.key],
                  enabled: !busy,
                  decoration: InputDecoration(
                    labelText: field.label,
                    hintText: field.hint,
                  ),
                ),
              ),
            if (widget.dates) ...[
              OutlinedButton.icon(
                onPressed: busy ? null : () => _pick(true),
                icon: const Icon(Icons.calendar_today),
                label: Text(
                  start == null
                      ? 'Fecha de inicio'
                      : 'Inicio · ${civilDate(start!)}',
                ),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _pick(false),
                icon: const Icon(Icons.event),
                label: Text(
                  end == null ? 'Fecha de fin' : 'Fin · ${civilDate(end!)}',
                ),
              ),
            ],
            if (error case final message?)
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : () => _save(),
              child: const Text('Guardar'),
            ),
            if (widget.saveDraft != null)
              TextButton(
                onPressed: busy ? null : () => _save(draft: true),
                child: const Text('Guardar borrador'),
              ),
          ],
        ),
      ),
    );
  }
}

class StudyEditor extends StatefulWidget {
  const StudyEditor({
    super.key,
    required this.repository,
    required this.program,
    required this.methods,
    required this.windows,
  });

  final AcademicRepository repository;
  final Program program;
  final List<String> methods;
  final List<StudyWindow> windows;

  @override
  State<StudyEditor> createState() => _StudyEditorState();
}

class _StudyEditorState extends State<StudyEditor> {
  late final controller = TextEditingController(
    text: widget.methods.join('\n'),
  );
  late final windows = [...widget.windows];
  String? error;
  bool saving = false;
  static const days = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  String _time(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

  Future<void> _addWindow() async {
    final day = await showDialog<int>(
      context: context,
      builder: (_) => SimpleDialog(
        title: const Text('Día disponible'),
        children: [
          for (var index = 0; index < days.length; index++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(index + 1),
              child: Text(days[index]),
            ),
        ],
      ),
    );
    if (!mounted || day == null) return;
    final start = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 17, minute: 0),
      helpText: 'Hora de inicio',
    );
    if (!mounted || start == null) return;
    final end = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 18, minute: 0),
      helpText: 'Hora de fin',
    );
    if (!mounted || end == null) return;
    try {
      final candidate = StudyWindow(
        day,
        start.hour * 60 + start.minute,
        end.hour * 60 + end.minute,
      );
      setState(() {
        windows.add(candidate);
        error = null;
      });
    } on AcademicInputException catch (failure) {
      setState(() => error = failure.message);
    }
  }

  Future<void> _save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.replaceStudyPreferences(
        widget.program.id,
        controller.text.split('\n'),
        windows,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AcademicInputException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(() => error = 'No se pudieron guardar tus preferencias.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Métodos y disponibilidad')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: controller,
            minLines: 2,
            maxLines: 5,
            enabled: !saving,
            decoration: const InputDecoration(
              labelText: 'Métodos de estudio',
              helperText: 'Escribe un método por línea.',
            ),
          ),
          const SizedBox(height: 16),
          for (var index = 0; index < windows.length; index++)
            ListTile(
              title: Text(days[windows[index].weekday - 1]),
              subtitle: Text(
                '${_time(windows[index].start)} – ${_time(windows[index].end)}',
              ),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Quitar intervalo',
                onPressed: saving
                    ? null
                    : () => setState(() => windows.removeAt(index)),
              ),
            ),
          OutlinedButton(
            onPressed: saving ? null : _addWindow,
            child: const Text('Añadir intervalo semanal'),
          ),
          if (error case final message?)
            Semantics(liveRegion: true, child: Text(message)),
          FilledButton(
            onPressed: saving ? null : _save,
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
}
