import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../academic/academic.dart';
import '../academic/academic_screen.dart';
import 'continuity_repository.dart';

class DataScreen extends StatefulWidget {
  const DataScreen({
    super.key,
    required this.repository,
    required this.onRestored,
  });
  final ContinuityRepository repository;
  final VoidCallback onRestored;

  @override
  State<DataScreen> createState() => _DataScreenState();
}

class _DataScreenState extends State<DataScreen> {
  bool busy = false;
  String? message;

  Future<void> _run(Future<String?> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = await action();
      if (mounted) setState(() => message = result);
    } on FormatException catch (failure) {
      if (mounted) setState(() => message = failure.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'No se completó la operación. Revisa el archivo y el espacio disponible.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> _export() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Crear copia personal'),
        content: const Text(
          'El ZIP contiene tus datos y documentos sin cifrar. Guárdalo en un lugar privado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Elegir destino'),
          ),
        ],
      ),
    );
    if (accepted != true) return null;
    final copy = await widget.repository.export();
    try {
      final chosen = FilePicker.supportsSaveFileFromStream
          ? await FilePicker.saveFileFromStream(
              fileName: copy.file.uri.pathSegments.last,
              data: copy.file.openRead().map(
                (chunk) =>
                    chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
              ),
              mimeType: 'application/zip',
            )
          : await FilePicker.saveFile(
              fileName: copy.file.uri.pathSegments.last,
              bytes: await copy.file.readAsBytes(),
              mimeType: 'application/zip',
            );
      return chosen == null ? null : 'Copia verificada y guardada.';
    } finally {
      await copy.dispose();
    }
  }

  Future<String?> _restore() async {
    final selected = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (selected == null) return null;
    final preview = await widget.repository.inspect(selected.xFile.openRead());
    try {
      if (!mounted) return null;
      final accepted = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Restaurar y reemplazar datos'),
          content: SingleChildScrollView(
            child: Text(
              [
                'Copia del ${civilDate(preview.createdAt.toLocal())}',
                '${preview.count('programs')} programas · ${preview.count('periods')} períodos',
                '${preview.count('enrollments')} inscripciones · ${preview.count('documents')} documentos',
                'Se reemplazarán los datos de esta instalación. Se conservará una copia privada de lo anterior.',
              ].join('\n\n'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reemplazar datos'),
            ),
          ],
        ),
      );
      if (accepted != true) return null;
      await widget.repository.restore(
        preview,
        onPhase: (_) {
          if (mounted) {
            setState(() => message = 'Aplicando los registros en SQLite…');
          }
        },
      );
      widget.onRestored();
      return 'Datos restaurados. La copia anterior está disponible en Datos.';
    } finally {
      await preview.dispose();
    }
  }

  Future<String?> _csv() async {
    final bytes = await widget.repository.exportCoursesCsv();
    final selected = await FilePicker.saveFile(
      fileName: 'atlas-trayectoria.csv',
      bytes: bytes,
      mimeType: 'text/csv',
    );
    return selected == null ? null : 'Trayectoria exportada.';
  }

  Future<String?> _previous() async {
    final previous = await widget.repository.previousBackup();
    if (previous == null) return 'No hay una copia anterior disponible.';
    final name = 'atlas-estado-anterior.atlas.zip';
    final saved = FilePicker.supportsSaveFileFromStream
        ? await FilePicker.saveFileFromStream(
            fileName: name,
            mimeType: 'application/zip',
            data: previous.openRead().map(
              (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
            ),
          )
        : await FilePicker.saveFile(
            fileName: name,
            bytes: await previous.readAsBytes(),
            mimeType: 'application/zip',
          );
    return saved == null ? null : 'Copia anterior guardada.';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Datos')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Copias de seguridad',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : () => _run(_export),
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Guardar copia ZIP'),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _run(_restore),
            icon: const Icon(Icons.restore),
            label: const Text('Restaurar desde ZIP'),
          ),
          OutlinedButton(
            onPressed: busy ? null : () => _run(_previous),
            child: const Text('Guardar copia anterior'),
          ),
          const SizedBox(height: 24),
          Text('Trayectoria', style: Theme.of(context).textTheme.titleLarge),
          OutlinedButton(
            onPressed: busy ? null : () => _run(_csv),
            child: const Text('Exportar CSV'),
          ),
          if (busy)
            const LinearProgressIndicator(semanticsLabel: 'Procesando datos'),
          if (message case final result?)
            Semantics(liveRegion: true, child: Text(result)),
        ],
      ),
    ),
  );
}

class PeriodClosureScreen extends StatelessWidget {
  const PeriodClosureScreen({
    super.key,
    required this.period,
    required this.repository,
  });
  final Period period;
  final ContinuityRepository repository;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: repository.closingCounts(period.id),
    builder: (context, snapshot) {
      if (!snapshot.hasData) {
        return Scaffold(
          appBar: AppBar(title: Text(period.name)),
          body: Center(
            child: snapshot.hasError
                ? const Text('No se pudo comprobar el período.')
                : const CircularProgressIndicator(),
          ),
        );
      }
      final (courses, work, grades, files) = snapshot.requireData;
      return AcademicEditor(
        title: period.archived ? 'Reabrir período' : 'Archivar período',
        fields: [
          EditorField(
            'reason',
            'Motivo · $courses materias, $work actividades abiertas, $grades evaluaciones pendientes, $files vínculos a archivos',
          ),
        ],
        save: (values, _, _) async {
          final confirm = await showDialog<bool>(
            context: context,
            builder: (_) => AlertDialog(
              title: Text(
                period.archived
                    ? 'Reabrir ${period.name}'
                    : 'Archivar ${period.name}',
              ),
              content: Text(
                period.archived
                    ? 'Podrás editar el período y sus registros de nuevo.'
                    : 'El período quedará en el historial en modo lectura. Las evaluaciones pendientes conservarán su estado.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Confirmar'),
                ),
              ],
            ),
          );
          if (confirm != true) {
            throw const AcademicInputException(
              'Se conservó el estado del período.',
            );
          }
          await repository.updatePeriodArchive(
            period,
            !period.archived,
            values['reason'] ?? '',
          );
        },
      );
    },
  );
}
