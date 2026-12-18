import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:torrents_digger/database/get_settings_data.dart';
import 'package:torrents_digger/database/initialize.dart';
import 'package:torrents_digger/js_extensions/js_extension_runtime.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/network/http_client.dart';

const String kSavedJsRepoUrlKey = 'js_extension_repo_url';
const String kFirstRunExtensionsPromptedKey = 'first_run_extensions_prompted';
const String _kOfficialExtensionRepoBaseUrl =
    'https://gitlab.com/ForTheCommunity/torrents_digger_extensions/-/raw/main/';
const String _kOfficialExtensionRepoMirrorBaseUrl =
    'https://raw.githubusercontent.com/ForTheCommunity/torrents_digger_extensions/main/';
const String kOfficialExtensionRepoUrl =
    '${_kOfficialExtensionRepoBaseUrl}index.json';
const String kOfficialExtensionRepoMirrorUrl =
    '${_kOfficialExtensionRepoMirrorBaseUrl}index.json';

class LoadedJsExtension {
  final JsExtension record;
  final JsExtensionMetadata metadata;
  final Source source;

  const LoadedJsExtension({
    required this.record,
    required this.metadata,
    required this.source,
  });
}

class JsExtensionManager {
  JsExtensionManager._();
  static final JsExtensionManager instance = JsExtensionManager._();

  final List<LoadedJsExtension> _loaded = [];

  List<LoadedJsExtension> get loadedExtensions => List.unmodifiable(_loaded);

  LoadedJsExtension? findByName(String sourceName) {
    final clean = sourceName.trim().toLowerCase();
    for (final ext in _loaded) {
      if (ext.source.sourceName.trim().toLowerCase() == clean) {
        return ext;
      }
    }
    return null;
  }

  bool isJsExtensionSource(String sourceName) {
    return findByName(sourceName) != null;
  }

  bool isNsfwExtensionSource(String sourceName) {
    return findByName(sourceName)?.metadata.isNsfw ?? false;
  }

  static const String _metadataFileName = 'metadata.json';

  Future<Directory> getExtensionsDir() async {
    final cached = extensionsDirPath;
    final dirPath = cached ??
        p.join((await resolvePlatformSpecificDir()).path, kExtensionsDir);
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _safeFileStem(String key) {
    final sanitized = key.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return sanitized.isEmpty ? 'extension' : sanitized;
  }

  Future<Map<String, Map<String, dynamic>>> _readMetadata(Directory dir) async {
    final metaFile = File(p.join(dir.path, _metadataFileName));
    if (!await metaFile.exists()) return {};
    try {
      final decoded = jsonDecode(await metaFile.readAsString());
      if (decoded is Map<String, dynamic>) {
        return decoded.map(
          (k, v) => MapEntry(k, v is Map ? Map<String, dynamic>.from(v) : {}),
        );
      }
    } catch (_) {}
    return {};
  }

  Future<void> _writeMetadata(
    Directory dir,
    Map<String, Map<String, dynamic>> metadata,
  ) async {
    final metaFile = File(p.join(dir.path, _metadataFileName));
    if (metadata.isEmpty) {
      if (await metaFile.exists()) {
        await metaFile.delete();
      }
      return;
    }
    await metaFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(metadata),
    );
  }

  /// Loads all installed JS extensions from the `extensions/` directory and parses their metadata.
  Future<List<LoadedJsExtension>> reloadAll() async {
    final records = await getAllExtensions();
    final parsed = <LoadedJsExtension>[];

    for (final record in records) {
      final runtime = JsExtensionRuntime();
      try {
        final meta = runtime.loadScript(record.script);
        parsed.add(
          LoadedJsExtension(
            record: record,
            metadata: meta,
            source: meta.toSource(),
          ),
        );
      } catch (_) {
        // Fallback to stored metadata if script fails to initialize cleanly
        final fallbackMeta = JsExtensionMetadata(
          name: record.name,
          key: record.key,
          version: record.version,
          description: record.description ?? '',
          author: record.author ?? '',
          isNsfw: record.isNsfw,
          categories: const [],
          filters: const [],
          sortings: const [],
          sortingOrders: const [],
          supportsPagination: true,
        );
        parsed.add(
          LoadedJsExtension(
            record: record,
            metadata: fallbackMeta,
            source: fallbackMeta.toSource(),
          ),
        );
      } finally {
        runtime.dispose();
      }
    }

    _loaded
      ..clear()
      ..addAll(parsed);
    return loadedExtensions;
  }

