import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// SQLite schema and connection manager for contacts and the offline sync queue.
class AppDatabase {
  AppDatabase._();

  static const int schemaVersion = 1;
  static const String contactsTable = 'contacts';
  static const String syncQueueTable = 'sync_queue';

  static Future<Database> openDefault() async {
    final dbDir = await getDatabasesPath();
    final path = p.join(dbDir, 'contacts_manager.db');
    return openDatabase(
      path,
      version: schemaVersion,
      onCreate: _onCreate,
    );
  }

  static Future<Database> openInMemory(DatabaseFactory factory) async {
    return factory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: _onCreate,
      ),
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $contactsTable (
        local_id TEXT PRIMARY KEY,
        remote_id INTEGER UNIQUE,
        first_name TEXT NOT NULL,
        last_name TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL DEFAULT '',
        image_url TEXT,
        username TEXT,
        company_name TEXT,
        job_title TEXT,
        city TEXT,
        address_line TEXT,
        country TEXT,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        is_deleted INTEGER NOT NULL DEFAULT 0,
        last_sync_error TEXT,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_contacts_remote_id ON $contactsTable (remote_id)
    ''');
    await db.execute('''
      CREATE INDEX idx_contacts_deleted_status ON $contactsTable (is_deleted, sync_status)
    ''');

    await db.execute('''
      CREATE TABLE $syncQueueTable (
        id TEXT PRIMARY KEY,
        contact_local_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at INTEGER,
        last_error TEXT,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_sync_queue_contact ON $syncQueueTable (contact_local_id)
    ''');
    await db.execute('''
      CREATE INDEX idx_sync_queue_created ON $syncQueueTable (created_at)
    ''');
  }
}
