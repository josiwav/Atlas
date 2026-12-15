import 'package:flutter/material.dart';

import '../academic/academic.dart';
import '../academic/academic_screen.dart';
import 'grade_engine.dart';
import 'grade_repository.dart';

class GradesScreen extends StatefulWidget {
  const GradesScreen({
    super.key,
    required this.enrollment,
    required this.repository,
    required this.readOnly,
  });
  final Enrollment enrollment;
  final GradeRepository repository;
  final bool readOnly;

  @override
  State<GradesScreen> createState() => _GradesScreenState();
}

class _GradesScreenState extends State<GradesScreen> {
  late Future<List<GradeVersion>> _versions = widget.repository.versions(
    widget.enrollment.id,
  );
  int? _selected;
  final _goal = TextEditingController();
  Exact? _target;
  String? _targetError;

  @override
  void dispose() {
    _goal.dispose();
    super.dispose();
  }

  void _reload({bool active = false}) {
    if (!mounted) return;
    setState(() {
      if (active) _selected = null;
      _versions = widget.repository.versions(widget.enrollment.id);
    });
  }

  Future<void> _create(GradeVersion? previous) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _SchemeEditor(
          enrollment: widget.enrollment.id,
          repository: widget.repository,
          previous: previous,
        ),
      ),
    );
    _reload(active: true);
  }

  Future<void> _component(GradeVersion version) async {
    final activities = await widget.repository.availableActivities(
      widget.enrollment.id,
    );
    if (!mounted) return;
    int? activityId;
    if (activities.isNotEmpty) {
      activityId = await showDialog<int>(
        context: context,
        builder: (_) => SimpleDialog(
          title: const Text('Vincular actividad (opcional)'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context),
              child: const Text('Sin actividad'),
            ),
            for (final (id, name) in activities)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, id),
                child: Text(name),
              ),
          ],
        ),
      );
    }
    if (!mounted) return;
    final measure = switch (version.mode) {
      GradeMode.points => 'Puntos máximos',
      GradeMode.weights => 'Peso (%)',
      GradeMode.qualitative => null,
    };
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AcademicEditor(
          title: 'Componente de evaluación',
          fields: [
            const EditorField('name', 'Nombre'),
            if (measure != null) EditorField('amount', measure),
          ],
          save: (values, _, _) => widget.repository.addComponent(
            widget.enrollment.id,
            version,
            values['name'] ?? '',
            values['amount'],
            activityId: activityId,
          ),
        ),
      ),
    );
    _reload();
  }

  void _simulate() {
    setState(() {
      try {
        _target = Exact.parse(_goal.text);
        _targetError = null;
      } on AcademicInputException catch (error) {
        _targetError = error.message;
        _target = null;
      }
    });
  }

  Widget _summary(GradeSummary summary, GradeVersion version) {
    final style = Theme.of(context).textTheme;
    final qualitative = version.mode == GradeMode.qualitative;
    final score = summary.accumulated;
    final goal = _target == null ? null : summary.goal(_target!);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Resumen del esquema', style: style.titleLarge),
            if (summary.error case final error?)
              Text(error)
            else ...[
              if (score != null)
                Text(
                  '${score.format()} / ${summary.total!.format()}',
                  style: style.headlineLarge,
                ),
              if (summary.coverage case final coverage?)
                Text(
                  'Cobertura${qualitative ? ' por componentes' : ''} · ${coverage.format()} %',
                ),
              if (summary.performance case final performance?)
                Text('Rendimiento evaluado · ${performance.format()} %')
              else if (!qualitative)
                const Text('Sin notas evaluadas'),
              if (!qualitative)
                Text(
                  summary.finalGrade == null
                      ? 'Nota final pendiente'
                      : 'Nota final · ${summary.finalGrade!.format()}',
                ),
              if (!qualitative && summary.total != null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _goal,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Simular meta',
                    errorText: _targetError,
                  ),
                ),
                TextButton(
                  onPressed: _simulate,
                  child: const Text('Calcular meta'),
                ),
                if (goal case (
                  final needed,
                  final possible,
                  final average,
                )) ...[
                  Text(
                    'Aporte necesario: ${needed.format()} · ${possible ? 'Factible' : 'Fuera del alcance restante'}',
                  ),
                  if (average != null)
                    Text(
                      'Promedio necesario sobre lo restante: ${average.format()} %',
                    ),
                  if (summary.absences)
                    const Text(
                      'Supone que las evaluaciones ausentes pueden resolverse.',
                    ),
                ] else if (_target != null)
                  const Text(
                    'La meta debe estar dentro del total del esquema.',
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Calificaciones')),
    body: SafeArea(
      child: FutureBuilder(
        future: _versions,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('No se pudieron cargar las calificaciones.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final versions = snapshot.requireData;
          final version =
              versions.where((item) => item.id == _selected).firstOrNull ??
              versions.firstOrNull;
          final editable =
              !widget.readOnly && version?.id == versions.firstOrNull?.id;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                widget.enrollment.course.title,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 16),
              if (version == null)
                const Text(
                  'Aún no hay un esquema de evaluación para esta inscripción.',
                )
              else ...[
                DropdownButtonFormField<int>(
                  initialValue: version.id,
                  decoration: const InputDecoration(
                    labelText: 'Versión del esquema',
                  ),
                  items: [
                    for (final item in versions)
                      DropdownMenuItem(
                        value: item.id,
                        child: Text(
                          'Versión ${item.version} · ${item.mode.label}',
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() {
                    _selected = value;
                    _target = null;
                    _goal.clear();
                  }),
                ),
                const SizedBox(height: 16),
                FutureBuilder(
                  future: widget.repository.components(version),
                  builder: (context, entries) {
                    if (entries.hasError) {
                      return const Text(
                        'No se pudieron cargar los componentes.',
                      );
                    }
                    if (!entries.hasData) {
                      return const LinearProgressIndicator();
                    }
                    final components = entries.requireData;
                    final summary = calculateGrades(
                      mode: version.mode,
                      inputs: components.map((item) => item.input).toList(),
                      minimum: version.minimum,
                      maximum: version.maximum,
                      pointsExempt: version.pointsExempt,
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _summary(summary, version),
                        const SizedBox(height: 12),
                        for (final component in components)
                          ListTile(
                            title: Text(component.name),
                            subtitle: Text(
                              [
                                component.input.status.label,
                                ?component.linkedActivity,
                                if (component.input.value case final value?)
                                  value.format(),
                                ?component.input.label,
                                if (component.input.maximum case final maximum?)
                                  'Máx. ${maximum.format()}',
                                if (component.input.weight case final weight?)
                                  '${(Exact.integer(weight) / Exact.integer(100)).format()} %',
                              ].join(' · '),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              await Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => _GradeRecordScreen(
                                    enrollment: widget.enrollment.id,
                                    version: version,
                                    component: component,
                                    repository: widget.repository,
                                    editable: editable,
                                  ),
                                ),
                              );
                              _reload();
                            },
                          ),
                      ],
                    );
                  },
                ),
                if (editable)
                  OutlinedButton(
                    onPressed: () => _component(version),
                    child: const Text('Añadir componente'),
                  ),
              ],
              if (!widget.readOnly)
                FilledButton(
                  onPressed: () => _create(versions.firstOrNull),
                  child: Text(
                    version == null
                        ? 'Crear esquema'
                        : 'Nueva versión del esquema',
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _SchemeEditor extends StatefulWidget {
  const _SchemeEditor({
    required this.enrollment,
    required this.repository,
    this.previous,
  });
  final String enrollment;
  final GradeRepository repository;
  final GradeVersion? previous;
  @override
  State<_SchemeEditor> createState() => _SchemeEditorState();
}

class _SchemeEditorState extends State<_SchemeEditor> {
  late GradeMode mode = widget.previous?.mode ?? GradeMode.points;
  final minimum = TextEditingController(text: '0');
  final maximum = TextEditingController(text: '100');
  final labels = TextEditingController();
  bool exemptions = false;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    for (final controller in [minimum, maximum, labels]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.createScheme(
        widget.enrollment,
        mode,
        minimum: mode == GradeMode.weights ? minimum.text : null,
        maximum: mode == GradeMode.weights ? maximum.text : null,
        labels: mode == GradeMode.qualitative ? labels.text.split('\n') : [],
        pointsExempt: exemptions,
      );
      if (mounted) Navigator.pop(context);
    } on AcademicInputException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo crear la versión.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Esquema de evaluación')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.previous case final previous?)
            Text(
              'La versión ${previous.version} y sus notas quedarán en el historial. La nueva versión comienza sin componentes ni notas.',
            ),
          const SizedBox(height: 16),
          DropdownButtonFormField<GradeMode>(
            initialValue: mode,
            decoration: const InputDecoration(labelText: 'Método'),
            items: [
              for (final method in GradeMode.values)
                DropdownMenuItem(value: method, child: Text(method.label)),
            ],
            onChanged: busy
                ? null
                : (selected) => setState(() => mode = selected!),
          ),
          if (mode == GradeMode.points)
            SwitchListTile(
              title: const Text('Excluir exenciones del total de puntos'),
              value: exemptions,
              onChanged: busy
                  ? null
                  : (value) => setState(() => exemptions = value),
            ),
          if (mode == GradeMode.weights) ...[
            const SizedBox(height: 12),
            const Text(
              'Cada nota se convierte linealmente a partir del mínimo y máximo indicados.',
            ),
            TextField(
              controller: minimum,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'Mínimo de la escala',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: maximum,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'Máximo de la escala',
              ),
            ),
          ],
          if (mode == GradeMode.qualitative)
            TextField(
              controller: labels,
              enabled: !busy,
              maxLines: 5,
              minLines: 2,
              decoration: const InputDecoration(
                labelText: 'Etiquetas, una por línea',
              ),
            ),
          if (error case final message?)
            Semantics(liveRegion: true, child: Text(message)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : _save,
            child: const Text('Guardar versión'),
          ),
        ],
      ),
    ),
  );
}

