import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

class AppDatabase extends GeneratedDatabase {
  AppDatabase(File dbFile)
    : super(
        driftDatabase(
          name: "torrents_digger_fallback.database",
          native: DriftNativeOptions(
            databasePath: () async => dbFile.path,
            tempDirectoryPath: () async => Directory.systemTemp.path,
          ),
        ),
      );

  static AppDatabase? _instance;
  static File? _currentDbFile;

  static AppDatabase get instance {
    final db = _instance;
    if (db == null) {
      throw StateError('Database has not been initialized yet...');
    }
    return db;
  }

  static Future<AppDatabase> initialize(File dbFile) async {
    await closeCurrent();
    _currentDbFile = dbFile;
    final db = AppDatabase(dbFile);
    // Connection Health Check, whether the database
    // file is open, accessible, and not corrupted or
    // locked without touching any actual tables.
    await db.customSelect('SELECT 1').get();
    _instance = db;
    return db;
  }

  static Future<void> closeCurrent() async {
    if (_instance != null) {
      await _instance!.close();
      _instance == null;
    }
  }

  static Future<void> reopenAndMigrate() async {
    final file = _currentDbFile;
    if (file == null) {
      throw StateError('Database file path is not set.');
    }
    await initialize(file);
  }

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  // Migrating database.
  // Legacy Code => used to migrate database on the basis of 'User Version'
  // of database from rust-side (rusqlite_migration)...
  // Latest Code => need to get that `User Version` to perform migration
  // from dart-side.
  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // Runs only once, when the database file is first created.
    onCreate: (Migrator m) async {
      await _runMigrations(from: 0, to: schemaVersion);
    },

    // Runs when the app is updated and schemaVersion is higher
    // than the version saved in the database file.
    onUpgrade: (Migrator m, int from, int to) async {
      await _runMigrations(from: from, to: to);
    },

    // Runs every single time the database is opened, before any queries run.
    beforeOpen: (details) async {
      // By default, SQLite has foreign key constraints turned off for backwards
      // compatibility. This statement turns them ON so constraints like ON DELETE CASCADE work.
      await customStatement('PRAGMA foreign_keys = ON;');

      // This is a defensive safeguard. If a user restores an external database
      // backup from an older version or if a migration step was partially missed,
      // this ensures any missing tables or
      // columns are created before queries run.
      await _runMigrations(from: 0, to: schemaVersion);
    },
  );

  // In SQLite, CREATE TABLE IF NOT EXISTS works safely.
  // However, SQLite does not have an ALTER TABLE ADD COLUMN IF NOT EXISTS syntax.
  // If we try to add a column that already exists, SQLite throws a fatal crash: duplicate column name: ....
  // This helper queries SQLite's internal table metadata (PRAGMA table_info) and checks if columnName
  // is already present.
  // It returns true if the column exists, or false if it does not.
  Future<bool> _hasColumn({
    required String tableName,
    required String columnName,
  }) async {
    List<QueryRow> rows = await customSelect(
      'PRAGMA table_info($tableName);',
    ).get();
    for (QueryRow row in rows) {
      if (row.read<String>('name') == columnName) {
        return true;
      }
    }
    return false;
  }

  Future<void> _runMigrations({required int from, required to}) async {
    if (from < 1 && to >= 1) {
      await customStatement('''
        CREATE TABLE IF NOT EXISTS bookmarked_torrents (
          info_hash TEXT UNIQUE,
          name TEXT,
          magnet TEXT,
          size TEXT,
          date TEXT,
          seeders TEXT,
          leechers TEXT,
          total_downloads TEXT
        );
      ''');

      await customStatement('''
        CREATE TABLE IF NOT EXISTS proxy_table (
          id INTEGER PRIMARY KEY,
          proxy_name VARCHAR(255) NOT NULL,
          proxy_type VARCHAR(255) NOT NULL,
          proxy_server_ip VARCHAR(255) NOT NULL,
          proxy_server_port VARCHAR(255) NOT NULL,
          proxy_username VARCHAR(255),
          proxy_password VARCHAR(255)
        );
      ''');

      await customStatement('''
        CREATE TABLE IF NOT EXISTS settings_kvs (
          key TEXT PRIMARY KEY,
          value TEXT
        );
      ''');

      await customStatement('''
        INSERT OR IGNORE INTO settings_kvs (key, value) VALUES ('active_trackers_list', '0');
      ''');
    }

    if (from < 2 && to >= 2) {
      if (!await _hasColumn(
        tableName: 'bookmarked_torrents',
        columnName: 'source_url',
      )) {
        await customStatement(
          'ALTER TABLE bookmarked_torrents ADD COLUMN source_url TEXT;',
        );
      }
    }

    if (from < 3 && to >= 3) {
      await customStatement('''
        INSERT OR IGNORE INTO settings_kvs (key, value) VALUES ('custom_dns_resolver', '0');
      ''');
    }

    if (from < 4 && to >= 4) {
      await customStatement('''
        CREATE TABLE IF NOT EXISTS bookmark_categories (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL UNIQUE
        );
      ''');

      await customStatement('''
        INSERT OR IGNORE INTO bookmark_categories (id, name) VALUES (0, 'Uncategorized');
      ''');

      if (!await _hasColumn(
        tableName: 'bookmarked_torrents',
        columnName: 'category_id',
      )) {
        await customStatement(
          'ALTER TABLE bookmarked_torrents ADD COLUMN category_id INTEGER NOT NULL DEFAULT 0;',
        );
      }
    }

    if (from < 5 && to >= 5) {
      await customStatement('''
        CREATE TABLE IF NOT EXISTS bookmark_tags (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL UNIQUE
        );
      ''');

      await customStatement('''
        CREATE TABLE IF NOT EXISTS torrent_tags (
          info_hash TEXT NOT NULL,
          tag_id INTEGER NOT NULL,
          PRIMARY KEY (info_hash, tag_id),
          FOREIGN KEY (info_hash) REFERENCES bookmarked_torrents(info_hash) ON DELETE CASCADE,
          FOREIGN KEY (tag_id) REFERENCES bookmark_tags(id) ON DELETE CASCADE
        );
      ''');
    }

    if (from < 6 && to >= 6) {
      // JS extensions are stored as files under the `extensions/` directory.
      await customStatement('DROP TABLE IF EXISTS js_extensions;');
    }
  }
}
