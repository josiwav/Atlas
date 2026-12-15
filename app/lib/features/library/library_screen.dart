import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../academic/academic.dart';
import '../academic/academic_screen.dart';
import 'library_repository.dart';

Future<void> _import(
  LibraryRepository repository, {
  int? document,
  bool photo = false,
}) async {
  final file = await FilePicker.pickFile(
    type: photo ? FileType.image : FileType.any,
  );
  if (file == null) return;
  await repository.importFile(
    originalName: file.name,
    contents: file.xFile.openRead(),
    mime: file.xFile.mimeType,
    document: document,
  );
}

Future<void> _openVersion(
  LibraryRepository repository,
  LibraryVersion version,
) async {
  final file = await repository.blobs.verified(version.digest, version.bytes);
  final cache = await getTemporaryDirectory();
  final copies = Directory(p.join(cache.path, 'atlas-open'));
  await copies.create(recursive: true);
  await for (final entry in copies.list(followLinks: false)) {
    if (entry is Directory &&
        DateTime.now().difference((await entry.stat()).modified).inHours >=
            24) {
      try {
        await entry.delete(recursive: true);
      } on FileSystemException {
        // The platform may still be serving an older viewer session.
      }
    }
  }
  final stage = await copies.createTemp('viewer-');
  final copy = await file.copy(
    p.join(stage.path, validatedDocumentName(version.name)),
  );
  final result = await OpenFilex.open(copy.path, type: version.mime);
  if (result.type != ResultType.done) {
    await stage.delete(recursive: true);
    throw const AcademicInputException(
      'No hay un visor disponible para este archivo.',
    );
  }
}