class _GradeRecordScreen extends StatefulWidget {
  const _GradeRecordScreen({
    required this.enrollment,
    required this.version,
    required this.component,
    required this.repository,
    required this.editable,
  });
  final String enrollment;
  final GradeVersion version;
  final GradeComponent component;
  final GradeRepository repository;
  final bool editable;
  @override
  State<_GradeRecordScreen> createState() => _GradeRecordScreenState();
}

class _GradeRecordScreenState extends State<_GradeRecordScreen> {
  late final history = widget.repository.history(widget.component.id);
  late Future<List<GradeHistoryEntry>> recoveries = widget.repository
      .observations(widget.component.id);
  final value = TextEditingController();
  final note = TextEditingController();
  late GradeStatus status = widget.component.input.status;
  late String? label = widget.component.input.label;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    value.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.record(
        widget.enrollment,
        widget.version,
        widget.component,
        status,
        widget.version.mode == GradeMode.qualitative ? label : value.text,
        note.text,
      );
      if (mounted) Navigator.pop(context);
    } on AcademicInputException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo guardar la nota.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.component.name)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.editable) ...[
            DropdownButtonFormField<GradeStatus>(
              initialValue: status,
              decoration: const InputDecoration(labelText: 'Estado'),
              items: [
                for (final item in GradeStatus.values)
                  DropdownMenuItem(value: item, child: Text(item.label)),
              ],
              onChanged: busy
                  ? null
                  : (selected) => setState(() => status = selected!),
            ),
            const SizedBox(height: 12),
            if (status == GradeStatus.recorded &&
                widget.version.mode == GradeMode.qualitative)
              DropdownButtonFormField<String>(
                initialValue: label,
                decoration: const InputDecoration(labelText: 'Resultado'),
                items: [
                  for (final item in widget.version.labels)
                    DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: busy
                    ? null
                    : (selected) => setState(() => label = selected),
              )
            else if (status == GradeStatus.recorded)
              TextField(
                controller: value,
                enabled: !busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Valor registrado',
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              enabled: !busy,
              decoration: const InputDecoration(
                labelText: 'Nota o motivo (opcional)',
              ),
            ),
            if (error case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            FilledButton(
              onPressed: busy ? null : _save,
              child: const Text('Guardar registro'),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Recuperaciones informativas',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          FutureBuilder(
            future: recoveries,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('No se pudieron cargar las recuperaciones.');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              if (snapshot.requireData.isEmpty) {
                return const Text('Sin recuperaciones registradas.');
              }
              return Column(
                children: [
                  for (final item in snapshot.requireData)
                    ListTile(
                      title: Text(item.value!),
                      subtitle: Text(item.note!),
                    ),
                ],
              );
            },
          ),
          if (widget.editable)
            TextButton(
              onPressed: () async {
                await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => AcademicEditor(
                      title: 'Registrar recuperación informativa',
                      fields: const [
                        EditorField('result', 'Resultado observado'),
                        EditorField('note', 'Observación'),
                      ],
                      save: (values, _, _) => widget.repository.recordRecovery(
                        widget.enrollment,
                        widget.version,
                        widget.component.id,
                        values['result'] ?? '',
                        values['note'] ?? '',
                      ),
                    ),
                  ),
                );
                if (mounted) {
                  setState(() {
                    recoveries = widget.repository.observations(
                      widget.component.id,
                    );
                  });
                }
              },
              child: const Text('Añadir recuperación informativa'),
            ),
          const SizedBox(height: 16),
          Text('Historial', style: Theme.of(context).textTheme.titleLarge),
          FutureBuilder(
            future: history,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('No se pudo cargar el historial.');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              if (snapshot.requireData.isEmpty) {
                return const Text('Sin registros.');
              }
              return Column(
                children: [
                  for (final item in snapshot.requireData)
                    ListTile(
                      title: Text([item.status.label, ?item.value].join(' · ')),
                      subtitle: Text(
                        [
                          MaterialLocalizations.of(
                            context,
                          ).formatMediumDate(item.instant.toLocal()),
                          ?item.note,
                        ].join('\n'),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
