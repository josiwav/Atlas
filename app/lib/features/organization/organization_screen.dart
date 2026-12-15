import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;

import '../academic/academic.dart';
import '../academic/academic_repository.dart';
import '../academic/academic_screen.dart';
import '../library/library_repository.dart';
import '../library/library_screen.dart';
import 'activity.dart';
import 'calendar.dart';
import 'organization_repository.dart';
import 'reminders.dart';

class OrganizationScreen extends StatefulWidget {
  const OrganizationScreen({
    super.key,
    required this.academic,
    required this.repository,
    required this.library,
    required this.home,
    required this.onSearch,
  });
  final AcademicRepository academic;
  final OrganizationRepository repository;
  final LibraryRepository library;
  final bool home;
  final VoidCallback onSearch;

  @override
  State<OrganizationScreen> createState() => _OrganizationScreenState();
}

class _OrganizationScreenState extends State<OrganizationScreen> {
  late Future<AcademicSnapshot> _data = widget.academic.load();
  late DateTime _week = addCivilDays(
    DateTime.now(),
    1 - DateTime.now().weekday,
  );
  bool _activities = false;
  String _filter = 'Todas';

  Future<void> _show(Widget screen) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => screen));
    if (mounted) {
      setState(() {
        _data = widget.academic.load();
      });
    }
  }

  void _openActivity(Activity item, AcademicSnapshot data) => _show(
    ActivityDetails(
      id: item.id,
      data: data,
      repository: widget.repository,
      library: widget.library,
    ),
  );

  String _dueLabel(BuildContext context, Deadline? due) {
    if (due == null) return 'Sin fecha';
    final parsed = DateTime.parse(due.value);
    final date = due.civil
        ? parsed
        : tz.TZDateTime.from(parsed, tz.getLocation(due.zone));
    final label = MaterialLocalizations.of(context).formatMediumDate(date);
    return due.civil
        ? label
        : '$label · ${TimeOfDay.fromDateTime(date).format(context)}';
  }

  Widget _featuredActivity(
    BuildContext context,
    Activity item,
    AcademicSnapshot data,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final text = dark ? colors.onSurface : colors.onPrimary;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: dark ? colors.primaryContainer : colors.primary,
      child: InkWell(
        onTap: () => _openActivity(item, data),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.overdue(widget.repository.now())
                    ? 'Entrega vencida'
                    : 'Próxima entrega',
                style: theme.textTheme.labelLarge?.copyWith(color: text),
              ),
              const SizedBox(height: 8),
              Text(
                item.title,
                style: theme.textTheme.headlineSmall?.copyWith(color: text),
              ),
              const SizedBox(height: 4),
              Text(
                '${item.course} · ${_dueLabel(context, item.deadline)}',
                style: TextStyle(color: text),
              ),
              const SizedBox(height: 12),
              Text(
                'Abrir actividad',
                style: theme.textTheme.labelLarge?.copyWith(color: text),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _activityList(AcademicSnapshot data) {
    final period = data.activePeriod!;
    return [
      if (!widget.home)
        Wrap(
          spacing: 8,
          children: [
            for (final filter in [
              'Todas',
              'Abiertas',
              'Entregadas',
              'Sin fecha',
            ])
              ChoiceChip(
                label: Text(filter),
                selected: _filter == filter,
                onSelected: (_) => setState(() => _filter = filter),
              ),
          ],
        ),
      FutureBuilder(
        future: widget.repository.activities(period.id),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('No se pudieron cargar las actividades.');
          }
          if (!snapshot.hasData) return const LinearProgressIndicator();
          final items = snapshot.requireData;
          final visible = switch (widget.home ? 'Inicio' : _filter) {
            'Inicio' =>
              items
                  .where(
                    (item) =>
                        !item.canceled && item.delivery != Delivery.delivered,
                  )
                  .toList()
                ..sort((a, b) {
                  final first = a.deadline?.boundary;
                  final second = b.deadline?.boundary;
                  if (first == null) return second == null ? 0 : 1;
                  return second == null ? -1 : first.compareTo(second);
                }),
            'Abiertas' =>
              items
                  .where(
                    (item) =>
                        !item.canceled && item.delivery != Delivery.delivered,
                  )
                  .toList(),
            'Entregadas' =>
              items
                  .where((item) => item.delivery == Delivery.delivered)
                  .toList(),
            'Sin fecha' =>
              items.where((item) => item.deadline == null).toList(),
            _ => items,
          };
          final featured = widget.home
              ? visible.where((item) => item.deadline != null).firstOrNull
              : null;
          final others = visible.where((item) => item.id != featured?.id);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (visible.isEmpty)
                const ListTile(
                  title: Text('No hay actividades en esta vista.'),
                ),
              if (featured != null) _featuredActivity(context, featured, data),
              for (final item in others.take(widget.home ? 4 : visible.length))
                Card(
                  child: ListTile(
                    leading: Icon(
                      item.overdue(widget.repository.now())
                          ? Icons.warning_amber
                          : Icons.task_alt,
                    ),
                    title: Text(item.title),
                    subtitle: Text(
                      [
                        item.course,
                        if (item.canceled)
                          'Cancelada'
                        else
                          item.delivery?.label ?? item.state.label,
                        if (item.overdue(widget.repository.now())) 'Vencida',
                        _dueLabel(context, item.deadline),
                      ].join(' · '),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openActivity(item, data),
                  ),
                ),
            ],
          );
        },
      ),
      if (!period.archived && data.enrollments.isNotEmpty)
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Nueva actividad'),
          onPressed: () => _show(
            ActivityEditor(
              repository: widget.repository,
              enrollments: data.enrollments,
            ),
          ),
        ),
    ];
  }

  List<Widget> _events(AcademicSnapshot data) {
    final period = data.activePeriod!;
    final from = widget.home
        ? DateTime.now()
        : DateTime(_week.year, _week.month, _week.day);
    final to = widget.home
        ? from.add(const Duration(days: 7))
        : DateTime(_week.year, _week.month, _week.day + 7);
    return [
      if (!widget.home)
        Row(
          children: [
            IconButton(
              tooltip: 'Semana anterior',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(() => _week = addCivilDays(_week, -7)),
            ),
            Expanded(
              child: Text(
                'Semana del ${civilDate(_week)}',
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              tooltip: 'Semana siguiente',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => setState(() => _week = addCivilDays(_week, 7)),
            ),
          ],
        ),
      FutureBuilder(
        future: widget.repository.calendar(period.id, from, to),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('No se pudo cargar el calendario.');
          }
          if (!snapshot.hasData) return const LinearProgressIndicator();
          final items = snapshot.requireData;
          return Column(
            children: [
              if (items.isEmpty)
                const ListTile(title: Text('No hay eventos programados.')),
              for (final item in items.take(widget.home ? 3 : items.length))
                ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: Text(item.event.title),
                  subtitle: Text(
                    [
                      civilDate(item.start),
                      item.event.allDay
                          ? 'Todo el día'
                          : '${TimeOfDay.fromDateTime(item.start).format(context)} · ${item.event.zone}',
                      item.event.kind,
                      if (items.any(
                        (other) => item != other && overlaps(item, other),
                      ))
                        'Coincide con otro evento',
                    ].join(' · '),
                  ),
                  onTap: period.archived
                      ? null
                      : () => _show(
                          EventEditor(
                            repository: widget.repository,
                            periodId: period.id,
                            occurrence: item,
                          ),
                        ),
                ),
            ],
          );
        },
      ),
      if (!widget.home && !period.archived)
        OutlinedButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Nuevo evento'),
          onPressed: () => _show(
            EventEditor(repository: widget.repository, periodId: period.id),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.home ? 'ATLAS' : 'Agenda'),
      actions: [
        IconButton(
          onPressed: widget.onSearch,
          tooltip: 'Buscar',
          icon: const Icon(Icons.search),
        ),
        IconButton(
          tooltip: 'Bandeja de entrada',
          icon: const Icon(Icons.inbox_outlined),
          onPressed: () async {
            final data = await _data;
            if (mounted) {
              await _show(
                InboxScreen(
                  repository: widget.repository,
                  library: widget.library,
                  data: data,
                ),
              );
            }
          },
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() {
                  _data = widget.academic.load();
                }),
                child: const Text('Reintentar'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.requireData;
          final style = Theme.of(context).textTheme;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (widget.home) ...[
                    Text('Tu día académico', style: style.headlineLarge),
                    Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatFullDate(widget.repository.now()),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (data.activePeriod == null)
                    const ListTile(
                      title: Text(
                        'Selecciona un período en Materias para ver su agenda.',
                      ),
                    )
                  else ...[
                    Text(
                      '${data.activeProgram!.name} · ${data.activePeriod!.name}',
                    ),
                    const SizedBox(height: 16),
                    if (widget.home) ...[
                      ..._activityList(data),
                      const SizedBox(height: 24),
                      Text('Próximos eventos', style: style.titleLarge),
                      ..._events(data),
                    ] else ...[
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('Calendario'),
                            selected: !_activities,
                            onSelected: (_) =>
                                setState(() => _activities = false),
                          ),
                          ChoiceChip(
                            label: const Text('Actividades'),
                            selected: _activities,
                            onSelected: (_) =>
                                setState(() => _activities = true),
                          ),
                        ],
                      ),
                      if (_activities)
                        ..._activityList(data)
                      else
                        ..._events(data),
                    ],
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

Future<void> _editText(
  BuildContext context,
  String title,
  String label,
  Future<void> Function(String) save,
) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => AcademicEditor(
      title: title,
      fields: [EditorField('value', label)],
      save: (values, _, _) => save(values['value'] ?? ''),
    ),
  ),
);

