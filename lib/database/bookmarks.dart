import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:torrents_digger/database/app_database.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/sources/info_hash.dart';

Torrent _rowToTorrent(QueryRow row) {
  return Torrent(
    infoHash: normalizeInfoHash(row.read<String>('info_hash')),
    name: row.readNullable<String>('name') ?? '',
    magnet: row.readNullable<String>('magnet') ?? '',
    size: row.readNullable<String>('size') ?? '',
    date: row.readNullable<String>('date') ?? '',
    seeders: row.readNullable<String>('seeders') ?? '',
    leechers: row.readNullable<String>('leechers') ?? '',
    totalDownloads: row.readNullable<String>('total_downloads') ?? '',
    sourceUrl: row.readNullable<String>('source_url'),
  );
}

bool _isUniqueConstraintError(Object error) {
  final msg = error.toString().toLowerCase();
  return msg.contains('unique') || msg.contains('constraint');
}

Future<BigInt> bookmarkATorrent({
  required Torrent torrent,
  required int categoryId,
}) async {
  final db = AppDatabase.instance;
  final normalizedHash = normalizeInfoHash(torrent.infoHash);
  try {
    final count = await db.customUpdate(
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
        Variable.withString(normalizedHash),
        Variable.withString(torrent.name),
        Variable.withString(torrent.magnet),
        Variable.withString(torrent.size),
        Variable.withString(torrent.date),
        Variable.withString(torrent.seeders),
        Variable.withString(torrent.leechers),
        Variable.withString(torrent.totalDownloads),
        Variable<String>(torrent.sourceUrl),
        Variable.withInt(categoryId),
      ],
    );
    return BigInt.from(count);
  } catch (err) {
    if (_isUniqueConstraintError(err)) {
      throw Exception(
        "Torrent with Info Hash : '$normalizedHash' Already Exists",
      );
    }
    rethrow;
  }
}

Future<BigInt> torrentBookmark(Torrent torrent, int categoryId) async {
  return await bookmarkATorrent(torrent: torrent, categoryId: categoryId);
}

Future<void> insertBookmarkManually({
  required Torrent torrent,
  required int categoryId,
  required List<int> tagIds,
}) async {
  final db = AppDatabase.instance;
  final normalizedHash = normalizeInfoHash(torrent.infoHash);
  await db.transaction(() async {
    try {
      await db.customUpdate(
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
          Variable.withString(normalizedHash),
          Variable.withString(torrent.name),
          Variable.withString(torrent.magnet),
          Variable.withString(torrent.size),
          Variable.withString(torrent.date),
          Variable.withString(torrent.seeders),
          Variable.withString(torrent.leechers),
          Variable.withString(torrent.totalDownloads),
          Variable<String>(torrent.sourceUrl),
          Variable.withInt(categoryId),
        ],
      );
    } catch (err) {
      if (_isUniqueConstraintError(err)) {
        throw Exception(
          "Torrent with Info Hash : '$normalizedHash' Already Exists",
        );
      }
      throw Exception("Database error: $err");
    }

    for (final tagId in tagIds) {
      try {
        await db.customUpdate(
          'INSERT OR IGNORE INTO torrent_tags (info_hash, tag_id) VALUES (?1, ?2)',
          variables: [
            Variable.withString(normalizedHash),
            Variable.withInt(tagId),
          ],
        );
      } catch (err) {
        throw Exception("Failed to bind tag ID $tagId: $err");
      }
    }
  });
}

Future<void> bookmarkTorrentManually({
  required String torrentName,
  required String infoHash,
  required String magnetLink,
  required String torrentSize,
  required String creationDate,
  required String seeders,
  required String leechers,
  required String totalDownloads,
  required String? sourceUrl,
  required int categoryId,
  required List<int> tagIds,
}) async {
  return await insertBookmarkManually(
    torrent: Torrent(
      infoHash: normalizeInfoHash(infoHash),
      name: torrentName,
      magnet: magnetLink,
      size: torrentSize,
      date: creationDate,
      seeders: seeders,
      leechers: leechers,
      totalDownloads: totalDownloads,
      sourceUrl: sourceUrl,
    ),
    categoryId: categoryId,
    tagIds: tagIds,
  );
}

Future<bool> removeBookmark({required String infoHash}) async {
  final db = AppDatabase.instance;
  final normalizedHash = normalizeInfoHash(infoHash);
  final deleted = await db.customUpdate(
    'DELETE FROM bookmarked_torrents WHERE LOWER(TRIM(info_hash)) = ?1',
    variables: [Variable.withString(normalizedHash)],
  );
  return deleted > 0;
}

Future<bool> removeABookmark({required String infoHash}) async {
  return await removeBookmark(infoHash: infoHash);
}

