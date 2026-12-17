import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:torrents_digger/database/app_database.dart';
import 'package:torrents_digger/database/get_settings_data.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';

const String kDatabaseName = 'torrents_digger.database';
const String kTrackersListsDir = 'trackers';
const String kHydrationDir = 'hydration';
const String kExtensionsDir = 'extensions';
const String kPlatformSpecificDirKey = 'app_root_dir';
const String kActiveTrackersListKey = 'active_trackers_list';
const String kCustomDnsResolverKey = 'custom_dns_resolver';

String? _trackersDirPath;
String? _extensionsDirPath;

String? get trackersDirPath => _trackersDirPath;
String? get extensionsDirPath => _extensionsDirPath;

Future<Directory> resolvePlatformSpecificDir() async {
  Directory platformSpecificAppDataDir;

  if (Platform.isLinux) {
    // ignore: non_constant_identifier_names
    var XDGDatadir = await (await getApplicationSupportDirectory()).create(
      recursive: true,
    );
    platformSpecificAppDataDir = XDGDatadir;
  } else if (Platform.isAndroid) {
    // fix new db path.
    // path of database is changed from Version 1.2.1.
    await fixDatabase();
    platformSpecificAppDataDir = await getApplicationSupportDirectory();
    await platformSpecificAppDataDir.create(recursive: true);
  } else if (Platform.isWindows) {
    platformSpecificAppDataDir = await getApplicationSupportDirectory();
    await platformSpecificAppDataDir.create(recursive: true);
  } else {
    throw UnsupportedError('Unsupported platform');
  }

  return platformSpecificAppDataDir;
}

Future<void> initializeDatabase() async {
  Directory dataDir = await resolvePlatformSpecificDir();

  try {
    await initializeTorrentsDiggerDatabase(dataDirPath: dataDir.path);
  } catch (e) {
    createSnackBar(message: "Error : $e", duration: 5);
  }
}

Future<void> initializeTorrentsDiggerDatabase({
  required String dataDirPath,
}) async {
  final rootDir = Directory(dataDirPath);

  // creating essential dirs.
  await Directory(
    p.join(dataDirPath, kTrackersListsDir),
  ).create(recursive: true);
  await Directory(p.join(dataDirPath, kHydrationDir)).create(recursive: true);
  final extensionsDir = p.join(dataDirPath, kExtensionsDir);
  await Directory(extensionsDir).create(recursive: true);
  _extensionsDirPath = extensionsDir;
  await rootDir.create(recursive: true);

  final dbFile = File(p.join(dataDirPath, kDatabaseName));
  await AppDatabase.initialize(dbFile);

  // inserting plaform specific data dir path in Key-Value Store.
  await insertOrUpdateKv(key: kPlatformSpecificDirKey, value: dataDirPath);
}

// fixing database for android..
Future<void> fixDatabase() async {
  // Old App Root Path
  Directory oldAppRootPath = await getApplicationDocumentsDirectory();
  String oldDBPath =
      "${oldAppRootPath.path}/.torrents_digger/torrents_digger.database";

  // New App Root Path
  Directory newAppRootPath = await getApplicationSupportDirectory();
  String newDBPath = "${newAppRootPath.path}/torrents_digger.database";

  // if db is in old path and if new db path is empty
  // then moving old db to new path...
  if (await File(oldDBPath).exists() && !await File(newDBPath).exists()) {
    // creating new path (Fail Safe)
    newAppRootPath.create(recursive: true);
    // copying db to new path
    await File(oldDBPath).copy(newDBPath);
  }
}

Future<void> tryMigrateDatabase2Latest() async {
  try {
    await AppDatabase.reopenAndMigrate();
  } catch (e) {
    createSnackBar(message: "Error : ${e.toString()}", duration: 10);
  }
}