Future<DateTime?> _pickDay(BuildContext context, DateTime? current) =>
    showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );

void _validateZone(String name) {
  try {
    tz.getLocation(name);
  } on tz.LocationNotFoundException {
    throw const AcademicInputException(
      'Introduce una zona horaria IANA válida.',
    );
  }
}

class ActivityEditor extends StatefulWidget {
  const ActivityEditor({
    super.key,
    required this.repository,
    required this.enrollments,
    this.activity,
    this.capture,
  });
  final OrganizationRepository repository;
  final List<Enrollment> enrollments;
  final Activity? activity;
  final InboxItem? capture;

  @override
  State<ActivityEditor> createState() => _ActivityEditorState();
}

class _ActivityEditorState extends State<ActivityEditor> {
  late final title = TextEditingController(text: widget.activity?.title);
  late final instructions = TextEditingController(
    text: widget.activity?.instructions ?? widget.capture?.text,
  );
  late final minutes = TextEditingController(
    text: widget.activity?.estimate?.toString(),
  );
  late final zone = TextEditingController(
    text: widget.activity?.deadline?.zone ?? tz.local.name,
  );
  late String? enrollment =
      widget.activity?.enrollmentId ??
      (widget.enrollments.length == 1 ? widget.enrollments.single.id : null);
  late String type = widget.activity?.type ?? 'Tarea';
  late int priority = widget.activity?.priority ?? 0;
  late DateTime? day = _initialDate();
  late TimeOfDay? time = widget.activity?.deadline?.civil == false
      ? TimeOfDay.fromDateTime(_initialDate()!)
      : null;
  bool busy = false;
  String? error;

