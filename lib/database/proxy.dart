import 'package:drift/drift.dart';
import 'package:torrents_digger/database/app_database.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';

Future<List<(int, String)>> getSupportedProxyDetails() async {
  return const [
    (0, "NONE"),
    (1, "HTTP"),
    (2, "HTTPS"),
    (3, "SOCKS4"),
    (4, "SOCKS5"),
  ];
}

Future<BigInt> saveProxyApi({required Proxy proxyData}) async {
  final db = AppDatabase.instance;
  final countRow = await db
      .customSelect('SELECT COUNT(*) AS cnt FROM proxy_table')
      .getSingle();
  final count = countRow.read<int>('cnt');
  if (count == 0) {
    final inserted = await db.customUpdate(
      '''
      INSERT INTO proxy_table (
        proxy_name,
        proxy_type,
        proxy_server_ip,
        proxy_server_port,
        proxy_username,
        proxy_password
      ) VALUES (?1, ?2, ?3, ?4, ?5, ?6)
      ''',
      variables: [
        Variable.withString(proxyData.proxyName),
        Variable.withString(proxyData.proxyType),
        Variable.withString(proxyData.proxyServerIp),
        Variable.withString(proxyData.proxyServerPort),
        Variable<String>(proxyData.proxyUsername),
        Variable<String>(proxyData.proxyPassword),
      ],
    );
    return BigInt.from(inserted);
  } else {
    throw Exception('Only one proxy configuration can be saved at a time.');
  }
}

Future<Proxy?> getSavedProxy() async {
  final db = AppDatabase.instance;
  final row = await db.customSelect('''
        SELECT id, proxy_name, proxy_type, proxy_server_ip, proxy_server_port, proxy_username, proxy_password
        FROM proxy_table
        LIMIT 1
      ''').getSingleOrNull();

  if (row == null) return null;

  return Proxy(
    id: row.read<int>('id'),
    proxyName: row.read<String>('proxy_name'),
    proxyType: row.read<String>('proxy_type'),
    proxyServerIp: row.read<String>('proxy_server_ip'),
    proxyServerPort: row.read<String>('proxy_server_port'),
    proxyUsername: row.readNullable<String>('proxy_username'),
    proxyPassword: row.readNullable<String>('proxy_password'),
  );
}

Future<BigInt> deleteProxy({required int proxyId}) async {
  final db = AppDatabase.instance;
  final deleted = await db.customUpdate(
    'DELETE FROM proxy_table WHERE id = ?1',
    variables: [Variable.withInt(proxyId)],
  );
  return BigInt.from(deleted);
}

Future<Proxy?> getSavedProxyData() async {
  try {
    var savedProxy = await getSavedProxy();
    return savedProxy;
  } catch (e) {
    createSnackBar(message: "Error : ${e.toString()}", duration: 5);
    rethrow;
  }
}

Future<BigInt> saveProxy({required Proxy proxyData}) async {
  try {
    var result = await saveProxyApi(proxyData: proxyData);
    return result;
  } catch (e) {
    createSnackBar(message: "Error : ${e.toString()}", duration: 5);
    rethrow;
  }
}

Future<List<(int, String)>> getSupportedProxyData() async {
  try {
    var allSupportedProxies = await getSupportedProxyDetails();
    return allSupportedProxies;
  } catch (e) {
    createSnackBar(message: "Error : ${e.toString()}", duration: 5);
    rethrow;
  }
}

Future<BigInt> removeProxy(int proxyId) async {
  try {
    var result = await deleteProxy(proxyId: proxyId);
    return result;
  } catch (e) {
    createSnackBar(message: "Error : ${e.toString()}", duration: 5);
    rethrow;
  }
}
