import '../../core/storage/atlas_database.dart';

Future<void> createGradeSchema(AtlasDatabase database) async {
  const statements = [
    '''
    CREATE TABLE grade_schemes (
      id INTEGER PRIMARY KEY,
      enrollment_id TEXT NOT NULL REFERENCES enrollments(id),
      version INTEGER NOT NULL CHECK (version > 0),
      mode TEXT NOT NULL CHECK (mode IN ('points', 'weights', 'qualitative')),
      scale_min TEXT,
      scale_max TEXT,
      labels TEXT NOT NULL,
      points_exempt INTEGER NOT NULL CHECK (points_exempt IN (0, 1)),
      created_at TEXT NOT NULL,
      UNIQUE (enrollment_id, version)
    )
    ''',
    '''
    CREATE TABLE grade_components (
      id INTEGER PRIMARY KEY,
      scheme_id INTEGER NOT NULL REFERENCES grade_schemes(id),
      activity_id INTEGER REFERENCES activities(id),
      name TEXT NOT NULL CHECK (length(trim(name)) > 0),
      maximum TEXT,
      weight INTEGER CHECK (weight > 0 AND weight <= 10000),
      UNIQUE (scheme_id, activity_id)
    )
    ''',
    '''
    CREATE TABLE grade_records (
      id INTEGER PRIMARY KEY,
      component_id INTEGER NOT NULL REFERENCES grade_components(id),
      status TEXT NOT NULL CHECK (status IN ('pending', 'recorded', 'absent', 'exempt')),
      value TEXT,
      note TEXT,
      created_at TEXT NOT NULL,
      supersedes_id INTEGER UNIQUE REFERENCES grade_records(id),
      CHECK ((status = 'recorded' AND value IS NOT NULL) OR (status <> 'recorded' AND value IS NULL))
    )
    ''',
    'CREATE INDEX grade_components_by_scheme ON grade_components(scheme_id)',
    'CREATE INDEX grade_records_by_component ON grade_records(component_id, id)',
  ];
  for (final statement in statements) {
    await database.customStatement(statement);
  }
}

Future<void> createGradeObservations(AtlasDatabase database) =>
    database.customStatement('''
  CREATE TABLE grade_observations (
    id INTEGER PRIMARY KEY,
    component_id INTEGER NOT NULL REFERENCES grade_components(id),
    result TEXT NOT NULL,
    note TEXT NOT NULL,
    created_at TEXT NOT NULL
  )
''');
