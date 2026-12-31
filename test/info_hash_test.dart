import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:torrents_digger/blocs/bookmark_blocs/bookmark_bloc/bookmark_bloc.dart';
import 'package:torrents_digger/database/app_database.dart';
import 'package:torrents_digger/database/bookmarks.dart';
import 'package:torrents_digger/database/import_export.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/sources/info_hash.dart';

void main() {
  const lowerHexHash = '3b245504fb5f11e59c72000c29a3a4760b6d1234';
  const upperHexHash = '3B245504FB5F11E59C72000C29A3A4760B6D1234';
  const mixedHexHash = '3b245504FB5f11E59c72000C29a3A4760b6D1234';
  const lowerB32Hash = '3i42h3s6nnfq2msvx7xzkyayscx5qbyj';
  const upperB32Hash = '3I42H3S6NNFQ2MSVX7XZKYAYSCX5QBYJ';

  group('normalizeInfoHash & prepareInfoHash', () {
    test('normalizeInfoHash trims and lowercases info hashes', () {
      expect(normalizeInfoHash(upperHexHash), lowerHexHash);
      expect(normalizeInfoHash('  $mixedHexHash \n'), lowerHexHash);
      expect(normalizeInfoHash(upperB32Hash), lowerB32Hash);
    });

    test('prepareInfoHash normalizes raw hex and base32 hashes', () {
      expect(prepareInfoHash(upperHexHash), lowerHexHash);
      expect(prepareInfoHash('  $mixedHexHash  '), lowerHexHash);
      expect(prepareInfoHash(upperB32Hash), lowerB32Hash);
    });

    test('prepareInfoHash extracts and lowercases hash from magnet links', () {
      expect(
        prepareInfoHash('magnet:?xt=urn:btih:$upperHexHash&dn=Ubuntu'),
        lowerHexHash,
      );
      expect(
        prepareInfoHash('MAGNET:?dn=Ubuntu&XT=URN:BTIH:$mixedHexHash&tr=udp://t'),
        lowerHexHash,
      );
      expect(
        prepareInfoHash('magnet:?xt=urn:btih:$upperB32Hash'),
        lowerB32Hash,
      );
    });

    test('prepareInfoHash throws for invalid input', () {
      expect(() => prepareInfoHash('not-a-hash'), throwsException);
      expect(
        () => prepareInfoHash('magnet:?dn=NoHashHere'),
        throwsException,
      );
    });
  });

  group('Database case-insensitive info_hash, migration v7 & import safety', () {
    late Directory tempDir;
    late File dbFile;

    Torrent makeTorrent(String infoHash, {String name = 'Test Torrent'}) {
      return Torrent(
        infoHash: infoHash,
        name: name,
        magnet: 'magnet:?xt=urn:btih:$infoHash',
        size: '1.5 GiB',
        date: '2026-01-01',
        seeders: '10',
        leechers: '2',
        totalDownloads: '50',
      );
    }

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('td_info_hash_test_');
      dbFile = File('${tempDir.path}/torrents_digger.database');
    });

    tearDown(() async {
      await AppDatabase.closeCurrent();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'prevents duplicate bookmarks with differing info hash case and performs case-insensitive lookups',
      () async {
        await AppDatabase.initialize(dbFile);

        await bookmarkATorrent(
          torrent: makeTorrent(upperHexHash, name: 'Ubuntu Upper'),
          categoryId: 0,
        );

        await expectLater(
          bookmarkATorrent(
            torrent: makeTorrent(lowerHexHash, name: 'Ubuntu Lower'),
            categoryId: 0,
          ),
          throwsException,
        );

        await expectLater(
          insertBookmarkManually(
            torrent: makeTorrent(mixedHexHash, name: 'Ubuntu Mixed'),
            categoryId: 0,
            tagIds: const [],
          ),
          throwsException,
        );

        final hashes = await getAllInfoHashes();
        expect(hashes, {lowerHexHash});

        final bookmarks = await getBookmarks(
          categoryId: 65535,
          tagId: 65535,
          limit: 10,
          offset: 0,
        );
        expect(bookmarks.length, 1);
        expect(bookmarks.first.infoHash, lowerHexHash);

        await createBookmarkCategory(categoryName: 'Linux');
        final categories = await getCategories();
        final linuxCat = categories.firstWhere((c) => c.name == 'Linux');

        await changeBookmarkCategory(
          infoHash: upperHexHash,
          categoryId: linuxCat.id,
        );
        expect(await getCategoryIdFromIH(infoHash: mixedHexHash), linuxCat.id);

        await createBookmarksTag(tagName: 'ISO');
        final tags = await getBookmarksTags();
        final isoTag = tags.firstWhere((t) => t.name == 'ISO');

        await updateTorrentTags(infoHash: upperHexHash, tagIds: [isoTag.id]);
        expect(await getTagsOfTorrent(infoHash: lowerHexHash), [isoTag.id]);
        expect(await getTagsOfTorrent(infoHash: mixedHexHash), [isoTag.id]);

        final removed = await removeBookmark(infoHash: upperHexHash);
        expect(removed, isTrue);
        expect(await getAllInfoHashes(), isEmpty);
      },
    );

    test(
      'migrates and deduplicates existing mixed-case duplicate bookmarks while merging tags',
      () async {
        final db = await AppDatabase.initialize(dbFile);
        await db.customStatement(
          'DROP INDEX IF EXISTS idx_bookmarked_torrents_info_hash_nocase;',
        );
        await db.customStatement('PRAGMA user_version = 6;');

        await db.customUpdate(
          "INSERT INTO bookmark_categories (id, name) VALUES (1, 'Linux')",
        );
        await db.customUpdate(
          "INSERT INTO bookmark_tags (id, name) VALUES (1, 'ISO'), (2, 'Verified')",
        );

        await db.customUpdate(
          '''
          INSERT INTO bookmarked_torrents (
            info_hash, name, magnet, size, date, seeders, leechers,
            total_downloads, source_url, category_id
          ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)
          ''',
          variables: [
            Variable.withString(lowerHexHash),
            Variable.withString('Ubuntu Lower'),
            Variable.withString('magnet:?xt=urn:btih:$lowerHexHash'),
            Variable.withString('2 GiB'),
            Variable.withString('2026-01-01'),
            Variable.withString('10'),
            Variable.withString('1'),
            Variable.withString('100'),
            Variable.withString('https://example.com/ubuntu'),
            Variable.withInt(0),
          ],
        );
        await db.customUpdate(
          '''
          INSERT INTO bookmarked_torrents (
            info_hash, name, magnet, size, date, seeders, leechers,
            total_downloads, source_url, category_id
          ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)
          ''',
          variables: [
            Variable.withString(upperHexHash),
            Variable.withString('Ubuntu Categorized'),
            Variable.withString('magnet:?xt=urn:btih:$upperHexHash'),
            Variable.withString('2 GiB'),
            Variable.withString('2026-01-01'),
            Variable.withString('15'),
            Variable.withString('2'),
            Variable.withString('120'),
            const Variable<String>(null),
            Variable.withInt(1),
          ],
        );
        await db.customUpdate(
          'INSERT INTO torrent_tags (info_hash, tag_id) VALUES (?1, 2)',
          variables: [Variable.withString(lowerHexHash)],
        );
        await db.customUpdate(
          'INSERT INTO torrent_tags (info_hash, tag_id) VALUES (?1, 1)',
          variables: [Variable.withString(upperHexHash)],
        );

        await db.customUpdate(
          '''
          INSERT INTO bookmarked_torrents (
            info_hash, name, magnet, size, date, seeders, leechers,
            total_downloads, source_url, category_id
          ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10)
          ''',
          variables: [
            Variable.withString(upperB32Hash),
            Variable.withString('Base32 Torrent'),
            Variable.withString('magnet:?xt=urn:btih:$upperB32Hash'),
            Variable.withString('500 MiB'),
            Variable.withString('2026-01-02'),
            Variable.withString('5'),
            Variable.withString('1'),
            Variable.withString('20'),
            const Variable<String>(null),
            Variable.withInt(0),
          ],
        );
        await db.customUpdate(
          'INSERT INTO torrent_tags (info_hash, tag_id) VALUES (?1, 1)',
          variables: [Variable.withString(upperB32Hash)],
        );

        await AppDatabase.reopenAndMigrate();

        final hashes = await getAllInfoHashes();
        expect(hashes, {lowerHexHash, lowerB32Hash});

        final bookmarks = await getBookmarks(
          categoryId: 65535,
          tagId: 65535,
          limit: 20,
          offset: 0,
        );
        expect(bookmarks.length, 2);

        final mergedHex = bookmarks.firstWhere(
          (b) => b.infoHash == lowerHexHash,
        );
        expect(mergedHex.name, 'Ubuntu Categorized');
        expect(mergedHex.sourceUrl, 'https://example.com/ubuntu');
        expect(await getCategoryIdFromIH(infoHash: lowerHexHash), 1);

        final mergedTags = (await getTagsOfTorrent(infoHash: lowerHexHash))
            .toList()
          ..sort();
        expect(mergedTags, [1, 2]);

        final b32Tags = await getTagsOfTorrent(infoHash: lowerB32Hash);
        expect(b32Tags, [1]);

        // Reopening again stays idempotent.
        await AppDatabase.reopenAndMigrate();
        expect(await getAllInfoHashes(), {lowerHexHash, lowerB32Hash});
      },
    );

    test(
      'migrates legacy v1-style schema and nullable columns safely to v7',
      () async {
        final db = await AppDatabase.initialize(dbFile);

        // Recreate a minimal legacy v1 schema (missing source_url, category_id,
        // bookmark_categories, bookmark_tags, torrent_tags) + NULL info_hash.
        await db.customStatement('PRAGMA foreign_keys = OFF;');
        await db.customStatement('DROP TABLE IF EXISTS torrent_tags;');
        await db.customStatement('DROP TABLE IF EXISTS bookmark_tags;');
        await db.customStatement('DROP TABLE IF EXISTS bookmark_categories;');
        await db.customStatement('DROP TABLE IF EXISTS bookmarked_torrents;');
        await db.customStatement('''
          CREATE TABLE bookmarked_torrents (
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
        await db.customStatement('''
          CREATE TABLE proxy_table (id INTEGER PRIMARY KEY);
        ''');
        await db.customStatement('''
          CREATE TABLE settings_kvs (key TEXT PRIMARY KEY, value TEXT);
        ''');
        await db.customUpdate(
          '''
          INSERT INTO bookmarked_torrents
          VALUES (?1, 'Legacy Upper', 'mag1', '1 GiB', '', '1', '0', '5')
          ''',
          variables: [Variable.withString(upperHexHash)],
        );
        await db.customUpdate(
          '''
          INSERT INTO bookmarked_torrents
          VALUES (?1, 'Legacy Lower', 'mag2', '1 GiB', '', '2', '0', '6')
          ''',
          variables: [Variable.withString(lowerHexHash)],
        );
        await db.customUpdate(
          '''
          INSERT INTO bookmarked_torrents
          VALUES (NULL, 'Null Hash Row', 'mag3', '1 GiB', '', '0', '0', '0')
          ''',
        );
        await db.customStatement('PRAGMA user_version = 1;');

        await AppDatabase.reopenAndMigrate();

        expect(await getAllInfoHashes(), {lowerHexHash});
        expect(await getCategoryIdFromIH(infoHash: lowerHexHash), 0);
        // Reads should not crash on NULL info_hash rows.
        final bookmarks = await getBookmarks(
          categoryId: 65535,
          tagId: 65535,
          limit: 10,
          offset: 0,
        );
        expect(bookmarks.length, 2);
      },
    );

    test(
      'replaceDatabaseWithBytes validates header, cleans sidecars, and rolls back on failure',
      () async {
        await AppDatabase.initialize(dbFile);
        await bookmarkATorrent(
          torrent: makeTorrent(lowerHexHash, name: 'Original Bookmark'),
          categoryId: 0,
        );

        // 1. Non-SQLite file is rejected without harming existing DB.
        final nonSqlite = Uint8List.fromList('not a sqlite db'.codeUnits);
        expect(isValidSqliteHeader(nonSqlite), isFalse);
        await expectLater(
          replaceDatabaseWithBytes(
            databaseFile: dbFile,
            databaseFileData: nonSqlite,
          ),
          throwsA(isA<FormatException>()),
        );
        expect(await getAllInfoHashes(), {lowerHexHash});

        // 2. Valid SQLite header with corrupted body fails and rolls back cleanly.
        final fakeHeaderCorruptBody = Uint8List(512);
        final magic = 'SQLite format 3\x00'.codeUnits;
        for (int i = 0; i < magic.length; i++) {
          fakeHeaderCorruptBody[i] = magic[i];
        }
        // Corrupt the rest of the header (invalid page size / garbage bytes).
        for (int i = magic.length; i < fakeHeaderCorruptBody.length; i++) {
          fakeHeaderCorruptBody[i] = 0xFF;
        }
        expect(isValidSqliteHeader(fakeHeaderCorruptBody), isTrue);

        // Create a stale sidecar file to verify cleanup.
        final staleWal = File('${dbFile.path}-wal');
        await staleWal.writeAsBytes(Uint8List.fromList([1, 2, 3, 4]));

        await expectLater(
          replaceDatabaseWithBytes(
            databaseFile: dbFile,
            databaseFileData: fakeHeaderCorruptBody,
          ),
          throwsA(anything),
        );

        // Original database is restored and still open/usable; stale sidecar removed.
        expect(await staleWal.exists(), isFalse);
        expect(await getAllInfoHashes(), {lowerHexHash});
        final restored = await getBookmarks(
          categoryId: 65535,
          tagId: 65535,
          limit: 10,
          offset: 0,
        );
        expect(restored.single.name, 'Original Bookmark');

        // 3. Importing a valid backup replaces DB and migrates uppercase hashes.
        final backupSourceFile = File('${tempDir.path}/backup_v6.database');
        final backupDb = await AppDatabase.initialize(backupSourceFile);
        await backupDb.customStatement(
          'DROP INDEX IF EXISTS idx_bookmarked_torrents_info_hash_nocase;',
        );
        await backupDb.customStatement('PRAGMA user_version = 6;');
        await backupDb.customUpdate(
          '''
          INSERT INTO bookmarked_torrents (
            info_hash, name, magnet, size, date, seeders, leechers,
            total_downloads, source_url, category_id
          ) VALUES (?1, 'Imported Upper', 'mag', '1 GiB', '', '1', '0', '1', NULL, 0)
          ''',
          variables: [Variable.withString(upperB32Hash)],
        );
        await AppDatabase.closeCurrent();
        final validBackupBytes = await backupSourceFile.readAsBytes();

        // Reopen original DB first, then import the v6 backup over it.
        await AppDatabase.initialize(dbFile);
        await replaceDatabaseWithBytes(
          databaseFile: dbFile,
          databaseFileData: validBackupBytes,
        );
        expect(await getAllInfoHashes(), {lowerB32Hash});
      },
    );

    test(
      'BookmarkedIhBloc normalizes hashes across load, add, and remove',
      () async {
        await AppDatabase.initialize(dbFile);
        await bookmarkATorrent(
          torrent: makeTorrent(upperHexHash),
          categoryId: 0,
        );

        final bloc = BookmarkedIhBloc();
        addTearDown(bloc.close);

        bloc.add(const BookmarkedIhEvent.loadInfoHashes());
        await expectLater(
          bloc.stream,
          emits(BookmarkedIhState.loaded(infoHashes: {lowerHexHash})),
        );

        bloc.add(const BookmarkedIhEvent.addInfoHash(infoHash: upperB32Hash));
        await expectLater(
          bloc.stream,
          emits(
            BookmarkedIhState.loaded(infoHashes: {lowerHexHash, lowerB32Hash}),
          ),
        );

        bloc.add(const BookmarkedIhEvent.addInfoHash(infoHash: mixedHexHash));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          bloc.state,
          BookmarkedIhState.loaded(infoHashes: {lowerHexHash, lowerB32Hash}),
        );

        bloc.add(const BookmarkedIhEvent.removeInfoHash(infoHash: upperHexHash));
        await expectLater(
          bloc.stream,
          emits(BookmarkedIhState.loaded(infoHashes: {lowerB32Hash})),
        );
      },
    );
  });
}
