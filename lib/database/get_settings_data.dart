import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:torrents_digger/database/initialize.dart';

const String kDefaultAppUserAgent =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36";

class _JsonKvStore {
  final Future<File> Function() _resolveFile;
  Future<Map<String, String>>? _loadFuture;
  Future<void> _writeQueue = Future.value();

  _JsonKvStore(this._resolveFile);

  Future<Map<String, String>> _load() {
    return _loadFuture ??= _readFromDisk();
  }

  Future<Map<String, String>> _readFromDisk() async {
    final file = await _resolveFile();
    final map = <String, String>{};
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          decoded.forEach((key, value) {
            if (key != null && value != null) {
              map[key.toString()] = value.toString();
            }
          });
        }
      } catch (_) {}
    }
    return map;
  }

  Future<void> _persist(Map<String, String> snapshot) {
    final encoded = const JsonEncoder.withIndent('  ').convert(snapshot);
    _writeQueue = _writeQueue
        .catchError((_) {})
        .then((_) async {
          final file = await _resolveFile();
          if (!await file.parent.exists()) {
            await file.parent.create(recursive: true);
          }
          await file.writeAsString(encoded);
        });
    return _writeQueue;
  }

  Future<String?> get(String key) async {
    final map = await _load();
    return map[key];
  }

  Future<void> set(String key, String value) async {
    final map = await _load();
    map[key] = value;
    await _persist(Map<String, String>.from(map));
  }

  Future<bool> remove(String key) async {
    final map = await _load();
    final existed = map.remove(key) != null;
    if (existed) {
      await _persist(Map<String, String>.from(map));
    }
    return existed;
  }

  Future<int> removeAll() async {
    final map = await _load();
    final count = map.length;
    if (count > 0) {
      map.clear();
      await _persist(const {});
    }
    return count;
  }

  Future<Map<String, String>> getAll() async {
    final map = await _load();
    return Map<String, String>.from(map);
  }
}

final _JsonKvStore _settingsStore = _JsonKvStore(() async {
  final rootDir = appRootDirPath ?? (await resolvePlatformSpecificDir()).path;
  return File(p.join(rootDir, 'settings.json'));
});

final _JsonKvStore _cookiesStore = _JsonKvStore(() async {
  final cacheDir = await getApplicationCacheDirectory();
  return File(p.join(cacheDir.path, 'cf_cookies.json'));
});

Future<String?> getASettingsKv({required String key}) async {
  return await _settingsStore.get(key);
}

Future<String> insertOrUpdateKv({
  required String key,
  required String value,
}) async {
  await _settingsStore.set(key, value);
  return '1';
}

Future<Map<String, String>> getSettingsKv() async {
  return await _settingsStore.getAll();
}

Future<BigInt> setDefaultTrackersList({required int index}) async {
  final res = await insertOrUpdateKv(
    key: kActiveTrackersListKey,
    value: index.toString(),
  );
  return BigInt.tryParse(res) ?? BigInt.one;
}

Future<String> getActiveDefaultTrackersList() async {
  final val = await getASettingsKv(key: kActiveTrackersListKey);
  if (val == null) {
    await insertOrUpdateKv(key: kActiveTrackersListKey, value: '0');
    return '0';
  }
  return val;
}

Future<String?> getAppRootDir() async {
  return appRootDirPath ?? (await resolvePlatformSpecificDir()).path;
}

Future<void> saveDomainCookie(String domain, String cookies) async {
  final cleanDomain = domain.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  await _cookiesStore.set("cf_cookie_$cleanDomain", cookies);
  await _cookiesStore.set("cf_cookie_www.$cleanDomain", cookies);
}

Future<String?> getDomainCookie(String domain) async {
  final cleanDomain = domain.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  var val = await _cookiesStore.get("cf_cookie_$cleanDomain");
  if (val == null || val.isEmpty) {
    val = await _cookiesStore.get("cf_cookie_www.$cleanDomain");
  }
  return val;
}

Future<void> clearDomainCookie(String domain) async {
  final cleanDomain = domain.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  await _cookiesStore.remove("cf_cookie_$cleanDomain");
  await _cookiesStore.remove("cf_cookie_www.$cleanDomain");
}

Future<int> clearAllCloudflareCookies() async {
  try {
    return await _cookiesStore.removeAll();
  } catch (_) {
    return 0;
  }
}

Future<void> resetAppUserAgent() async {
  await _settingsStore.remove('app_user_agent');
}

Future<void> setAppUserAgent(String ua) async {
  await insertOrUpdateKv(key: "app_user_agent", value: ua);
}

Future<String> getAppUserAgent() async {
  final customUa = await getASettingsKv(key: "app_user_agent");
  if (customUa != null && customUa.trim().isNotEmpty) {
    return customUa;
  }
  return kDefaultAppUserAgent;
}

Future<void> setUseInAppBrowser(bool value) async {
  await insertOrUpdateKv(
    key: "use_in_app_browser",
    value: value ? "true" : "false",
  );
}

Future<bool> getUseInAppBrowser() async {
  final val = await getASettingsKv(key: "use_in_app_browser");
  if (val == null || val.trim().isEmpty) {
    return true;
  }
  return val == "true" || val == "1";
}

Future<void> setAutoCheckUpdates(bool value) async {
  await insertOrUpdateKv(
    key: "auto_check_updates",
    value: value ? "true" : "false",
  );
}

Future<bool> getAutoCheckUpdates() async {
  final val = await getASettingsKv(key: "auto_check_updates");
  if (val == null || val.trim().isEmpty) {
    return true;
  }
  return val == "true" || val == "1";
}

Future<void> setAutoUpdateExtensions(bool value) async {
  await insertOrUpdateKv(
    key: "auto_update_extensions",
    value: value ? "true" : "false",
  );
}

Future<bool> getAutoUpdateExtensions() async {
  final val = await getASettingsKv(key: "auto_update_extensions");
  if (val == null || val.trim().isEmpty) {
    return true;
  }
  return val == "true" || val == "1";
}

Future<void> setDeveloperMode(bool value) async {
  await insertOrUpdateKv(
    key: "developer_mode",
    value: value ? "true" : "false",
  );
}

Future<bool> getDeveloperMode() async {
  final val = await getASettingsKv(key: "developer_mode");
  if (val == null || val.trim().isEmpty) {
    return false;
  }
  return val == "true" || val == "1";
}
