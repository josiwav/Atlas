import '../../core/storage/atlas_database.dart';

Future<void> createLibrarySchema(AtlasDatabase database) async {
  const statements = [
    '''
    CREATE TABLE file_assets (
      digest TEXT PRIMARY KEY CHECK (length(digest) = 64),
      bytes INTEGER NOT NULL CHECK (bytes >= 0),
      mime TEXT,
      created_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE documents (
      id INTEGER PRIMARY KEY,
      title TEXT NOT NULL CHECK (length(trim(title)) > 0),
      tags TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL,
      trashed_at TEXT
    )
    ''',
    '''
    CREATE TABLE file_versions (
      id INTEGER PRIMARY KEY,
      document_id INTEGER NOT NULL REFERENCES documents(id),
      asset_digest TEXT NOT NULL REFERENCES file_assets(digest),
      revision INTEGER NOT NULL CHECK (revision > 0),
      original_name TEXT NOT NULL,
      created_at TEXT NOT NULL,
      UNIQUE (document_id, revision)
    )
    ''',
    '''
    CREATE TABLE enrollment_documents (
      enrollment_id TEXT NOT NULL REFERENCES enrollments(id),
      version_id INTEGER NOT NULL REFERENCES file_versions(id),
      PRIMARY KEY (enrollment_id, version_id)
    )
    ''',
    '''
    CREATE TABLE activity_documents (
      activity_id INTEGER NOT NULL REFERENCES activities(id),
      version_id INTEGER NOT NULL REFERENCES file_versions(id),
      PRIMARY KEY (activity_id, version_id)
    )
    ''',
    '''
    CREATE TABLE proof_requirements (
      id INTEGER PRIMARY KEY,
      activity_id INTEGER NOT NULL REFERENCES activities(id),
      source_version_id INTEGER NOT NULL REFERENCES file_versions(id),
      locator TEXT,
      text TEXT NOT NULL CHECK (length(trim(text)) > 0),
      obligation TEXT NOT NULL CHECK (obligation IN ('required', 'optional', 'uncertain')),
      confirmed INTEGER NOT NULL CHECK (confirmed IN (0, 1)),
      checked INTEGER NOT NULL CHECK (checked IN (0, 1)),
      evidence_note TEXT,
      CHECK (checked = 0 OR (confirmed = 1 AND length(trim(COALESCE(evidence_note, ''))) > 0))
    )
    ''',
    'CREATE INDEX activity_documents_by_version ON activity_documents(version_id)',
    'CREATE INDEX enrollment_documents_by_version ON enrollment_documents(version_id)',
    'CREATE INDEX proof_by_activity ON proof_requirements(activity_id)',
  ];
  for (final statement in statements) {
    await database.customStatement(statement);
  }
}
