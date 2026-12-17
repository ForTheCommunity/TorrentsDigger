import 'package:drift/drift.dart';
import 'package:torrents_digger/database/app_database.dart';
import 'package:torrents_digger/database/initialize.dart';

const String kDefaultAppUserAgent =
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36";

Future<String?> getASettingsKv({required String key}) async {
  final db = AppDatabase.instance;
  final row = await db
      .customSelect(
        'SELECT value FROM settings_kvs WHERE key = ?1',
        variables: [Variable.withString(key)],
      )
      .getSingleOrNull();
  if (row == null) return null;
  return row.readNullable<String>('value');
}

Future<String> insertOrUpdateKv({
  required String key,
  required String value,
}) async {
  final db = AppDatabase.instance;
  final count = await db.customUpdate(
    'INSERT OR REPLACE INTO settings_kvs (key, value) VALUES (?1, ?2)',
    variables: [Variable.withString(key), Variable.withString(value)],
  );
  return count.toString();
}

Future<Map<String, String>> getSettingsKv() async {
  final db = AppDatabase.instance;
  final rows = await db
      .customSelect('SELECT key, value FROM settings_kvs')
      .get();
  final map = <String, String>{};
  for (final row in rows) {
    final key = row.readNullable<String>('key');
    final value = row.readNullable<String>('value');
    if (key != null && value != null) {
      map[key] = value;
    }
  }
  return map;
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

Future<String?> getActiveCustomDnsResolver() async {
  final val = await getASettingsKv(key: kCustomDnsResolverKey);
  if (val == null) {
    await insertOrUpdateKv(key: kCustomDnsResolverKey, value: '0');
    return '0';
  }
  return val;
}

Future<BigInt> setActiveCustomDnsResolver({required int index}) async {
  final res = await insertOrUpdateKv(
    key: kCustomDnsResolverKey,
    value: index.toString(),
  );
  return BigInt.tryParse(res) ?? BigInt.one;
}

Future<String?> getAppRootDir() async {
  String? appRootDirPath = await getASettingsKv(key: kPlatformSpecificDirKey);
  return appRootDirPath;
}

Future<void> saveDomainCookie(String domain, String cookies) async {
  final cleanDomain = domain.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');

  await insertOrUpdateKv(key: "cf_cookie_$cleanDomain", value: cookies);
  await insertOrUpdateKv(key: "cf_cookie_www.$cleanDomain", value: cookies);
}

Future<String?> getDomainCookie(String domain) async {
  final cleanDomain = domain.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  var val = await getASettingsKv(key: "cf_cookie_$cleanDomain");
  if (val == null || val.isEmpty) {
    val = await getASettingsKv(key: "cf_cookie_www.$cleanDomain");
  }
  return val;
}

Future<void> clearDomainCookie(String domain) async {
  final cleanDomain = domain.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  await insertOrUpdateKv(key: "cf_cookie_$cleanDomain", value: "");
  await insertOrUpdateKv(key: "cf_cookie_www.$cleanDomain", value: "");
}

Future<int> clearAllCloudflareCookies() async {
  try {
    final allKv = await getSettingsKv();
    int count = 0;
    for (final key in allKv.keys) {
      if (key.startsWith('cf_cookie_')) {
        await insertOrUpdateKv(key: key, value: '');
        count++;
      }
    }
    return count;
  } catch (_) {
    return 0;
  }
}

Future<void> resetAppUserAgent() async {
  await insertOrUpdateKv(key: 'app_user_agent', value: '');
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