Future<void> _export(
  LibraryRepository repository,
  LibraryVersion version,
) async {
  final file = await repository.blobs.verified(version.digest, version.bytes);
  final mime = version.mime ?? 'application/octet-stream';
  if (FilePicker.supportsSaveFileFromStream) {
    await FilePicker.saveFileFromStream(
      fileName: validatedDocumentName(version.name),
      data: file.openRead().map(
        (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
      ),
      mimeType: mime,
    );
  } else {
    await FilePicker.saveFile(
      fileName: validatedDocumentName(version.name),
      bytes: await file.readAsBytes(),
      mimeType: mime,
    );
  }
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.repository,
    required this.onSearch,
  });
  final LibraryRepository repository;
  final VoidCallback onSearch;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool trash = false;
  bool busy = false;
  String query = '';
  late Future<List<LibraryDocument>> documents = _load();

  Future<List<LibraryDocument>> _load() =>
      widget.repository.documents(trashed: trash, query: query);

  void _refresh() {
    if (mounted) {
      setState(() {
        documents = _load();
      });
    }
  }

  Future<void> _action(Future<void> Function() action) async {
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
          const SnackBar(
            content: Text('No se pudo completar la operación con el archivo.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Biblioteca'),
      actions: [
        IconButton(
          onPressed: widget.onSearch,
          tooltip: 'Buscar',
          icon: const Icon(Icons.search),
        ),
        IconButton(
          tooltip: trash ? 'Mostrar biblioteca' : 'Ver papelera',
          icon: Icon(trash ? Icons.folder_outlined : Icons.delete_outline),
          onPressed: busy
              ? null
              : () {
                  trash = !trash;
                  _refresh();
                },
        ),
      ],
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (trash)
                Text(
                  'Papelera',
                  style: Theme.of(context).textTheme.headlineLarge,
                )
              else
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Importar archivo'),
                      onPressed: busy
                          ? null
                          : () => _action(() => _import(widget.repository)),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.photo_outlined),
                      label: const Text('Importar foto'),
                      onPressed: busy
                          ? null
                          : () => _action(
                              () => _import(widget.repository, photo: true),
                            ),
                    ),
                  ],
                ),
              const SizedBox(height: 16),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Buscar por nombre o etiqueta',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) {
                  query = value;
                  _refresh();
                },
              ),
              const SizedBox(height: 16),
              if (busy)
                const LinearProgressIndicator(
                  semanticsLabel: 'Procesando archivo',
                ),
              FutureBuilder(
                future: documents,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text('No se pudo cargar la biblioteca.');
                  }
                  if (!snapshot.hasData) return const LinearProgressIndicator();
                  if (snapshot.requireData.isEmpty) {
                    return Text(
                      query.isEmpty
                          ? 'No hay documentos en esta vista.'
                          : 'Sin coincidencias.',
                    );
                  }
                  return Column(
                    children: [
                      for (final document in snapshot.requireData)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.description_outlined),
                            title: Text(document.title),
                            subtitle: Text(
                              [
                                'Versión ${document.latest.revision}',
                                '${document.latest.bytes} bytes',
                                if (document.tags.isNotEmpty) document.tags,
                              ].join(' · '),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: busy
                                ? null
                                : () => _action(() async {
                                    await Navigator.of(context).push<void>(
                                      MaterialPageRoute(
                                        builder: (_) => DocumentScreen(
                                          repository: widget.repository,
                                          document: document,
                                        ),
                                      ),
                                    );
                                  }),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class DocumentScreen extends StatefulWidget {
  const DocumentScreen({
    super.key,
    required this.repository,
    required this.document,
  });
  final LibraryRepository repository;
  final LibraryDocument document;

  @override
  State<DocumentScreen> createState() => _DocumentScreenState();
}

class _DocumentScreenState extends State<DocumentScreen> {
  late Future<List<LibraryVersion>> _versions = widget.repository.versions(
    widget.document.id,
  );
  bool busy = false;

  Future<void> _run(
    Future<void> Function() action, {
    bool close = false,
  }) async {
    setState(() => busy = true);
    try {
      await action();
      if (mounted && close) Navigator.pop(context);
      if (mounted && !close) {
        setState(() {
          _versions = widget.repository.versions(widget.document.id);
        });
      }
    } on AcademicInputException catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo completar la operación.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.document.title)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Versiones', style: Theme.of(context).textTheme.titleLarge),
          FutureBuilder(
            future: _versions,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('No se pudieron cargar las versiones.');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              return Column(
                children: [
                  for (final version in snapshot.requireData)
                    ListTile(
                      title: Text(version.name),
                      subtitle: Text(
                        'Versión ${version.revision} · ${version.bytes} bytes',
                      ),
                      leading: const Icon(Icons.description_outlined),
                      onTap: busy
                          ? null
                          : () => _run(
                              () => _openVersion(widget.repository, version),
                            ),
                      trailing: IconButton(
                        tooltip: 'Exportar versión',
                        icon: const Icon(Icons.ios_share),
                        onPressed: busy
                            ? null
                            : () => _run(
                                () => _export(widget.repository, version),
                              ),
                      ),
                    ),
                ],
              );
            },
          ),
          if (!widget.document.trashed) ...[
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => _run(
                      () => _import(
                        widget.repository,
                        document: widget.document.id,
                      ),
                    ),
              child: const Text('Importar nueva versión'),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      final changed = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => AcademicEditor(
                            title: 'Editar documento',
                            fields: [
                              EditorField(
                                'title',
                                'Título',
                                initial: widget.document.title,
                              ),
                              EditorField(
                                'tags',
                                'Etiquetas',
                                initial: widget.document.tags,
                              ),
                            ],
                            save: (values, _, _) =>
                                widget.repository.editDocument(
                                  widget.document.id,
                                  values['title'] ?? '',
                                  values['tags'] ?? '',
                                ),
                          ),
                        ),
                      );
                      if (context.mounted && changed == true) {
                        Navigator.pop(context);
                      }
                    },
              child: const Text('Editar título y etiquetas'),
            ),
          ],
          TextButton(
            onPressed: busy
                ? null
                : () => _run(
                    () => widget.repository.trash(
                      widget.document.id,
                      !widget.document.trashed,
                    ),
                    close: true,
                  ),
            child: Text(
              widget.document.trashed
                  ? 'Restaurar documento'
                  : 'Mover a la papelera',
            ),
          ),
        ],
      ),
    ),
  );
}

class LibraryLinksScreen extends StatefulWidget {
  const LibraryLinksScreen({
    super.key,
    required this.repository,
    required this.editable,
    this.activity,
    this.enrollment,
  });
  final LibraryRepository repository;
  final bool editable;
  final int? activity;
  final String? enrollment;