  late final String draftKey = widget.activity != null
      ? 'activity:${widget.activity!.id}'
      : widget.capture != null
      ? 'inbox:${widget.capture!.id}'
      : 'new:${widget.enrollments.firstOrNull?.periodId}';
  late Future<Map<String, dynamic>?> savedDraft = widget.repository.draft(
    draftKey,
  );

  Map<String, Object?> _draftFields() => {
    'title': title.text,
    'instructions': instructions.text,
    'minutes': minutes.text,
    'zone': zone.text,
    'type': type,
    'priority': priority,
    'enrollment': enrollment,
    'day': day?.toIso8601String(),
    'hour': time?.hour,
    'minute': time?.minute,
  };

  void _recover(Map<String, dynamic> values) => setState(() {
    title.text = values['title'] as String;
    instructions.text = values['instructions'] as String;
    minutes.text = values['minutes'] as String;
    zone.text = values['zone'] as String;
    type = values['type'] as String;
    priority = values['priority'] as int;
    final owner = values['enrollment'] as String?;
    if (widget.enrollments.any((item) => item.id == owner)) enrollment = owner;
    day = DateTime.tryParse(values['day'] as String? ?? '');
    time = values['hour'] == null
        ? null
        : TimeOfDay(
            hour: values['hour'] as int,
            minute: values['minute'] as int,
          );
  });

  late final Map<String, Object?> _initialFields;

  @override
  void initState() {
    super.initState();
    _initialFields = _draftFields();
  }