  Future<List<JsExtension>> getAllExtensions() async {
    final dir = await getExtensionsDir();
    final metadata = await _readMetadata(dir);
    final extensions = <JsExtension>[];

    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      if (p.extension(entity.path).toLowerCase() != '.js') continue;

      final stem = p.basenameWithoutExtension(entity.path);
      final script = await entity.readAsString();
      final meta = metadata[stem];
      final stat = await entity.stat();

      extensions.add(
        JsExtension(
          key: meta?['key']?.toString() ?? stem,
          name: meta?['name']?.toString() ?? stem,
          version: meta?['version']?.toString() ?? '0.0.0',
          description: meta?['description']?.toString(),
          author: meta?['author']?.toString(),
          sourceUrl: meta?['sourceUrl']?.toString(),
          isNsfw: meta?['isNsfw'] == true,
          script: script,
          createdAt:
              (meta?['createdAt'] as num?)?.toInt() ??
              stat.modified.millisecondsSinceEpoch,
        ),
      );
    }

    extensions.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return extensions;
  }

  /// Parses, validates, saves/updates an extension as `<key>.js` inside `extensions/`.
  Future<LoadedJsExtension> installFromScript(
    String script, {
    String? sourceUrl,
  }) async {
    final runtime = JsExtensionRuntime();
    final JsExtensionMetadata meta;
    try {
      meta = runtime.loadScript(script);
    } finally {
      runtime.dispose();
    }

    final dir = await getExtensionsDir();
    final stem = _safeFileStem(meta.key);
    final jsFile = File(p.join(dir.path, '$stem.js'));
    await jsFile.writeAsString(script);

    final metadata = await _readMetadata(dir);
    final existingCreatedAt = (metadata[stem]?['createdAt'] as num?)?.toInt();
    final trimmedUrl = sourceUrl?.trim();
    metadata[stem] = {
      'key': meta.key,
      'name': meta.name,
      'version': meta.version,
      'description': meta.description.isEmpty ? null : meta.description,
      'author': meta.author.isEmpty ? null : meta.author,
      'sourceUrl': (trimmedUrl == null || trimmedUrl.isEmpty) ? null : trimmedUrl,
      'isNsfw': meta.isNsfw,
      'createdAt': existingCreatedAt ?? DateTime.now().millisecondsSinceEpoch,
    };
    await _writeMetadata(dir, metadata);

    await reloadAll();
    return _loaded.firstWhere((e) => e.record.key == meta.key);
  }

  /// Downloads and installs a `.js` extension from a URL.
  Future<LoadedJsExtension> installFromUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      throw Exception('Extension URL cannot be empty.');
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) {
      throw Exception('Invalid URL: $trimmed');
    }
    final fetched = await _fetchWithMirrorFallback(trimmed);
    return await installFromScript(fetched.body, sourceUrl: trimmed);
  }

  /// Opens a file picker for `.js` files and installs the chosen script.
  Future<LoadedJsExtension?> installFromLocalFile() async {
    final PlatformFile? file = await FilePicker.pickFile(
      dialogTitle: 'Select JS Extension File (.js)',
      type: FileType.custom,
      allowedExtensions: const ['js'],
    );
    if (file == null) return null;

    final String script;
    if (file.path != null && file.path!.isNotEmpty) {
      script = await File(file.path!).readAsString();
    } else {
      final bytes = await file.readAsBytes();
      script = utf8.decode(bytes);
    }

    return await installFromScript(script);
  }

  /// Updates an existing extension from its stored `sourceUrl`.
  Future<LoadedJsExtension> updateExtension(String key) async {
    final existing = _loaded.where((e) => e.record.key == key).firstOrNull;
    final sourceUrl = existing?.record.sourceUrl;
    if (sourceUrl == null || sourceUrl.trim().isEmpty) {
      throw Exception('This extension has no remote source URL to update from.');
    }
    return await installFromUrl(sourceUrl);
  }

  Future<void> uninstall(String key) async {
    final dir = await getExtensionsDir();
    final metadata = await _readMetadata(dir);
    final stemsToRemove = <String>{
      _safeFileStem(key),
      ...metadata.entries
          .where((e) => e.value['key']?.toString() == key)
          .map((e) => e.key),
    };

    for (final stem in stemsToRemove) {
      final jsFile = File(p.join(dir.path, '$stem.js'));
      if (await jsFile.exists()) {
        await jsFile.delete();
      }
      metadata.remove(stem);
    }

    await _writeMetadata(dir, metadata);
    await reloadAll();
  }

  /// Fetches a repository index JSON (Venera-compatible array or `{ extensions: [...] }`).
  Future<List<JsRepoExtensionItem>> fetchRepoIndex(String repoUrl) async {
    final trimmed = repoUrl.trim();
    if (trimmed.isEmpty) {
      throw Exception('Repository URL cannot be empty.');
    }
    final fetched = await _fetchWithMirrorFallback(
      trimmed,
      errorLabel: 'fetching repository',
    );
    final decoded = jsonDecode(fetched.body);
    final List rawList;
    if (decoded is List) {
      rawList = decoded;
    } else if (decoded is Map && decoded['extensions'] is List) {
      rawList = decoded['extensions'] as List;
    } else if (decoded is Map && decoded['sources'] is List) {
      rawList = decoded['sources'] as List;
    } else {
      throw Exception(
        'Invalid repository JSON format. Expected a JSON array of extension objects.',
      );
    }

    final repoUri = Uri.parse(fetched.effectiveUrl);
    final items = <JsRepoExtensionItem>[];
    for (final raw in rawList) {
      if (raw is! Map) continue;
      final name = raw['name']?.toString().trim() ?? '';
      final rawUrl = raw['url']?.toString().trim() ?? '';
      if (name.isEmpty || rawUrl.isEmpty) continue;
      final resolvedUrl = repoUri.resolve(rawUrl).toString();
      final key = (raw['key']?.toString().trim().isNotEmpty == true)
          ? raw['key'].toString().trim()
          : name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      items.add(
        JsRepoExtensionItem(
          key: key,
          name: name,
          version: raw['version']?.toString().trim() ?? '1.0.0',
          description: raw['description']?.toString(),
          author: raw['author']?.toString(),
          url: resolvedUrl,
          isNsfw: raw['isNsfw'] == true || raw['nsfw'] == true,
        ),
      );
    }

    await insertOrUpdateKv(key: kSavedJsRepoUrlKey, value: trimmed);
    return items;
  }

  Future<String> getSavedRepoUrl() async {
    final saved = await getASettingsKv(key: kSavedJsRepoUrlKey);
    if (saved != null && saved.trim().isNotEmpty) {
      return saved.trim();
    }
    return kOfficialExtensionRepoUrl;
  }

  /// Fetches [url], falling back to the GitHub mirror when requesting a file
  /// from the official GitLab extensions repository.
  Future<({String body, String effectiveUrl})> _fetchWithMirrorFallback(
    String url, {
    String? errorLabel,
  }) async {
    final label = errorLabel ?? 'fetching $url';
    final mirrorUrl = url.startsWith(_kOfficialExtensionRepoBaseUrl)
        ? url.replaceFirst(
            _kOfficialExtensionRepoBaseUrl,
            _kOfficialExtensionRepoMirrorBaseUrl,
          )
        : null;

    Object? primaryError;
    try {
      final response = await sendHttpRequest(url, throwOnCloudflare: false);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return (body: response.body, effectiveUrl: url);
      }
      primaryError = Exception('HTTP ${response.statusCode} while $label');
    } catch (e) {
      primaryError = e;
    }

    if (mirrorUrl != null) {
      final mirrorResponse = await sendHttpRequest(
        mirrorUrl,
        throwOnCloudflare: false,
      );
      if (mirrorResponse.statusCode >= 200 &&
          mirrorResponse.statusCode < 300) {
        return (body: mirrorResponse.body, effectiveUrl: mirrorUrl);
      }
      throw Exception('HTTP ${mirrorResponse.statusCode} while $label');
    }

    throw primaryError;
  }

  static bool isVersionNewer(String remote, String local) {
    List<int>? parse(String raw) {
      final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
      final core = cleaned.split('-').first;
      if (core.isEmpty) return null;
      final nums = <int>[];
      for (final part in core.split(RegExp(r'[.+]'))) {
        final n = int.tryParse(part);
        if (n == null) return null;
        nums.add(n);
      }
      return nums;
    }

    final r = parse(remote);
    final l = parse(local);
    if (r == null || l == null) return false;

    final maxLen = r.length > l.length ? r.length : l.length;
    for (int i = 0; i < maxLen; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv != lv) return rv > lv;
    }
    return false;
  }

  /// Checks the saved repository index and updates any installed extensions
  /// that have a strictly newer version. Each script is validated before
  /// replacing the existing file, and individual failures are skipped.
  Future<List<String>> updateOutdatedExtensions() async {
    final installed = _loaded.isNotEmpty ? List.of(_loaded) : await reloadAll();
    if (installed.isEmpty) return const [];

    final repoUrl = await getSavedRepoUrl();
    if (repoUrl.trim().isEmpty) return const [];

    final repoItems = await fetchRepoIndex(repoUrl);
    final repoByKey = {for (final item in repoItems) item.key: item};

    final updatedNames = <String>[];
    for (final ext in installed) {
      final repoItem = repoByKey[ext.record.key];
      if (repoItem == null) continue;
      if (!isVersionNewer(repoItem.version, ext.metadata.version)) continue;
      try {
        final updated = await installFromUrl(repoItem.url);
        updatedNames.add(updated.metadata.name);
      } catch (_) {
        // Keep existing working extension if download or validation fails.
      }
    }
    return updatedNames;
  }

  Future<bool> shouldPromptFirstRunSetup() async {
    final prompted = await getASettingsKv(key: kFirstRunExtensionsPromptedKey);
    if (prompted == 'true') return false;
    final installed = await getAllExtensions();
    return installed.isEmpty;
  }

  Future<void> markFirstRunSetupDone() async {
    await insertOrUpdateKv(
      key: kFirstRunExtensionsPromptedKey,
      value: 'true',
    );
  }

  Future<T> _runWithRuntime<T>(
    LoadedJsExtension ext,
    Future<T> Function(JsExtensionRuntime runtime) action,
  ) async {
    final runtime = JsExtensionRuntime();
    try {
      runtime.loadScript(ext.record.script);
      return await action(runtime);
    } finally {
      runtime.dispose();
    }
  }

  Future<(List<Torrent>, Pagination)> searchWithExtension(
    LoadedJsExtension ext, {
    required String query,
    required int categoryIndex,
    required int filterIndex,
    required int sortingIndex,
    required int sortingOrderIndex,
    int? page,
  }) async {
    return _runWithRuntime(
      ext,
      (runtime) => runtime.search(
        query: query,
        categoryIndex: categoryIndex,
        filterIndex: filterIndex,
        sortingIndex: sortingIndex,
        sortingOrderIndex: sortingOrderIndex,
        page: page,
      ),
    );
  }

  Future<(List<Torrent>, Pagination)> searchCustomWithExtension(
    LoadedJsExtension ext, {
    required int listingIndex,
    int? page,
  }) async {
    return _runWithRuntime(
      ext,
      (runtime) => runtime.searchCustom(
        listingIndex: listingIndex,
        page: page,
      ),
    );
  }

  Future<(List<Torrent>, Pagination)> searchAtExtensionIndex({
    required int extensionIndex,
    required String query,
    required int categoryIndex,
    required int filterIndex,
    required int sortingIndex,
    required int sortingOrderIndex,
    int? page,
  }) async {
    if (extensionIndex < 0 || extensionIndex >= _loaded.length) {
      throw Exception('Invalid JS extension source index: $extensionIndex');
    }
    return await searchWithExtension(
      _loaded[extensionIndex],
      query: query,
      categoryIndex: categoryIndex,
      filterIndex: filterIndex,
      sortingIndex: sortingIndex,
      sortingOrderIndex: sortingOrderIndex,
      page: page,
    );
  }
}