  @override
  State<LibraryLinksScreen> createState() => _LibraryLinksScreenState();
}

class _LibraryLinksScreenState extends State<LibraryLinksScreen> {
  late Future<List<LibraryVersion>> versions = widget.repository.linked(
    activity: widget.activity,
    enrollment: widget.enrollment,
  );
  bool busy = false;

  Future<void> _operation(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
      if (mounted) {
        setState(() {
          versions = widget.repository.linked(
            activity: widget.activity,
            enrollment: widget.enrollment,
          );
        });
      }
    } on AcademicInputException catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo completar la operación.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _add() => _operation(() async {
    final documents = await widget.repository.documents();
    if (!mounted) return;
    final result = await showDialog<int>(
      context: context,
      builder: (_) => SimpleDialog(
        title: const Text('Vincular desde Biblioteca'),
        children: [
          if (documents.isEmpty)
            const ListTile(
              title: Text('Importa un archivo en Biblioteca primero.'),
            ),
          for (final document in documents)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, document.latest.id),
              child: Text(document.title),
            ),
        ],
      ),
    );
    if (result != null) {
      await widget.repository.link(
        result,
        activity: widget.activity,
        enrollment: widget.enrollment,
      );
    }
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Documentos vinculados')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.editable)
            FilledButton.icon(
              onPressed: busy ? null : _add,
              icon: const Icon(Icons.link),
              label: const Text('Vincular documento'),
            ),
          FutureBuilder(
            future: versions,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('No se pudieron cargar los documentos.');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              if (snapshot.requireData.isEmpty) {
                return const ListTile(
                  title: Text('Sin documentos vinculados.'),
                );
              }
              return Column(
                children: [
                  for (final item in snapshot.requireData)
                    ListTile(
                      title: Text(item.name),
                      subtitle: Text('Versión ${item.revision}'),
                      onTap: busy
                          ? null
                          : () => _operation(
                              () => _openVersion(widget.repository, item),
                            ),
                      trailing: !widget.editable
                          ? null
                          : IconButton(
                              tooltip: 'Desvincular documento',
                              icon: const Icon(Icons.link_off),
                              onPressed: busy
                                  ? null
                                  : () => _operation(
                                      () => widget.repository.link(
                                        item.id,
                                        activity: widget.activity,
                                        enrollment: widget.enrollment,
                                        remove: true,
                                      ),
                                    ),
                            ),
                    ),
                ],
              );
            },
          ),
          if (widget.activity case final id?)
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => ProofScreen(
                          repository: widget.repository,
                          activity: id,
                          editable: widget.editable,
                        ),
                      ),
                    ),
              child: const Text('Abrir PROOF'),
            ),
        ],
      ),
    ),
  );
}

class ProofScreen extends StatefulWidget {
  const ProofScreen({
    super.key,
    required this.repository,
    required this.activity,
    required this.editable,
  });
  final LibraryRepository repository;
  final int activity;
  final bool editable;

  @override
  State<ProofScreen> createState() => _ProofScreenState();
}

class _ProofScreenState extends State<ProofScreen> {
  late Future<List<ProofRequirement>> requirements = widget.repository
      .requirements(widget.activity);