  Future<void> _leave() async {
    if (busy) return;
    final changed = _draftFields().entries.any(
      (field) => field.value != _initialFields[field.key],
    );
    if (!changed) {
      Navigator.of(context).pop();
      return;
    }
    final action = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cambios sin guardar'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Seguir editando'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            child: const Text('Salir sin guardar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'draft'),
            child: const Text('Guardar borrador'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'discard') Navigator.of(context).pop();
    if (action == 'draft') await _saveDraft();
  }

  Future<void> _saveDraft() async {
    setState(() => busy = true);
    try {
      await widget.repository.saveDraft(draftKey, _draftFields());
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo guardar el borrador.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  DateTime? _initialDate() {
    final deadline = widget.activity?.deadline;
    if (deadline == null) return null;
    final parsed = DateTime.parse(deadline.value);
    return deadline.civil
        ? parsed
        : tz.TZDateTime.from(parsed, tz.getLocation(deadline.zone));
  }

  @override
  void dispose() {
    for (final input in [title, instructions, minutes, zone]) {
      input.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final owner = enrollment;
      if (owner == null) {
        throw const AcademicInputException('Selecciona una materia.');
      }
      final estimate = int.tryParse(minutes.text.trim());
      if (minutes.text.trim().isNotEmpty && estimate == null) {
        throw const AcademicInputException(
          'Escribe la duración en minutos enteros.',
        );
      }
      final selected = day;
      final hour = time;
      Deadline? deadline;
      if (selected != null) {
        final location = zone.text.trim();
        _validateZone(location);
        deadline = Deadline(
          value: hour == null
              ? civilDate(selected)
              : localMinute(
                  selected,
                  hour.hour * 60 + hour.minute,
                  location,
                ).toUtc().toIso8601String(),
          zone: location,
          civil: hour == null,
        );
      }
      await widget.repository.saveActivity(
        id: widget.activity?.id,
        enrollment: owner,
        title: title.text,
        instructions: instructions.text,
        deadline: deadline,
        type: type,
        priority: priority,
        estimate: estimate,
        inboxId: widget.capture?.id,
        draftKey: draftKey,
      );
      if (mounted) Navigator.pop(context);
    } on AcademicInputException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo guardar la actividad.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.activity == null ? 'Nueva actividad' : 'Editar actividad',
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              FutureBuilder(
                future: savedDraft,
                builder: (context, snapshot) {
                  final draft = snapshot.data;
                  if (draft == null) return const SizedBox.shrink();
                  return TextButton(
                    onPressed: busy ? null : () => _recover(draft),
                    child: const Text('Recuperar borrador'),
                  );
                },
              ),

              DropdownButtonFormField<String>(
                initialValue: enrollment,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Materia'),
                items: [
                  for (final item in widget.enrollments)
                    DropdownMenuItem(
                      value: item.id,
                      child: Text(
                        '${item.course.title} · ${item.attempt}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => enrollment = value),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: title,
                enabled: !busy,
                decoration: const InputDecoration(labelText: 'Título'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: instructions,
                enabled: !busy,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'Instrucciones'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: [
                  for (final item in ['Tarea', 'Evaluación', 'Estudio', 'Otro'])
                    DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => type = value!),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: priority,
                decoration: const InputDecoration(labelText: 'Prioridad'),
                items: [
                  for (final (index, label) in [
                    'Normal',
                    'Media',
                    'Alta',
                  ].indexed)
                    DropdownMenuItem(value: index, child: Text(label)),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => priority = value!),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: minutes,
                enabled: !busy,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Duración estimada (minutos)',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(
                  day == null ? 'Añadir fecha (opcional)' : civilDate(day!),
                ),
                onPressed: busy
                    ? null
                    : () async {
                        final picked = await _pickDay(context, day);
                        if (mounted && picked != null) {
                          setState(() => day = picked);
                        }
                      },
              ),
              if (day != null) ...[
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime:
                                time ?? const TimeOfDay(hour: 18, minute: 0),
                          );
                          if (mounted && picked != null) {
                            setState(() => time = picked);
                          }
                        },
                  child: Text(
                    time == null
                        ? 'Añadir hora (opcional)'
                        : time!.format(context),
                  ),
                ),
                if (time != null)
                  TextButton(
                    onPressed: busy ? null : () => setState(() => time = null),
                    child: const Text('Quitar hora'),
                  ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          day = null;
                          time = null;
                        }),
                  child: const Text('Quitar fecha'),
                ),
                TextField(
                  controller: zone,
                  enabled: !busy,
                  decoration: const InputDecoration(
                    labelText: 'Zona horaria IANA',
                    hintText: 'America/Managua',
                  ),
                ),
              ],
              if (error case final message?)
                Semantics(liveRegion: true, child: Text(message)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: busy ? null : _save,
                child: const Text('Guardar actividad'),
              ),
              TextButton(
                onPressed: busy ? null : _saveDraft,
                child: const Text('Guardar borrador'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ActivityDetails extends StatefulWidget {
  const ActivityDetails({
    super.key,
    required this.id,
    required this.data,
    required this.repository,
    required this.library,
  });
  final int id;
  final AcademicSnapshot data;
  final OrganizationRepository repository;
  final LibraryRepository library;

  @override
  State<ActivityDetails> createState() => _ActivityDetailsState();
}

class _ActivityDetailsState extends State<ActivityDetails> {
  late Future<(Activity, List<Subtask>, List<Submission>, ActivityReminder?)>
  _details = _load();
  bool busy = false;

  Future<(Activity, List<Subtask>, List<Submission>, ActivityReminder?)>
  _load() async => (
    await widget.repository.activity(widget.id),
    await widget.repository.subtasks(widget.id),
    await widget.repository.submissions(widget.id),
    await widget.repository.reminder(widget.id),
  );

  void _refresh() {
    if (mounted) {
      setState(() {
        _details = _load();
      });
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      _refresh();
    } on AcademicInputException catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar el cambio.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Actividad')),
    body: SafeArea(
      child: FutureBuilder(
        future: _details,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('No se pudo abrir esta actividad.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final (item, subtasks, submissions, reminder) = snapshot.requireData;
          final editable =
              !item.canceled &&
              widget.data.activePeriod?.archived == false &&
              !busy;
          final style = Theme.of(context).textTheme;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(item.course),
              Text(item.title, style: style.headlineLarge),
              const SizedBox(height: 12),
              if (item.instructions case final instructions?)
                Text(instructions),
              if (item.deadline case final deadline?)
                ListTile(
                  leading: const Icon(Icons.event),
                  title: Text(
                    deadline.civil
                        ? deadline.value
                        : MaterialLocalizations.of(
                            context,
                          ).formatMediumDate(deadline.boundary.toLocal()),
                  ),
                  subtitle: Text(
                    deadline.civil
                        ? deadline.zone
                        : '${TimeOfDay.fromDateTime(deadline.boundary.toLocal()).format(context)} · Hora local',
                  ),
                ),
              if (item.canceled) const Text('Actividad cancelada'),
              const SizedBox(height: 12),
              DropdownButtonFormField<WorkState>(
                initialValue: item.state,
                decoration: const InputDecoration(
                  labelText: 'Estado de trabajo',
                ),
                items: [
                  for (final state in WorkState.values)
                    DropdownMenuItem(value: state, child: Text(state.label)),
                ],
                onChanged: editable
                    ? (state) => _act(
                        () => widget.repository.updateWork(item.id, state!),
                      )
                    : null,
              ),
              const SizedBox(height: 20),
              Text('Subtareas', style: style.titleLarge),
              for (final task in subtasks)
                CheckboxListTile(
                  title: Text(task.title),
                  value: task.complete,
                  onChanged: editable
                      ? (value) => _act(
                          () => widget.repository.toggleSubtask(
                            item.id,
                            task.id,
                            value!,
                          ),
                        )
                      : null,
                ),
              if (editable)
                TextButton(
                  onPressed: () async {
                    await _editText(
                      context,
                      'Nueva subtarea',
                      'Descripción',
                      (value) => widget.repository.addSubtask(item.id, value),
                    );
                    _refresh();
                  },
                  child: const Text('Añadir subtarea'),
                ),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => LibraryLinksScreen(
                      repository: widget.library,
                      activity: item.id,
                      editable: editable,
                    ),
                  ),
                ),
                child: const Text('Documentos y PROOF'),
              ),

              if (item.deadline != null) ...[
                Text('Recordatorio', style: style.titleLarge),
                if (reminder != null)
                  ListTile(
                    title: Text(reminder.state.label),
                    subtitle: Text(
                      '${reminder.offset} minutos antes del vencimiento',
                    ),
                  ),
                if (editable && item.delivery != Delivery.delivered)
                  TextButton(
                    onPressed: () async {
                      await _editText(
                        context,
                        'Programar recordatorio',
                        'Minutos antes del vencimiento',
                        (text) {
                          final minutes = int.tryParse(text);
                          if (minutes == null) {
                            throw const AcademicInputException(
                              'Escribe los minutos como número entero.',
                            );
                          }
                          return widget.repository.planReminder(
                            item.id,
                            minutes,
                          );
                        },
                      );
                      _refresh();
                    },
                    child: const Text('Programar recordatorio'),
                  ),
                if (editable &&
                    reminder != null &&
                    reminder.state != ReminderState.canceled)
                  TextButton(
                    onPressed: () =>
                        _act(() => widget.repository.cancelReminder(item.id)),
                    child: const Text('Cancelar recordatorio'),
                  ),
              ],
              Text('Historial de entregas', style: style.titleLarge),
              if (submissions.isEmpty) const Text('Sin entregas registradas.'),
              for (final submission in submissions)
                ListTile(
                  title: Text(
                    '${submission.kind.label}${submission.late ? ' · Tardía' : ''}',
                  ),
                  subtitle: Text(
                    [
                      MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(submission.occurredAt.toLocal()),
                      ?submission.note,
                    ].join('\n'),
                  ),
                ),
              if (editable) ...[
                FilledButton(
                  onPressed: () async {
                    await _editText(
                      context,
                      'Registrar entrega local',
                      'Nota opcional',
                      (value) => widget.repository.logDelivery(
                        item.id,
                        Delivery.delivered,
                        widget.repository.now(),
                        value,
                      ),
                    );
                    _refresh();
                  },
                  child: const Text('Registrar entrega'),
                ),
                if (item.delivery == Delivery.delivered)
                  OutlinedButton(
                    onPressed: () async {
                      await _editText(
                        context,
                        'Registrar devolución',
                        'Nota opcional',
                        (value) => widget.repository.logDelivery(
                          item.id,
                          Delivery.returned,
                          widget.repository.now(),
                          value,
                        ),
                      );
                      _refresh();
                    },
                    child: const Text('Registrar devolución'),
                  ),
                TextButton(
                  onPressed: () async {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => ActivityEditor(
                          repository: widget.repository,
                          enrollments: widget.data.enrollments,
                          activity: item,
                        ),
                      ),
                    );
                    _refresh();
                  },
                  child: const Text('Editar actividad'),
                ),
                TextButton(
                  onPressed: () async {
                    final approved = await showDialog<bool>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('Cancelar actividad'),
                        content: const Text('El historial quedará disponible.'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Volver'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Cancelar actividad'),
                          ),
                        ],
                      ),
                    );
                    if (mounted && approved == true) {
                      await _act(
                        () => widget.repository.cancelActivity(item.id),
                      );
                    }
                  },
                  child: const Text('Cancelar actividad'),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class EventEditor extends StatefulWidget {
  const EventEditor({
    super.key,
    required this.repository,
    required this.periodId,
    this.occurrence,
  });
  final OrganizationRepository repository;
  final String periodId;
  final Occurrence? occurrence;

  @override
  State<EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<EventEditor> {
  final title = TextEditingController();
  late final zone = TextEditingController(
    text: widget.occurrence?.event.zone ?? tz.local.name,
  );
  final duration = TextEditingController(text: '60');
  late DateTime day = widget.occurrence?.start ?? DateTime.now();
  late TimeOfDay time = TimeOfDay.fromDateTime(
    widget.occurrence?.start ?? DateTime.now(),
  );
  late bool allDay = widget.occurrence?.event.allDay ?? false;
  DateTime? end;
  bool weekly = false;
  bool futureOccurrences = false;
  bool busy = false;
  String kind = 'Clase';
  String? error;

  late Future<EventReminder?> _reminder = _loadReminder();

  Future<EventReminder?> _loadReminder() async {
    final occurrence = widget.occurrence;
    return occurrence == null
        ? null
        : widget.repository.eventReminder(occurrence);
  }

  void _reloadReminder() {
    if (mounted) {
      setState(() {
        _reminder = _loadReminder();
      });
    }
  }

  Future<void> _cancelReminder(EventReminder reminder) async {
    try {
      await widget.repository.cancelEventReminder(reminder.id);
      _reloadReminder();
    } on AcademicInputException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    }
  }

  @override
  void dispose() {
    for (final input in [title, zone, duration]) {
      input.dispose();
    }
    super.dispose();
  }

  Future<void> _save({bool cancel = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final occurrence = widget.occurrence;
      final minute = allDay ? 0 : time.hour * 60 + time.minute;
      if (occurrence != null && futureOccurrences && !cancel) {
        await widget.repository.splitEvent(
          widget.periodId,
          occurrence,
          day,
          minute,
        );
      } else if (occurrence != null) {
        await widget.repository.overrideEvent(
          widget.periodId,
          occurrence,
          day: cancel ? null : day,
          minute: cancel ? null : minute,
        );
      } else {
        _validateZone(zone.text.trim());
        if (weekly && end == null) {
          throw const AcademicInputException(
            'Selecciona el final de la serie.',
          );
        }
        await widget.repository.addEvent(
          period: widget.periodId,
          title: title.text,
          kind: kind,
          day: day,
          start: minute,
          duration: allDay ? 1440 : int.tryParse(duration.text) ?? 0,
          allDay: allDay,
          zone: zone.text.trim(),
          until: weekly ? end : null,
        );
      }
      if (mounted) Navigator.pop(context);
    } on AcademicInputException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo guardar el evento.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final occurrence = widget.occurrence;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          occurrence == null ? 'Nuevo evento' : 'Editar esta ocurrencia',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (occurrence != null)
              Text(
                occurrence.event.title,
                style: Theme.of(context).textTheme.titleLarge,
              )
            else ...[
              TextField(
                controller: title,
                enabled: !busy,
                decoration: const InputDecoration(labelText: 'Título'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: [
                  for (final item in ['Clase', 'Examen', 'Estudio', 'Personal'])
                    DropdownMenuItem(value: item, child: Text(item)),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => kind = value!),
              ),
              SwitchListTile(
                title: const Text('Todo el día'),
                value: allDay,
                onChanged: busy
                    ? null
                    : (value) => setState(() => allDay = value),
              ),
            ],
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () async {
                      final selected = await _pickDay(context, day);
                      if (mounted && selected != null) {
                        setState(() => day = selected);
                      }
                    },
              child: Text(civilDate(day)),
            ),
            if (!allDay)
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () async {
                        final selected = await showTimePicker(
                          context: context,
                          initialTime: time,
                        );
                        if (mounted && selected != null) {
                          setState(() => time = selected);
                        }
                      },
                child: Text(time.format(context)),
              ),
            if (occurrence == null) ...[
              if (!allDay)
                TextField(
                  controller: duration,
                  enabled: !busy,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Duración en minutos',
                  ),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: zone,
                enabled: !busy,
                decoration: const InputDecoration(
                  labelText: 'Zona horaria IANA',
                ),
              ),
              SwitchListTile(
                title: const Text('Repetir semanalmente'),
                value: weekly,
                onChanged: busy
                    ? null
                    : (value) => setState(() => weekly = value),
              ),
              if (weekly)
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final selected = await _pickDay(context, end ?? day);
                          if (mounted && selected != null) {
                            setState(() => end = selected);
                          }
                        },
                  child: Text(
                    end == null ? 'Fin de la serie' : civilDate(end!),
                  ),
                ),
            ],

