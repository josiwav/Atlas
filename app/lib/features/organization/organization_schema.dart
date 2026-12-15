import '../../core/storage/atlas_database.dart';

Future<void> createOrganizationSchema(AtlasDatabase database) async {
  const statements = [
    '''
    CREATE TABLE activities (
      id INTEGER PRIMARY KEY,
      enrollment_id TEXT NOT NULL REFERENCES enrollments(id),
      title TEXT NOT NULL CHECK (length(trim(title)) > 0),
      instructions TEXT,
      due_value TEXT,
      due_kind TEXT CHECK (due_kind IN ('civil', 'instant')),
      zone TEXT,
      type TEXT NOT NULL,
      priority INTEGER NOT NULL CHECK (priority BETWEEN 0 AND 2),
      estimate_minutes INTEGER CHECK (estimate_minutes > 0),
      work_state TEXT NOT NULL CHECK (work_state IN ('pending', 'in_progress', 'ready')),
      canceled_at TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      CHECK ((due_kind IS NULL AND due_value IS NULL AND zone IS NULL) OR
             (due_kind IS NOT NULL AND due_value IS NOT NULL AND zone IS NOT NULL))
    )
    ''',
    '''
    CREATE TABLE activity_subtasks (
      id INTEGER PRIMARY KEY,
      activity_id INTEGER NOT NULL REFERENCES activities(id),
      title TEXT NOT NULL CHECK (length(trim(title)) > 0),
      complete INTEGER NOT NULL DEFAULT 0 CHECK (complete IN (0, 1))
    )
    ''',
    '''
    CREATE TABLE submissions (
      id INTEGER PRIMARY KEY,
      activity_id INTEGER NOT NULL REFERENCES activities(id),
      kind TEXT NOT NULL CHECK (kind IN ('delivered', 'returned')),
      occurred_at TEXT NOT NULL,
      note TEXT,
      deadline_at TEXT,
      was_late INTEGER CHECK (was_late IN (0, 1)),
      prior_id INTEGER REFERENCES submissions(id)
    )
    ''',
    '''
    CREATE TABLE events (
      id INTEGER PRIMARY KEY,
      period_id TEXT NOT NULL REFERENCES periods(id),
      enrollment_id TEXT REFERENCES enrollments(id),
      title TEXT NOT NULL CHECK (length(trim(title)) > 0),
      kind TEXT NOT NULL,
      first_date TEXT NOT NULL,
      start_minute INTEGER NOT NULL CHECK (start_minute >= 0 AND start_minute < 1440),
      duration_minutes INTEGER NOT NULL CHECK (duration_minutes > 0),
      all_day INTEGER NOT NULL CHECK (all_day IN (0, 1)),
      zone TEXT NOT NULL,
      series_end TEXT CHECK (series_end >= first_date)
    )
    ''',
    '''
    CREATE TABLE event_exceptions (
      event_id INTEGER NOT NULL REFERENCES events(id),
      original_date TEXT NOT NULL,
      override_date TEXT,
      override_minute INTEGER CHECK (override_minute >= 0 AND override_minute < 1440),
      PRIMARY KEY (event_id, original_date),
      CHECK ((override_date IS NULL AND override_minute IS NULL) OR
             (override_date IS NOT NULL AND override_minute IS NOT NULL))
    )
    ''',
    '''
    CREATE TABLE inbox_items (
      id INTEGER PRIMARY KEY,
      text TEXT NOT NULL CHECK (length(trim(text)) > 0),
      created_at TEXT NOT NULL,
      classified_activity INTEGER REFERENCES activities(id),
      archived_at TEXT
    )
    ''',
    '''
    CREATE TABLE reminders (
      id INTEGER PRIMARY KEY,
      activity_id INTEGER NOT NULL UNIQUE REFERENCES activities(id),
      utc_instant TEXT NOT NULL,
      state TEXT NOT NULL CHECK (state IN ('pending', 'scheduled', 'denied', 'canceled', 'error'))
    )
    ''',
    'CREATE INDEX activities_by_enrollment ON activities(enrollment_id, due_value)',
    'CREATE INDEX submissions_by_activity ON submissions(activity_id, id)',
    'CREATE INDEX subtasks_by_activity ON activity_subtasks(activity_id)',
    'CREATE INDEX events_by_period ON events(period_id, first_date)',
  ];
  for (final statement in statements) {
    await database.customStatement(statement);
  }
}

Future<void> extendOrganizationSchema(AtlasDatabase database) async {
  await database.customStatement('''
    ALTER TABLE reminders ADD COLUMN offset_minutes INTEGER NOT NULL DEFAULT 60
    CHECK (offset_minutes BETWEEN 0 AND 10080)
  ''');
  await database.customStatement('''
    CREATE TABLE activity_drafts (
      key TEXT PRIMARY KEY,
      fields TEXT NOT NULL
    )
  ''');
  await database.customStatement('''
    CREATE TABLE activity_deadline_changes (
      id INTEGER PRIMARY KEY,
      activity_id INTEGER NOT NULL REFERENCES activities(id),
      prior_value TEXT,
      prior_kind TEXT,
      prior_zone TEXT,
      changed_at TEXT NOT NULL
    )
  ''');
  await database.customStatement('''
    CREATE TABLE inbox_documents (
      inbox_id INTEGER NOT NULL REFERENCES inbox_items(id),
      version_id INTEGER NOT NULL REFERENCES file_versions(id),
      PRIMARY KEY (inbox_id, version_id)
    )
  ''');
}

Future<void> createEventReminders(AtlasDatabase database) =>
    database.customStatement('''
  CREATE TABLE event_reminders (
    id INTEGER PRIMARY KEY CHECK (id BETWEEN 1 AND 2147483647),
    event_id INTEGER NOT NULL REFERENCES events(id),
    occurrence_key TEXT NOT NULL,
    offset_minutes INTEGER NOT NULL CHECK (offset_minutes BETWEEN 0 AND 10080),
    utc_instant TEXT NOT NULL,
    state TEXT NOT NULL CHECK (state IN ('pending', 'scheduled', 'denied', 'canceled', 'error')),
    UNIQUE (event_id, occurrence_key)
  )
''');
