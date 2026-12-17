import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:torrents_digger/database/get_settings_data.dart';
import 'package:torrents_digger/database/initialize.dart';
import 'package:torrents_digger/network/http_client.dart';

enum DefaultTrackers {
  allTrackers(
    'All Trackers',
    'https://ngosang.github.io/trackerslist/trackers_all.txt',
  ),
  best20Trackers(
    '20 Best Trackers',
    'https://ngosang.github.io/trackerslist/trackers_best.txt',
  ),
  allUDPTrackers(
    'All UDP Trackers',
    'https://ngosang.github.io/trackerslist/trackers_all_udp.txt',
  ),
  allHttpTrackers(
    'All Http Trackers',
    'https://ngosang.github.io/trackerslist/trackers_all_http.txt',
  ),
  allHttpsTrackers(
    'All Https Trackers',
    'https://ngosang.github.io/trackerslist/trackers_all_https.txt',
  ),
  allWSTrackers(
    'All WS Trackers',
    'https://ngosang.github.io/trackerslist/trackers_all_ws.txt',
  ),
  allI2PTrackers(
    'All I2P Trackers',
    'https://ngosang.github.io/trackerslist/trackers_all_i2p.txt',
  ),
  bestTrackersIpOnly(
    'Best IP Only Trackers',
    'https://ngosang.github.io/trackerslist/trackers_best_ip.txt',
  ),
  allTrackersIpOnly(
    'All IP Only Trackers',
    'https://ngosang.github.io/trackerslist/trackers_all_ip.txt',
  ),
  allYggdrasilTrackers(
    'All Yggdrasil Trackers',
    'https://ngosang.github.io/trackerslist/trackers_all_yggdrasil.txt',
  ),
  allYggdrasilTrackersIpOnly(
    'All Yggdrasil IP Only Trackers',
    'https://ngosang.github.io/trackerslist/trackers_all_yggdrasil_ip.txt',
  );

  final String displayName;
  final String url;

  const DefaultTrackers(this.displayName, this.url);

  static DefaultTrackers? fromIndex(int index) {
    if (index < 0 || index >= values.length) return null;
    return values[index];
  }

  String get fileName => '${displayName.toLowerCase().replaceAll(' ', '_')}.txt';

  Future<bool> downloadSingleList(File file) async {
    final response = await sendRequest(url);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Request to $url failed with status ${response.statusCode}',
      );
    }
    await file.parent.create(recursive: true);
    await file.writeAsString(response.body);
    return true;
  }
}

String _trackersString = '';

Future<String> _getTrackersDir() async {
  final cached = trackersDirPath;
  if (cached != null) return cached;
  final rootDir = await getAppRootDir();
  if (rootDir == null) {
    throw Exception('Platform Specific Root Dir Path not found in database.');
  }
  return p.join(rootDir, kTrackersListsDir);
}

Future<List<(BigInt, String)>> getAllDefaultTrackersList() async {
  return [
    for (int i = 0; i < DefaultTrackers.values.length; i++)
      (BigInt.from(i), DefaultTrackers.values[i].displayName),
  ];
}

Future<bool> loadDefaultTrackersString() async {
  final activeIndexStr = await getActiveDefaultTrackersList();
  final activeIndex = int.tryParse(activeIndexStr) ?? 0;
  final trackerType = DefaultTrackers.fromIndex(activeIndex);
  if (trackerType == null) {
    throw Exception('Invalid tracker index: $activeIndex');
  }

  final dirPath = await _getTrackersDir();
  final file = File(p.join(dirPath, trackerType.fileName));

  if (!await file.exists()) {
    try {
      await trackerType.downloadSingleList(file);
    } catch (_) {}
  }

  if (await file.exists()) {
    final content = await file.readAsString();
    final buffer = StringBuffer();
    for (final line in content.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) {
        buffer.write('&tr=');
        buffer.write(trimmed);
      }
    }
    _trackersString = buffer.toString();
  }
  return true;
}

Future<String> getProcessedMagnetLink({
  required String unprocessedMagnet,
}) async {
  return '$unprocessedMagnet$_trackersString';
}

Future<(String, int)> _updateActiveTrackers() async {
  final activeIndexStr = await getActiveDefaultTrackersList();
  final activeIndex = int.tryParse(activeIndexStr) ?? 0;
  final trackerType = DefaultTrackers.fromIndex(activeIndex);
  if (trackerType == null) {
    throw Exception('Invalid tracker index: $activeIndex');
  }

  final dirPath = await _getTrackersDir();
  final file = File(p.join(dirPath, trackerType.fileName));

  await trackerType.downloadSingleList(file);
  await loadDefaultTrackersString();

  final content = await file.readAsString();
  final count = content
      .split('\n')
      .where((line) => line.trim().isNotEmpty)
      .length;
  return (trackerType.displayName, count);
}

Future<int> _updateAllTrackers() async {
  final dirPath = await _getTrackersDir();
  int updatedCount = 0;
  Object? lastErr;

  for (final variant in DefaultTrackers.values) {
    final file = File(p.join(dirPath, variant.fileName));
    try {
      await variant.downloadSingleList(file);
      updatedCount++;
    } catch (e) {
      lastErr = e;
    }
  }

  if (updatedCount == 0) {
    if (lastErr != null) {
      throw Exception('Failed to download tracker lists: $lastErr');
    }
    throw Exception('Failed to download tracker lists.');
  }

  await loadDefaultTrackersString();
  return updatedCount;
}

Future<String> updateTrackers({required bool updateAll}) async {
  if (updateAll) {
    final count = await _updateAllTrackers();
    return 'Successfully updated $count tracker lists.';
  } else {
    final (name, count) = await _updateActiveTrackers();
    return "Successfully updated '$name' ($count trackers).";
  }
}
