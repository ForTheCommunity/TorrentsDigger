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
    try {
      // Connection Health Check, whether the database
      // file is open, accessible, and not corrupted or
      // locked without touching any actual tables.
      await db.customSelect('SELECT 1').get();
    } catch (_) {
      await db.close();
      rethrow;
    }
    _instance = db;
    return db;
  }

  static Future<void> closeCurrent() async {
    if (_instance != null) {
      await _instance!.close();
      _instance = null;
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
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // Runs only once, when the database file is first created.
    onCreate: (Migrator m) async {
      await _runMigrations(from: 0, to: schemaVersion, isCreate: true);
    },

    // Runs when the app is updated and schemaVersion is higher
    // than the version saved in the database file.
    onUpgrade: (Migrator m, int from, int to) async {
      // Steps 1–6 are idempotent; running from 0 ensures all prerequisite
      // tables/columns exist even on partially-migrated backups before v7 runs.
      await _runMigrations(from: 0, to: to);
    },

    // Runs every single time the database is opened, before any queries run.
    beforeOpen: (details) async {
      // By default, SQLite has foreign key constraints turned off for backwards
      // compatibility. This statement turns them ON so constraints like ON DELETE CASCADE work.
      await customStatement('PRAGMA foreign_keys = ON;');

      // Defensive schema safeguard for tables/columns/index without rescanning
      // bookmark rows on every launch once migrated to v7.
      await _runMigrations(from: 0, to: 6);
      await _ensureInfoHashNoCaseIndex();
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

  Future<void> _runMigrations({
    required int from,
    required int to,
    bool isCreate = false,
  }) async {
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
      // Extensions live in `extensions/`, settings in `settings.json`,
      // Cloudflare cookies in cache (`cf_cookies.json`), and proxy/DNS were removed.
      // Keep SQLite strictly for torrents, categories, and tags.
      await customStatement('DROP TABLE IF EXISTS proxy_table;');
      await customStatement('DROP TABLE IF EXISTS settings_kvs;');
    }

    if (from < 7 && to >= 7) {
      if (isCreate) {
        await customStatement('''
          CREATE UNIQUE INDEX IF NOT EXISTS idx_bookmarked_torrents_info_hash_nocase
          ON bookmarked_torrents (LOWER(TRIM(info_hash)));
        ''');
      } else {
        await _normalizeAndDeduplicateInfoHashes();
      }
    }
  }

  /// Fast metadata check used by `beforeOpen`: returns immediately when the
  /// case-insensitive unique index already exists, avoiding per-launch table
  /// scans while still healing backups missing the index.
  Future<void> _ensureInfoHashNoCaseIndex() async {
    final existing = await customSelect(
      '''
      SELECT 1 FROM sqlite_master
      WHERE type = 'index' AND name = 'idx_bookmarked_torrents_info_hash_nocase'
      LIMIT 1
      ''',
    ).get();
    if (existing.isNotEmpty) return;
    await _normalizeAndDeduplicateInfoHashes();
  }

  /// Canonicalizes stored info hashes to lowercase (trimmed), merges any
  /// existing case-only duplicate bookmarks without losing tags or categories,
  /// and enforces case-insensitive uniqueness via an expression unique index.
  Future<void> _normalizeAndDeduplicateInfoHashes() async {
    final unnormalizedBookmarks = await customSelect(
      '''
      SELECT 1 FROM bookmarked_torrents
      WHERE info_hash IS NOT NULL AND info_hash != LOWER(TRIM(info_hash))
      LIMIT 1
      ''',
    ).get();

    final unnormalizedTags = await customSelect(
      '''
      SELECT 1 FROM torrent_tags
      WHERE info_hash != LOWER(TRIM(info_hash))
      LIMIT 1
      ''',
    ).get();

    if (unnormalizedBookmarks.isEmpty && unnormalizedTags.isEmpty) {
      await customStatement('''
        CREATE UNIQUE INDEX IF NOT EXISTS idx_bookmarked_torrents_info_hash_nocase
        ON bookmarked_torrents (LOWER(TRIM(info_hash)));
      ''');
      return;
    }

    await customStatement('SAVEPOINT normalize_info_hashes;');
    try {
      await customStatement(
        'DROP INDEX IF EXISTS idx_bookmarked_torrents_info_hash_nocase;',
      );

      final canonicalRows = await customSelect(
        '''
        SELECT DISTINCT LOWER(TRIM(info_hash)) AS canonical_hash
        FROM bookmarked_torrents
        WHERE info_hash IS NOT NULL AND info_hash != LOWER(TRIM(info_hash))
        ''',
      ).get();

      for (final canonicalRow in canonicalRows) {
        final canonical = canonicalRow.read<String>('canonical_hash');

        final rows = await customSelect(
          '''
          SELECT
            rowid,
            info_hash,
            name,
            magnet,
            size,
            date,
            seeders,
            leechers,
            total_downloads,
            source_url,
            category_id
          FROM bookmarked_torrents
          WHERE info_hash IS NOT NULL AND LOWER(TRIM(info_hash)) = ?1
          ORDER BY
            CASE WHEN COALESCE(category_id, 0) != 0 THEN 0 ELSE 1 END ASC,
            rowid ASC
          ''',
          variables: [Variable.withString(canonical)],
        ).get();

        if (rows.isEmpty) continue;

        final winner = rows.first;
        final winnerCategoryId = winner.readNullable<int>('category_id') ?? 0;
        final hasCanonicalRow = rows.any(
          (r) => r.read<String>('info_hash') == canonical,
        );

        String? bestSourceUrl = winner.readNullable<String>('source_url');
        if (bestSourceUrl == null || bestSourceUrl.trim().isEmpty) {
          for (final row in rows) {
            final candidate = row.readNullable<String>('source_url');
            if (candidate != null && candidate.trim().isNotEmpty) {
              bestSourceUrl = candidate;
              break;
            }
          }
        }

        final tagRows = await customSelect(
          '''
          SELECT DISTINCT tt.tag_id
          FROM torrent_tags tt
          INNER JOIN bookmark_tags bt ON bt.id = tt.tag_id
          WHERE LOWER(TRIM(tt.info_hash)) = ?1
          ''',
          variables: [Variable.withString(canonical)],
        ).get();
        final mergedTagIds = tagRows.map((r) => r.read<int>('tag_id')).toList();

        if (hasCanonicalRow) {
          if (winner.read<String>('info_hash') != canonical ||
              bestSourceUrl != winner.readNullable<String>('source_url')) {
            await customUpdate(
              '''
              UPDATE bookmarked_torrents
              SET
                name = ?1,
                magnet = ?2,
                size = ?3,
                date = ?4,
                seeders = ?5,
                leechers = ?6,
                total_downloads = ?7,
                source_url = ?8,
                category_id = ?9
              WHERE info_hash = ?10
              ''',
              variables: [
                Variable<String>(winner.readNullable<String>('name')),
                Variable<String>(winner.readNullable<String>('magnet')),
                Variable<String>(winner.readNullable<String>('size')),
                Variable<String>(winner.readNullable<String>('date')),
                Variable<String>(winner.readNullable<String>('seeders')),
                Variable<String>(winner.readNullable<String>('leechers')),
                Variable<String>(
                  winner.readNullable<String>('total_downloads'),
                ),
                Variable<String>(bestSourceUrl),
                Variable.withInt(winnerCategoryId),
                Variable.withString(canonical),
              ],
            );
          }
        } else {
          await customUpdate(
            '''
            INSERT INTO bookmarked_torrents (
              info_hash,
              name,
              magnet,
              size,
              date,
              seeders,
              leechers,
              total_downloads,
              source_url,
              category_id
            ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)
            ''',
            variables: [
              Variable.withString(canonical),
              Variable<String>(winner.readNullable<String>('name')),
              Variable<String>(winner.readNullable<String>('magnet')),
              Variable<String>(winner.readNullable<String>('size')),
              Variable<String>(winner.readNullable<String>('date')),
              Variable<String>(winner.readNullable<String>('seeders')),
              Variable<String>(winner.readNullable<String>('leechers')),
              Variable<String>(winner.readNullable<String>('total_downloads')),
              Variable<String>(bestSourceUrl),
              Variable.withInt(winnerCategoryId),
            ],
          );
        }

        for (final tagId in mergedTagIds) {
          await customUpdate(
            'INSERT OR IGNORE INTO torrent_tags (info_hash, tag_id) VALUES (?1, ?2)',
            variables: [Variable.withString(canonical), Variable.withInt(tagId)],
          );
        }

        await customUpdate(
          '''
          DELETE FROM torrent_tags
          WHERE info_hash != ?1 AND LOWER(TRIM(info_hash)) = ?1
          ''',
          variables: [Variable.withString(canonical)],
        );

        await customUpdate(
          '''
          DELETE FROM bookmarked_torrents
          WHERE info_hash != ?1 AND LOWER(TRIM(info_hash)) = ?1
          ''',
          variables: [Variable.withString(canonical)],
        );
      }

      // Normalize any stray unnormalized tag rows whose parent bookmark is
      // already lowercase, and drop orphaned non-canonical tag rows.
      await customUpdate('''
        INSERT OR IGNORE INTO torrent_tags (info_hash, tag_id)
        SELECT LOWER(TRIM(tt.info_hash)), tt.tag_id
        FROM torrent_tags tt
        INNER JOIN bookmarked_torrents b
          ON b.info_hash = LOWER(TRIM(tt.info_hash))
        INNER JOIN bookmark_tags bt
          ON bt.id = tt.tag_id
        WHERE tt.info_hash != LOWER(TRIM(tt.info_hash))
      ''');

      await customUpdate('''
        DELETE FROM torrent_tags
        WHERE info_hash != LOWER(TRIM(info_hash))
      ''');

      await customStatement('''
        CREATE UNIQUE INDEX IF NOT EXISTS idx_bookmarked_torrents_info_hash_nocase
        ON bookmarked_torrents (LOWER(TRIM(info_hash)));
      ''');

      await customStatement('RELEASE SAVEPOINT normalize_info_hashes;');
    } catch (_) {
      try {
        await customStatement('ROLLBACK TO SAVEPOINT normalize_info_hashes;');
        await customStatement('RELEASE SAVEPOINT normalize_info_hashes;');
      } catch (_) {
        // SQLite may have already rolled back on a fatal I/O or disk-full error;
        // preserve the original exception.
      }
      rethrow;
    }
  }
}
