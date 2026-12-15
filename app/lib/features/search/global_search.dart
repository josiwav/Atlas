import 'package:drift/drift.dart' show Variable;
import 'package:flutter/material.dart';

import '../../core/storage/atlas_database.dart';

enum SearchKind {
  course('Materia', Icons.school_outlined),
  activity('Actividad', Icons.task_alt),
  document('Documento', Icons.description_outlined);

  const SearchKind(this.label, this.icon);
  final String label;
  final IconData icon;
}

class SearchHit {
  const SearchHit(this.kind, this.id, this.title, this.context, this.period);
  final SearchKind kind;
  final String id;
  final String title;
  final String context;
  final String? period;
}

class GlobalSearchRepository {
  const GlobalSearchRepository(this._db);
  final AtlasDatabase _db;

  String _fold(String column) {
    const replacements = ['Áá', 'Éé', 'Íí', 'Óó', 'Úú', 'Üü', 'Ññ'];
    for (final pair in replacements) {
      column = "replace($column, '${pair[0]}', '${pair[1]}')";
    }
    return 'lower($column)';
  }

  Future<List<SearchHit>> find(String input, {SearchKind? kind}) async {
    final query = input.trim().toLowerCase();
    if (query.isEmpty) return [];
    final results = await _db
        .customSelect(
          '''
      WITH entries AS (
        SELECT 'course' AS kind, e.id, c.title, p.id AS period,
          p.name || ' · ' || g.name AS context,
          c.title || ' ' || COALESCE(c.code, '') || ' ' || COALESCE(e.teacher, '') AS searchable
        FROM enrollments e JOIN courses c ON c.id = e.course_id
        JOIN periods p ON p.id = e.period_id JOIN programs g ON g.id = p.program_id
        UNION ALL
        SELECT 'activity', CAST(a.id AS TEXT), a.title, p.id,
          c.title || ' · ' || p.name, a.title || ' ' || COALESCE(a.instructions, '')
        FROM activities a JOIN enrollments e ON e.id = a.enrollment_id
        JOIN courses c ON c.id = e.course_id JOIN periods p ON p.id = e.period_id
        UNION ALL
        SELECT 'document', CAST(d.id AS TEXT), d.title, NULL,
          d.tags, d.title || ' ' || d.tags || ' ' || (
            SELECT group_concat(v.original_name, ' ') FROM file_versions v WHERE v.document_id = d.id
          )
        FROM documents d WHERE d.trashed_at IS NULL
      )
      SELECT * FROM entries WHERE (? IS NULL OR kind = ?) AND instr(${_fold('searchable')}, ?) > 0
      ORDER BY CASE WHEN instr(${_fold('title')}, ?) = 1 THEN 0 ELSE 1 END, title, id
      LIMIT 80
    ''',
          variables: [
            Variable(kind?.name),
            Variable(kind?.name),
            Variable(query),
            Variable(query),
          ],
        )
        .get();
    return results
        .map(
          (row) => SearchHit(
            SearchKind.values.byName(row.read<String>('kind')),
            row.read<String>('id'),
            row.read<String>('title'),
            row.read<String>('context'),
            row.readNullable<String>('period'),
          ),
        )
        .toList();
  }
}

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({
    super.key,
    required this.repository,
    required this.open,
  });
  final GlobalSearchRepository repository;
  final Future<void> Function(BuildContext, SearchHit) open;

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final _input = TextEditingController();
  SearchKind? _kind;
  Future<List<SearchHit>>? _results;
  bool _opening = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _search() => setState(
    () => _results = widget.repository.find(_input.text, kind: _kind),
  );

  Future<void> _open(SearchHit hit) async {
    setState(() => _opening = true);
    try {
      await widget.open(context, hit);
      if (mounted) _search();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el resultado.')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Buscar en ATLAS')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _input,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              labelText: 'Buscar materias, actividades o documentos',
              suffixIcon: IconButton(
                tooltip: 'Buscar',
                onPressed: _search,
                icon: const Icon(Icons.search),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Todo'),
                selected: _kind == null,
                onSelected: (_) {
                  _kind = null;
                  _search();
                },
              ),
              for (final kind in SearchKind.values)
                ChoiceChip(
                  label: Text(kind.label),
                  selected: _kind == kind,
                  onSelected: (_) {
                    _kind = kind;
                    _search();
                  },
                ),
            ],
          ),
          if (_results != null)
            FutureBuilder(
              future: _results,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const ListTile(
                    title: Text('No se pudo completar la búsqueda.'),
                  );
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                if (snapshot.requireData.isEmpty) {
                  return const ListTile(title: Text('Sin coincidencias.'));
                }
                return Column(
                  children: [
                    for (final item in snapshot.requireData)
                      ListTile(
                        leading: Icon(item.kind.icon),
                        title: Text(item.title),
                        subtitle: Text(
                          [
                            item.kind.label,
                            if (item.context.isNotEmpty) item.context,
                          ].join(' · '),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _opening ? null : () => _open(item),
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