Future<List<Torrent>> getBookmarks({
  required int categoryId,
  required int tagId,
  required int limit,
  required int offset,
}) async {
  final db = AppDatabase.instance;
  late final String query;
  late final List<Variable> vars;

  if (categoryId == 65535 && tagId == 65535) {
    query = '''
      SELECT * FROM bookmarked_torrents
      LIMIT ?1 OFFSET ?2
    ''';
    vars = [Variable.withInt(limit), Variable.withInt(offset)];
  } else if (categoryId == 65535) {
    query = '''
      SELECT b.* FROM bookmarked_torrents b
      INNER JOIN torrent_tags tt ON b.info_hash = tt.info_hash
      WHERE tt.tag_id = ?1
      LIMIT ?2 OFFSET ?3
    ''';
    vars = [
      Variable.withInt(tagId),
      Variable.withInt(limit),
      Variable.withInt(offset),
    ];
  } else if (tagId == 65535) {
    query = '''
      SELECT * FROM bookmarked_torrents
      WHERE category_id = ?1
      LIMIT ?2 OFFSET ?3
    ''';
    vars = [
      Variable.withInt(categoryId),
      Variable.withInt(limit),
      Variable.withInt(offset),
    ];
  } else {
    query = '''
      SELECT b.* FROM bookmarked_torrents b
      INNER JOIN torrent_tags tt ON b.info_hash = tt.info_hash
      WHERE b.category_id = ?1 AND tt.tag_id = ?2
      LIMIT ?3 OFFSET ?4
    ''';
    vars = [
      Variable.withInt(categoryId),
      Variable.withInt(tagId),
      Variable.withInt(limit),
      Variable.withInt(offset),
    ];
  }

  final rows = await db.customSelect(query, variables: vars).get();
  return rows.map(_rowToTorrent).toList();
}

Future<Set<String>> getAllInfoHashes() async {
  final db = AppDatabase.instance;
  final rows = await db
      .customSelect('SELECT info_hash FROM bookmarked_torrents')
      .get();
  return rows.map((r) => normalizeInfoHash(r.read<String>('info_hash'))).toSet();
}

Future<List<Torrent>> searchBookmarks({required String text}) async {
  final db = AppDatabase.instance;
  final pattern = '%$text%';
  final rows = await db
      .customSelect(
        '''
        SELECT * FROM bookmarked_torrents
        WHERE (name LIKE ?1 OR info_hash LIKE ?1)
        ''',
        variables: [Variable.withString(pattern)],
      )
      .get();
  return rows.map(_rowToTorrent).toList();
}

Future<List<BookmarkCategory>> getCategories() async {
  final db = AppDatabase.instance;
  final rows = await db
      .customSelect('SELECT id, name FROM bookmark_categories')
      .get();
  return rows
      .map(
        (r) => BookmarkCategory(
          id: r.read<int>('id'),
          name: r.read<String>('name'),
        ),
      )
      .toList();
}

Future<void> createBookmarkCategory({required String categoryName}) async {
  final db = AppDatabase.instance;
  try {
    await db.customUpdate(
      'INSERT INTO bookmark_categories (name) VALUES (?1)',
      variables: [Variable.withString(categoryName)],
    );
  } catch (err) {
    if (_isUniqueConstraintError(err)) {
      throw Exception("Category '$categoryName' Already Exists");
    }
    throw Exception("Database error: $err");
  }
}

Future<void> renameBookmarkCategory({
  required int categoryId,
  required String oldCategoryName,
  required String newCategoryName,
}) async {
  final db = AppDatabase.instance;
  try {
    await db.customUpdate(
      'UPDATE bookmark_categories SET name = ?1 WHERE id = ?2 AND name = ?3',
      variables: [
        Variable.withString(newCategoryName),
        Variable.withInt(categoryId),
        Variable.withString(oldCategoryName),
      ],
    );
  } catch (err) {
    if (_isUniqueConstraintError(err)) {
      throw Exception("Category '$newCategoryName' Already Exists");
    }
    throw Exception("Database error: $err");
  }
}

Future<void> deleteBookmarkCategory({required int categoryId}) async {
  if (categoryId == 0) {
    throw Exception("Cannot delete Uncategorized category");
  }

  final db = AppDatabase.instance;
  await db.transaction(() async {
    await db.customUpdate(
      'DELETE FROM bookmarked_torrents WHERE category_id = ?1',
      variables: [Variable.withInt(categoryId)],
    );
    await db.customUpdate(
      'DELETE FROM bookmark_categories WHERE id = ?1',
      variables: [Variable.withInt(categoryId)],
    );
  });
}

