import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:torrents_digger/database/get_settings_data.dart';
import 'package:torrents_digger/database/initialize.dart';

class DebugLogEntry {
  final String id;
  final String type; // 'http' or 'extension'
  final String timestamp;
  final String title;
  final String? method;
  final String? url;
  final String? finalUrl;
  final int? statusCode;
  final int durationMs;
  final String? error;
  final String? contentType;
  final int bodyBytes;
  final String? bodyFilePath;
  final String metaFilePath;
  final Map<String, String> requestHeaders;
  final Map<String, String> responseHeaders;
  final String? requestBody;
  final Map<String, dynamic> extra;

  const DebugLogEntry({
    required this.id,
    required this.type,
    required this.timestamp,
    required this.title,
    this.method,
    this.url,
    this.finalUrl,
    this.statusCode,
    required this.durationMs,
    this.error,
    this.contentType,
    required this.bodyBytes,
    this.bodyFilePath,
    required this.metaFilePath,
    this.requestHeaders = const {},
    this.responseHeaders = const {},
    this.requestBody,
    this.extra = const {},
  });

  factory DebugLogEntry.fromJson(
    Map<String, dynamic> json, {
    required String metaFilePath,
    required String dirPath,
  }) {
    final bodyFileName = json['bodyFile']?.toString();
    return DebugLogEntry(
      id: json['id']?.toString() ?? p.basename(metaFilePath),
      type: json['type']?.toString() ?? 'http',
      timestamp: json['timestamp']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      method: json['method']?.toString(),
      url: json['url']?.toString(),
      finalUrl: json['finalUrl']?.toString(),
      statusCode: (json['statusCode'] as num?)?.toInt(),
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      error: json['error']?.toString(),
      contentType: json['contentType']?.toString(),
      bodyBytes: (json['bodyBytes'] as num?)?.toInt() ?? 0,
      bodyFilePath: (bodyFileName != null && bodyFileName.isNotEmpty)
          ? p.join(dirPath, bodyFileName)
          : null,
      metaFilePath: metaFilePath,
      requestHeaders: _toStringMap(json['requestHeaders']),
      responseHeaders: _toStringMap(json['responseHeaders']),
      requestBody: json['requestBody']?.toString(),
      extra: json['extra'] is Map
          ? Map<String, dynamic>.from(json['extra'] as Map)
          : const {},
    );
  }

  static Map<String, String> _toStringMap(dynamic raw) {
    if (raw is! Map) return const {};
    return raw.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
  }
}

class DeveloperDebugLogger {
  DeveloperDebugLogger._();
  static final DeveloperDebugLogger instance = DeveloperDebugLogger._();

  static const int _maxEntries = 100;
  static const Set<String> _sensitiveHeaders = {
    'cookie',
    'set-cookie',
    'authorization',
    'proxy-authorization',
  };

  int _seq = 0;

