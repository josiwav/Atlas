import '../../core/storage/atlas_database.dart';

Future<void> createAcademicSchema(AtlasDatabase database) async {
  const statements = [
    '''
    CREATE TABLE profile (
      id TEXT PRIMARY KEY,
      display_name TEXT,
      zone TEXT NOT NULL DEFAULT 'UTC',
      singleton INTEGER NOT NULL UNIQUE DEFAULT 1 CHECK (singleton = 1)
    )
    ''',
    '''
    CREATE TABLE programs (
      id TEXT PRIMARY KEY,
      profile_id TEXT NOT NULL REFERENCES profile(id),
      name TEXT NOT NULL CHECK (length(trim(name)) > 0),
      institution TEXT,
      modality TEXT,
      regime TEXT,
      shift TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE periods (
      id TEXT PRIMARY KEY,
      program_id TEXT NOT NULL REFERENCES programs(id),
      name TEXT NOT NULL CHECK (length(trim(name)) > 0),
      kind TEXT NOT NULL CHECK (length(trim(kind)) > 0),
      starts_on TEXT NOT NULL,
      ends_on TEXT NOT NULL CHECK (ends_on >= starts_on),
      archived_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      UNIQUE (id, program_id)
    )
    ''',
    '''
    CREATE TABLE study_methods (
      program_id TEXT NOT NULL REFERENCES programs(id),
      label TEXT NOT NULL CHECK (length(trim(label)) > 0),
      PRIMARY KEY (program_id, label)
    )
    ''',
    '''
    CREATE TABLE study_windows (
      program_id TEXT NOT NULL REFERENCES programs(id),
      weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
      starts_minute INTEGER NOT NULL CHECK (starts_minute BETWEEN 0 AND 1439),
      ends_minute INTEGER NOT NULL CHECK (ends_minute > starts_minute AND ends_minute <= 1440),
      PRIMARY KEY (program_id, weekday, starts_minute)
    )
    ''',
    '''
    CREATE TABLE courses (
      id TEXT PRIMARY KEY,
      program_id TEXT NOT NULL REFERENCES programs(id),
      title TEXT NOT NULL CHECK (length(trim(title)) > 0),
      code TEXT,
      credits TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      UNIQUE (id, program_id)
    )
    ''',
    '''
    CREATE TABLE enrollments (
      id TEXT PRIMARY KEY,
      program_id TEXT NOT NULL,
      period_id TEXT NOT NULL,
      course_id TEXT NOT NULL,
      attempt INTEGER NOT NULL CHECK (attempt >= 1),
      teacher TEXT,
      contact TEXT,
      state TEXT NOT NULL CHECK (state IN ('planned', 'in_progress', 'passed',
        'failed', 'withdrawn', 'archived', 'unclassified')),
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      UNIQUE (course_id, attempt),
      FOREIGN KEY (period_id, program_id) REFERENCES periods(id, program_id),
      FOREIGN KEY (course_id, program_id) REFERENCES courses(id, program_id)
    )
    ''',
    '''
    CREATE TABLE academic_context (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      program_id TEXT NOT NULL REFERENCES programs(id),
      period_id TEXT,
      FOREIGN KEY (period_id, program_id) REFERENCES periods(id, program_id)
    )
    ''',
    '''
    CREATE TABLE onboarding_draft (
      slot INTEGER PRIMARY KEY CHECK (slot = 1),
      fields TEXT NOT NULL
    )
    ''',
    'CREATE INDEX periods_by_program ON periods(program_id, starts_on)',
    'CREATE INDEX enrollments_by_period ON enrollments(period_id, attempt)',
    'CREATE INDEX courses_by_program ON courses(program_id, title)',
  ];
  for (final statement in statements) {
    await database.customStatement(statement);
  }
}