            if (occurrence?.event.until != null)
              SwitchListTile(
                title: const Text('Aplicar desde esta ocurrencia'),
                value: futureOccurrences,
                onChanged: busy
                    ? null
                    : (value) => setState(() => futureOccurrences = value),
              ),
            if (occurrence != null) ...[
              const SizedBox(height: 12),
              FutureBuilder(
                future: _reminder,
                builder: (context, snapshot) {
                  final reminder = snapshot.data;
                  if (reminder == null) return const SizedBox.shrink();
                  return ListTile(
                    title: Text(reminder.state.label),
                    subtitle: Text(
                      '${reminder.offset} minutos antes del evento',
                    ),
                    trailing: reminder.state == ReminderState.canceled
                        ? null
                        : IconButton(
                            tooltip: 'Cancelar recordatorio',
                            onPressed: busy
                                ? null
                                : () => _cancelReminder(reminder),
                            icon: const Icon(Icons.notifications_off_outlined),
                          ),
                  );
                },
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        await _editText(
                          context,
                          'Recordatorio del evento',
                          'Minutos antes del evento',
                          (value) {
                            final minutes = int.tryParse(value);
                            if (minutes == null) {
                              throw const AcademicInputException(
                                'Escribe los minutos como número entero.',
                              );
                            }
                            return widget.repository.planEventReminder(
                              widget.periodId,
                              occurrence,
                              minutes,
                            );
                          },
                        );
                        _reloadReminder();
                      },
                child: const Text('Programar recordatorio del evento'),
              ),
            ],
            if (error case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : () => _save(),
              child: const Text('Guardar evento'),
            ),
            if (occurrence != null)
              TextButton(
                onPressed: busy ? null : () => _save(cancel: true),
                child: const Text('Cancelar esta ocurrencia'),
              ),
          ],
        ),
      ),
    );
  }
}