Future<void> changeBookmarkCategory({
  required String infoHash,
  required int categoryId,
}) async {
  final db = AppDatabase.instance;
  final normalizedHash = normalizeInfoHash(infoHash);
  await db.customUpdate(
    'UPDATE bookmarked_torrents SET category_id = ?1 WHERE LOWER(TRIM(info_hash)) = ?2',
    variables: [
      Variable.withInt(categoryId),
      Variable.withString(normalizedHash),
    ],
  );
}

Future<int?> getCategoryIdFromIH({required String infoHash}) async {
  final db = AppDatabase.instance;
  final normalizedHash = normalizeInfoHash(infoHash);
  final row = await db
      .customSelect(
        'SELECT category_id FROM bookmarked_torrents WHERE LOWER(TRIM(info_hash)) = ?1 LIMIT 1',
        variables: [Variable.withString(normalizedHash)],
      )
      .getSingleOrNull();
  return row?.readNullable<int>('category_id');
}

Future<int?> getCategoryID({required String infoHash}) async {
  return await getCategoryIdFromIH(infoHash: infoHash);
}

Future<List<BookmarkTag>> getBookmarksTags() async {
  final db = AppDatabase.instance;
  final rows = await db
      .customSelect('SELECT id, name FROM bookmark_tags')
      .get();
  return rows
      .map(
        (r) => BookmarkTag(id: r.read<int>('id'), name: r.read<String>('name')),
      )
      .toList();
}

Future<List<BookmarkTag>> getAllTags() async {
  return await getBookmarksTags();
}

Future<void> createBookmarksTag({required String tagName}) async {
  final db = AppDatabase.instance;
  try {
    await db.customUpdate(
      'INSERT INTO bookmark_tags (name) VALUES (?1)',
      variables: [Variable.withString(tagName)],
    );
  } catch (err) {
    if (_isUniqueConstraintError(err)) {
      throw Exception("Tag '$tagName' Already Exists");
    }
    throw Exception("Database error: $err");
  }
}

Future<void> renameBookmarksTag({
  required int tagId,
  required String oldTagName,
  required String newTagName,
}) async {
  final db = AppDatabase.instance;
  try {
    await db.customUpdate(
      'UPDATE bookmark_tags SET name = ?1 WHERE id = ?2 AND name = ?3',
      variables: [
        Variable.withString(newTagName),
        Variable.withInt(tagId),
        Variable.withString(oldTagName),
      ],
    );
  } catch (err) {
    if (_isUniqueConstraintError(err)) {
      throw Exception("Tag '$newTagName' Already Exists");
    }
    throw Exception("Database error: $err");
  }
}

Future<void> deleteBookmarksTag({required int tagId}) async {
  final db = AppDatabase.instance;
  await db.customUpdate(
    'DELETE FROM bookmark_tags WHERE id = ?1',
    variables: [Variable.withInt(tagId)],
  );
}

Future<void> removeTag({required String infoHash, required int tagId}) async {
  final db = AppDatabase.instance;
  final normalizedHash = normalizeInfoHash(infoHash);
  await db.customUpdate(
    'DELETE FROM torrent_tags WHERE LOWER(TRIM(info_hash)) = ?1 AND tag_id = ?2',
    variables: [Variable.withString(normalizedHash), Variable.withInt(tagId)],
  );
}

Future<Uint16List> getTagsOfTorrent({required String infoHash}) async {
  final db = AppDatabase.instance;
  final normalizedHash = normalizeInfoHash(infoHash);
  final rows = await db
      .customSelect(
        'SELECT DISTINCT tag_id FROM torrent_tags WHERE LOWER(TRIM(info_hash)) = ?1',
        variables: [Variable.withString(normalizedHash)],
      )
      .get();
  final list = rows.map((r) => r.read<int>('tag_id')).toList();
  return Uint16List.fromList(list);
}

Future<Uint16List> getAllTagsOfaTorrent({required String infoHash}) async {
  return await getTagsOfTorrent(infoHash: infoHash);
}

Future<void> updateTorrentTags({
  required String infoHash,
  required List<int> tagIds,
}) async {
  final db = AppDatabase.instance;
  final normalizedHash = normalizeInfoHash(infoHash);
  await db.transaction(() async {
    await db.customUpdate(
      'DELETE FROM torrent_tags WHERE LOWER(TRIM(info_hash)) = ?1',
      variables: [Variable.withString(normalizedHash)],
    );
    for (final tagId in tagIds.toSet()) {
      await db.customUpdate(
        'INSERT OR IGNORE INTO torrent_tags (info_hash, tag_id) VALUES (?1, ?2)',
        variables: [
          Variable.withString(normalizedHash),
          Variable.withInt(tagId),
        ],
      );
    }
  });
}

Future<void> updateBookmarkTags({
  required String infoHash,
  required List<int> tagIds,
}) async {
  await updateTorrentTags(infoHash: infoHash, tagIds: tagIds);
}