  Future<Directory> getDebugDir() async {
    final cached = developerDebugDirPath;
    final dirPath = cached ??
        p.join((await resolvePlatformSpecificDir()).path, kDeveloperDebugDir);
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> logHttp({
    required String method,
    required String url,
    String? finalUrl,
    int? statusCode,
    required int durationMs,
    Map<String, String> requestHeaders = const {},
    Map<String, String> responseHeaders = const {},
    String? requestBody,
    String? responseBody,
    String? error,
  }) async {
    try {
      if (!await getDeveloperMode()) return;
      final dir = await getDebugDir();
      final now = DateTime.now().toUtc();
      final seq = (++_seq).toString().padLeft(3, '0');
      final uri = Uri.tryParse(url);
      final host = _sanitize(uri?.host.isNotEmpty == true ? uri!.host : 'http');
      final statusTag = statusCode?.toString() ?? 'ERR';
      final stamp = _fileStamp(now);
      final stem = '${stamp}_${seq}_${host}_${_sanitize(method)}_$statusTag';

      final contentType =
          responseHeaders['content-type'] ?? responseHeaders['Content-Type'];
      String? bodyFileName;
      int bodyBytes = 0;
      if (responseBody != null && responseBody.isNotEmpty) {
        final ext = _inferExtension(contentType, uri?.path ?? '');
        bodyFileName = '$stem.$ext';
        final encoded = utf8.encode(responseBody);
        bodyBytes = encoded.length;
        await File(p.join(dir.path, bodyFileName)).writeAsBytes(encoded);
      }

      final meta = <String, dynamic>{
        'id': stem,
        'type': 'http',
        'timestamp': now.toIso8601String(),
        'title': uri != null
            ? '${uri.host}${uri.path.isEmpty ? '/' : uri.path}${uri.hasQuery ? '?${uri.query}' : ''}'
            : url,
        'method': method,
        'url': url,
        'finalUrl': finalUrl,
        'statusCode': statusCode,
        'durationMs': durationMs,
        'contentType': contentType,
        'bodyFile': bodyFileName,
        'bodyBytes': bodyBytes,
        'error': error,
        'requestHeaders': _redactHeaders(requestHeaders),
        'responseHeaders': _redactHeaders(responseHeaders),
        if (requestBody != null && requestBody.isNotEmpty)
          'requestBody': requestBody,
      };

      await File(
        p.join(dir.path, '$stem.meta.json'),
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(meta));

      await _pruneIfNeeded(dir);
    } catch (_) {
      // Never break app networking because of debug logging.
    }
  }

  Future<void> logExtension({
    required String sourceKey,
    required String action,
    required bool ok,
    required int durationMs,
    int? torrentCount,
    String? error,
  }) async {
    try {
      if (!await getDeveloperMode()) return;
      final dir = await getDebugDir();
      final now = DateTime.now().toUtc();
      final seq = (++_seq).toString().padLeft(3, '0');
      final stamp = _fileStamp(now);
      final statusTag = ok ? 'ok' : 'err';
      final stem = '${stamp}_${seq}_ext_${_sanitize(sourceKey)}_$statusTag';

      final meta = <String, dynamic>{
        'id': stem,
        'type': 'extension',
        'timestamp': now.toIso8601String(),
        'title': '$sourceKey • $action',
        'statusCode': ok ? 200 : 500,
        'durationMs': durationMs,
        'bodyBytes': 0,
        'error': error,
        'extra': {
          'sourceKey': sourceKey,
          'action': action,
          'ok': ok,
          'torrentCount': ?torrentCount,
        },
      };

      await File(
        p.join(dir.path, '$stem.meta.json'),
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(meta));

      await _pruneIfNeeded(dir);
    } catch (_) {}
  }

  Future<List<DebugLogEntry>> listEntries() async {
    final dir = await getDebugDir();
    final metaFiles = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.meta.json')) {
        metaFiles.add(entity);
      }
    }
    metaFiles.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));

    final entries = <DebugLogEntry>[];
    for (final file in metaFiles) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          entries.add(
            DebugLogEntry.fromJson(
              decoded,
              metaFilePath: file.path,
              dirPath: dir.path,
            ),
          );
        }
      } catch (_) {}
    }
    return entries;
  }

  Future<String?> readBody(DebugLogEntry entry) async {
    final path = entry.bodyFilePath;
    if (path == null) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    return utf8.decode(bytes, allowMalformed: true);
  }

  Future<int> clearAll() async {
    final dir = await getDebugDir();
    int removed = 0;
    await for (final entity in dir.list()) {
      if (entity is File) {
        if (entity.path.endsWith('.meta.json')) removed++;
        try {
          await entity.delete();
        } catch (_) {}
      }
    }
    return removed;
  }

  Future<void> _pruneIfNeeded(Directory dir) async {
    final metaFiles = <File>[];
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.meta.json')) {
        metaFiles.add(entity);
      }
    }
    if (metaFiles.length <= _maxEntries) return;
    metaFiles.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    final toDelete = metaFiles.take(metaFiles.length - _maxEntries);
    for (final metaFile in toDelete) {
      try {
        final decoded = jsonDecode(await metaFile.readAsString());
        if (decoded is Map && decoded['bodyFile'] is String) {
          final bodyFile = File(p.join(dir.path, decoded['bodyFile'] as String));
          if (await bodyFile.exists()) {
            await bodyFile.delete();
          }
        }
      } catch (_) {}
      try {
        await metaFile.delete();
      } catch (_) {}
    }
  }

  Map<String, String> _redactHeaders(Map<String, String> headers) {
    final out = <String, String>{};
    headers.forEach((key, value) {
      if (_sensitiveHeaders.contains(key.toLowerCase())) {
        out[key] = '<redacted (${value.length} chars)>';
      } else {
        out[key] = value;
      }
    });
    return out;
  }

  String _inferExtension(String? contentType, String urlPath) {
    final ct = (contentType ?? '').toLowerCase();
    if (ct.contains('html')) return 'html';
    if (ct.contains('json')) return 'json';
    if (ct.contains('css')) return 'css';
    if (ct.contains('javascript') || ct.contains('ecmascript')) return 'js';
    if (ct.contains('xml') || ct.contains('rss')) return 'xml';
    final pathExt = p.extension(urlPath).toLowerCase().replaceFirst('.', '');
    if (const {'html', 'htm', 'css', 'js', 'json', 'xml', 'txt'}
        .contains(pathExt)) {
      return pathExt;
    }
    return 'txt';
  }

  String _sanitize(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.isEmpty
        ? 'item'
        : (cleaned.length > 40 ? cleaned.substring(0, 40) : cleaned);
  }

  String _fileStamp(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    String three(int n) => n.toString().padLeft(3, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}_'
        '${two(dt.hour)}-${two(dt.minute)}-${two(dt.second)}-${three(dt.millisecond)}';
  }
}