  Future<void> _edit([ProofRequirement? requirement]) async {
    try {
      final sources = await widget.repository.linked(activity: widget.activity);
      if (requirement != null &&
          !sources.any((source) => source.id == requirement.source)) {
        sources.add(await widget.repository.version(requirement.source));
      }
      if (!mounted) return;
      if (sources.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Vincula una fuente a la actividad para añadir requisitos.',
            ),
          ),
        );
        return;
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _ProofEditor(
            repository: widget.repository,
            sources: sources,
            activity: widget.activity,
            previous: requirement,
          ),
        ),
      );
      if (mounted) {
        setState(() {
          requirements = widget.repository.requirements(widget.activity);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudieron abrir las fuentes.')),
        );
      }
    }
  }

  Future<void> _source(int id) async {
    try {
      await _openVersion(
        widget.repository,
        await widget.repository.version(id),
      );
    } on AcademicInputException catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir la fuente.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('PROOF')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Revisa cada requisito con su fuente y evidencia. El checklist no acredita cumplimiento oficial.',
          ),
          const SizedBox(height: 16),
          if (widget.editable)
            FilledButton(
              onPressed: _edit,
              child: const Text('Añadir requisito'),
            ),
          FutureBuilder(
            future: requirements,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('No se pudo cargar el checklist.');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final items = snapshot.requireData;
              if (items.isEmpty) {
                return const ListTile(
                  title: Text('Todavía no hay requisitos.'),
                );
              }
              final required = items.where(
                (item) => item.obligation == Obligation.required,
              );
              final checked = required.where((item) => item.checked).length;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Obligatorios marcados · $checked / ${required.length}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (final item in items)
                    ListTile(
                      leading: Icon(
                        item.checked
                            ? Icons.check_circle_outline
                            : Icons.radio_button_unchecked,
                      ),
                      title: Text(item.text),
                      subtitle: Text(
                        [
                          item.obligation.label,
                          item.confirmed ? 'Confirmado' : 'Por confirmar',
                          ?item.locator,
                          ?item.evidence,
                        ].join(' · '),
                      ),
                      onTap: widget.editable ? () => _edit(item) : null,
                      trailing: IconButton(
                        tooltip: 'Abrir fuente',
                        icon: const Icon(Icons.description_outlined),
                        onPressed: () => _source(item.source),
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

class _ProofEditor extends StatefulWidget {
  const _ProofEditor({
    required this.repository,
    required this.sources,
    required this.activity,
    this.previous,
  });
  final LibraryRepository repository;
  final List<LibraryVersion> sources;
  final int activity;
  final ProofRequirement? previous;

  @override
  State<_ProofEditor> createState() => _ProofEditorState();
}

class _ProofEditorState extends State<_ProofEditor> {
  late final text = TextEditingController(text: widget.previous?.text);
  late final locator = TextEditingController(text: widget.previous?.locator);
  late final evidence = TextEditingController(text: widget.previous?.evidence);
  late int source = widget.previous?.source ?? widget.sources.first.id;
  late Obligation obligation =
      widget.previous?.obligation ?? Obligation.required;
  late bool confirmed = widget.previous?.confirmed ?? false;
  late bool checked = widget.previous?.checked ?? false;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    for (final input in [text, locator, evidence]) {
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
      await widget.repository.saveRequirement(
        id: widget.previous?.id,
        activity: widget.activity,
        source: source,
        locator: locator.text,
        text: text.text,
        obligation: obligation,
        confirmed: confirmed,
        checked: checked,
        evidence: evidence.text,
      );
      if (mounted) Navigator.pop(context);
    } on AcademicInputException catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo guardar el requisito.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Requisito')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          DropdownButtonFormField<int>(
            initialValue: source,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Versión de la fuente',
            ),
            items: [
              for (final item in widget.sources)
                DropdownMenuItem(
                  value: item.id,
                  child: Text(
                    '${item.name} · v${item.revision}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: busy ? null : (value) => setState(() => source = value!),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: text,
            enabled: !busy,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Requisito'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: locator,
            enabled: !busy,
            decoration: const InputDecoration(
              labelText: 'Página o sección (opcional)',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<Obligation>(
            initialValue: obligation,
            decoration: const InputDecoration(labelText: 'Obligación'),
            items: [
              for (final item in Obligation.values)
                DropdownMenuItem(value: item, child: Text(item.label)),
            ],
            onChanged: busy
                ? null
                : (value) => setState(() => obligation = value!),
          ),
          SwitchListTile(
            title: const Text('Interpretación confirmada'),
            value: confirmed,
            onChanged: busy
                ? null
                : (value) => setState(() {
                    confirmed = value;
                    if (!value) checked = false;
                  }),
          ),
          TextField(
            controller: evidence,
            enabled: !busy,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Evidencia'),
          ),
          CheckboxListTile(
            title: const Text('Marcar como revisado'),
            value: checked,
            onChanged: busy || !confirmed
                ? null
                : (value) => setState(() => checked = value!),
          ),
          if (error case final message?)
            Semantics(liveRegion: true, child: Text(message)),
          FilledButton(
            onPressed: busy ? null : _save,
            child: const Text('Guardar requisito'),
          ),
        ],
      ),
    ),
  );
}