Future<BookmarksStats> getBookmarksStats() async {
  final db = AppDatabase.instance;
  final categories = await getCategories();
  final categoriesStats = <CategoryStats>[];

  for (final cat in categories) {
    final countRow = await db
        .customSelect(
          'SELECT COUNT(*) AS cnt FROM bookmarked_torrents WHERE category_id = ?1',
          variables: [Variable.withInt(cat.id)],
        )
        .getSingle();
    final count = countRow.read<int>('cnt');

    final sizeRows = await db
        .customSelect(
          'SELECT size FROM bookmarked_torrents WHERE category_id = ?1',
          variables: [Variable.withInt(cat.id)],
        )
        .get();
    final totalBytes = _sumSizes(
      sizeRows.map((r) => r.readNullable<String>('size') ?? ''),
    );

    categoriesStats.add(
      CategoryStats(
        category: cat,
        categoryTotalCount: count,
        categoryTotalSize: _formatStatsSize(totalBytes),
      ),
    );
  }

  final tags = await getBookmarksTags();
  final tagsStats = <TagStats>[];

  for (final tag in tags) {
    final countRow = await db
        .customSelect(
          'SELECT COUNT(*) AS cnt FROM torrent_tags WHERE tag_id = ?1',
          variables: [Variable.withInt(tag.id)],
        )
        .getSingle();
    final count = countRow.read<int>('cnt');

    final sizeRows = await db
        .customSelect(
          '''
          SELECT b.size FROM bookmarked_torrents b
          INNER JOIN torrent_tags tt ON b.info_hash = tt.info_hash
          WHERE tt.tag_id = ?1
          ''',
          variables: [Variable.withInt(tag.id)],
        )
        .get();
    final totalBytes = _sumSizes(
      sizeRows.map((r) => r.readNullable<String>('size') ?? ''),
    );

    tagsStats.add(
      TagStats(
        tag: tag,
        tagTotalCount: count,
        tagTotalSize: _formatStatsSize(totalBytes),
      ),
    );
  }

  final totalCountRow = await db
      .customSelect('SELECT COUNT(*) AS cnt FROM bookmarked_torrents')
      .getSingle();
  final totalCount = totalCountRow.read<int>('cnt');

  final allSizeRows = await db
      .customSelect('SELECT size FROM bookmarked_torrents')
      .get();
  final globalBytes = _sumSizes(
    allSizeRows.map((r) => r.readNullable<String>('size') ?? ''),
  );

  return BookmarksStats(
    categoriesStats: categoriesStats,
    tagsStats: tagsStats,
    globalStats: GlobalStats(
      totalTorrentsCount: totalCount,
      totalTorrentsSize: _formatStatsSize(globalBytes),
    ),
  );
}

int _sumSizes(Iterable<String> sizes) {
  var total = 0;
  for (final s in sizes) {
    final parsed = _parseStatsSize(s);
    if (parsed != null) {
      total += parsed;
    }
  }
  return total;
}

int? _parseStatsSize(String sizeStr) {
  final trimmed = sizeStr.trim();
  if (trimmed.isEmpty) return null;

  int unitStart = trimmed.length;
  for (int i = 0; i < trimmed.length; i++) {
    final code = trimmed.codeUnitAt(i);
    final isDigit = code >= 48 && code <= 57;
    final isDot = code == 46;
    if (!isDigit && !isDot) {
      unitStart = i;
      break;
    }
  }

  final valuePart = trimmed.substring(0, unitStart).trim();
  final unitPart = trimmed.substring(unitStart).trim().toUpperCase();

  final value = double.tryParse(valuePart);
  if (value == null) return null;

  final int multiplier;
  switch (unitPart) {
    case 'B':
      multiplier = 1;
    case 'KB':
    case 'KIB':
      multiplier = 1024;
    case 'MB':
    case 'MIB':
      multiplier = 1024 * 1024;
    case 'GB':
    case 'GIB':
      multiplier = 1024 * 1024 * 1024;
    case 'TB':
    case 'TIB':
      multiplier = 1024 * 1024 * 1024 * 1024;
    default:
      return null;
  }

  return (value * multiplier).round();
}

String _formatStatsSize(int bytes) {
  const int kb = 1024;
  const int mb = 1024 * kb;
  const int gb = 1024 * mb;
  const int tb = 1024 * gb;

  if (bytes >= tb) {
    return '${(bytes / tb).toStringAsFixed(2)} TiB';
  } else if (bytes >= gb) {
    return '${(bytes / gb).toStringAsFixed(2)} GiB';
  } else if (bytes >= mb) {
    return '${(bytes / mb).toStringAsFixed(2)} MiB';
  } else if (bytes >= kb) {
    return '${(bytes / kb).toStringAsFixed(2)} KiB';
  } else {
    return '$bytes B';
  }
}
