import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:torrents_digger/database/app_database.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';

const String databaseFileName = "torrents_digger.database";

// Standard 16-byte SQLite 3 file header: "SQLite format 3\0"
const List<int> _sqliteHeaderMagic = <int>[
  0x53,
  0x51,
  0x4C,
  0x69,
  0x74,
  0x65,
  0x20,
  0x66,
  0x6F,
  0x72,
  0x6D,
  0x61,
  0x74,
  0x20,
  0x33,
  0x00,
];

bool isValidSqliteHeader(Uint8List bytes) {
  if (bytes.length < _sqliteHeaderMagic.length) return false;
  for (int i = 0; i < _sqliteHeaderMagic.length; i++) {
    if (bytes[i] != _sqliteHeaderMagic[i]) return false;
  }
  return true;
}

Future<void> _deleteSqliteSidecars(File dbFile) async {
  for (final suffix in const ['-wal', '-shm', '-journal']) {
    final sidecar = File('${dbFile.path}$suffix');
    if (await sidecar.exists()) {
      await sidecar.delete();
    }
  }
}

/// Validates [databaseFileData], replaces [databaseFile] cleanly without stale
/// WAL/journal sidecars, and reopens/migrates the database. If opening or
/// migrating fails, automatically restores the previous database file.
Future<void> replaceDatabaseWithBytes({
  required File databaseFile,
  required Uint8List databaseFileData,
}) async {
  if (!isValidSqliteHeader(databaseFileData)) {
    throw const FormatException(
      'Selected file is not a valid SQLite database.',
    );
  }

  await AppDatabase.closeCurrent();

  final backupFile = File('${databaseFile.path}.import_backup');
  final hadExistingDb = await databaseFile.exists();
  if (hadExistingDb) {
    await databaseFile.copy(backupFile.path);
  }

  try {
    await _deleteSqliteSidecars(databaseFile);
    await databaseFile.writeAsBytes(databaseFileData, flush: true);
    await AppDatabase.initialize(databaseFile);
    if (await backupFile.exists()) {
      await backupFile.delete();
    }
  } catch (_) {
    await AppDatabase.closeCurrent();
    try {
      await _deleteSqliteSidecars(databaseFile);
      if (hadExistingDb && await backupFile.exists()) {
        await backupFile.copy(databaseFile.path);
        await backupFile.delete();
        await AppDatabase.initialize(databaseFile);
      } else if (await databaseFile.exists()) {
        await databaseFile.delete();
      }
    } catch (_) {
      // Best-effort rollback; preserve the original import error.
    }
    rethrow;
  }
}

Future<bool> importDatabase() async {
  try {
    PlatformFile? file = await FilePicker.pickFile(
      dialogTitle: "Import Database",
    );

    if (file == null) {
      return false; // User canceled
    }

    String importedFileName = file.name;

    // Database file name should contain 'torrents_digger' and extension should be 'database'
    if (importedFileName.contains('torrents_digger') &&
        file.extension == 'database') {
      Directory databaseDir = await getApplicationSupportDirectory();
      File databaseFile = File("${databaseDir.path}/$databaseFileName");

      // Reading database file
      Uint8List databaseFileData = await file.readAsBytes();

      await replaceDatabaseWithBytes(
        databaseFile: databaseFile,
        databaseFileData: databaseFileData,
      );
      createSnackBar(message: "Database imported...", duration: 2);
      return true;
    } else {
      createSnackBar(
        message: "Invalid File Picked.\nPick a Valid Database File.",
        duration: 5,
      );
      return false;
    }
  } catch (e) {
    createSnackBar(
      message: "Unable to Import Database.\nError: ${e.toString()}",
      duration: 5,
    );
    return false;
  }
}

Future<void> exportDatabase() async {
  try {
    Directory databaseDir = await getApplicationSupportDirectory();
    File databaseFile = File("${databaseDir.path}/$databaseFileName");

    if (!await databaseFile.exists()) {
      createSnackBar(
        message: "Database file does not exist to export.",
        duration: 4,
      );
      return;
    }

    Uint8List bytes = await databaseFile.readAsBytes();

    Uri? result = await FilePicker.saveFile(
      dialogTitle: "Export Database",
      fileName: databaseFileName,
      bytes: bytes,
    );

    if (result != null) {
      createSnackBar(
        message: "Database File Exported.",
        duration: 3,
      );
    }
  } catch (e) {
    createSnackBar(
      message: "Failed To Export Database File !!!\nError : ${e.toString()}",
      duration: 5,
    );
  }
}