class InboxScreen extends StatefulWidget {
  const InboxScreen({
    super.key,
    required this.repository,
    required this.library,
    required this.data,
  });
  final OrganizationRepository repository;
  final LibraryRepository library;
  final AcademicSnapshot data;

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  late Future<List<InboxItem>> _items = widget.repository.inbox();

  void _refresh() {
    if (mounted) {
      setState(() {
        _items = widget.repository.inbox();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bandeja')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Capturar texto'),
            onPressed: () async {
              await _editText(
                context,
                'Captura rápida',
                'Texto',
                widget.repository.capture,
              );
              _refresh();
            },
          ),

          OutlinedButton.icon(
            icon: const Icon(Icons.attach_file),
            label: const Text('Capturar documento de Biblioteca'),
            onPressed: () async {
              try {
                final documents = await widget.library.documents();
                if (!context.mounted) return;
                final selected = await showDialog<LibraryDocument>(
                  context: context,
                  builder: (_) => SimpleDialog(
                    title: const Text('Seleccionar documento'),
                    children: [
                      if (documents.isEmpty)
                        const ListTile(
                          title: Text(
                            'Importa un archivo en Biblioteca primero.',
                          ),
                        ),
                      for (final document in documents)
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(context, document),
                          child: Text(document.title),
                        ),
                    ],
                  ),
                );
                if (selected != null) {
                  await widget.repository.captureDocument(
                    selected.latest.id,
                    selected.title,
                  );
                  _refresh();
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('No se pudo capturar el documento.'),
                    ),
                  );
                }
              }
            },
          ),
          const SizedBox(height: 16),
          FutureBuilder(
            future: _items,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('No se pudo abrir la bandeja.');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              if (snapshot.requireData.isEmpty) {
                return const Text('Todavía no hay capturas.');
              }
              return Column(
                children: [
                  for (final item in snapshot.requireData)
                    Card(
                      child: ListTile(
                        title: Text(item.text),
                        subtitle: Text(
                          item.archived
                              ? 'Archivada'
                              : item.classified
                              ? 'Clasificada'
                              : 'Sin clasificar',
                        ),
                        trailing: item.archived
                            ? null
                            : PopupMenuButton<String>(
                                tooltip: 'Acciones de la captura',
                                itemBuilder: (_) => [
                                  if (!item.classified &&
                                      widget.data.enrollments.isNotEmpty &&
                                      widget.data.activePeriod?.archived ==
                                          false)
                                    const PopupMenuItem(
                                      value: 'classify',
                                      child: Text('Convertir en actividad'),
                                    ),
                                  const PopupMenuItem(
                                    value: 'archive',
                                    child: Text('Archivar'),
                                  ),
                                ],
                                onSelected: (action) async {
                                  try {
                                    if (action == 'archive') {
                                      await widget.repository.archiveCapture(
                                        item.id,
                                      );
                                    } else {
                                      await Navigator.of(context).push<void>(
                                        MaterialPageRoute(
                                          builder: (_) => ActivityEditor(
                                            repository: widget.repository,
                                            enrollments:
                                                widget.data.enrollments,
                                            capture: item,
                                          ),
                                        ),
                                      );
                                    }
                                    _refresh();
                                  } catch (_) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'No se pudo actualizar la captura.',
                                          ),
                                        ),
                                      );
                                    }
                                  }
                                },
                              ),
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
