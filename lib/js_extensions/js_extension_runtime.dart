import 'dart:async';
import 'dart:convert';
import 'package:quickjs_engine/quickjs_engine.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:torrents_digger/js_extensions/js_prelude.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/network/http_client.dart';
import 'package:torrents_digger/services/developer_debug_logger.dart';
import 'package:torrents_digger/sources/info_hash.dart';

class JsExtensionMetadata {
  final String name;
  final String key;
  final String version;
  final String description;
  final String author;
  final bool isNsfw;
  final List<String> categories;
  final List<String> filters;
  final List<String> sortings;
  final List<String> sortingOrders;
  final List<String> customListings;
  final bool supportsPagination;

  const JsExtensionMetadata({
    required this.name,
    required this.key,
    required this.version,
    required this.description,
    required this.author,
    required this.isNsfw,
    required this.categories,
    required this.filters,
    required this.sortings,
    required this.sortingOrders,
    this.customListings = const [],
    required this.supportsPagination,
  });

  Source toSource() {
    final hasCategories = categories.isNotEmpty;
    final hasFilters = filters.isNotEmpty;
    final hasSortings = sortings.isNotEmpty;
    final hasSortingOrders = sortingOrders.isNotEmpty;

    return Source(
      sourceName: name,
      sourceDetails: SourceDetails(
        queryOptions: QueryOptions(
          categories: hasCategories,
          filters: hasFilters,
          sortings: hasSortings,
          sortingOrders: hasSortingOrders,
          pagination: supportsPagination,
        ),
        categories: hasCategories ? categories : const [''],
        sourceFilters: hasFilters ? filters : const [''],
        sourceSortings: hasSortings ? sortings : const [''],
        sourceSortingOrders: hasSortingOrders ? sortingOrders : const [''],
      ),
    );
  }
}

/// Executes a JS extension script in an isolated `quickjs_engine` QuickJS-NG runtime
/// bridged to Torrents Digger's HTTP/Cloudflare network stack and `package:html`.
class JsExtensionRuntime {
  late final JavascriptRuntime _runtime;
  final Map<int, dom.Node> _domNodes = {};
  final Map<int, Completer<Map<String, dynamic>>> _searchCompleters = {};
  int _nextNodeId = 1;
  int _nextTaskId = 1;
  bool _disposed = false;
  String _sourceKey = 'extension';

  JsExtensionRuntime() {
    _runtime = getJavascriptRuntime(xhr: false);
    _registerBridges();
    final preludeRes = _runtime.evaluate(kJsExtensionPrelude);
    if (preludeRes.isError) {
      throw Exception('Failed to initialize JS prelude: ${preludeRes.stringResult}');
    }
  }

  dynamic _handleHtmlOp(Map args) {
    final op = args['op']?.toString();
    switch (op) {
      case 'parse':
        final doc = html_parser.parse(args['html']?.toString() ?? '');
        final id = _nextNodeId++;
        _domNodes[id] = doc;
        return id;

      case 'dispose':
        final nodeId = args['nodeId'];
        if (nodeId is int) {
          _domNodes.remove(nodeId);
        }
        return true;

      case 'querySelector':
        final node = _domNodes[args['nodeId']];
        final selector = args['selector']?.toString() ?? '';
        if (node == null || selector.isEmpty) return null;
        final dom.Element? el;
        if (node is dom.Document) {
          el = node.querySelector(selector);
        } else if (node is dom.Element) {
          el = node.querySelector(selector);
        } else {
          el = null;
        }
        if (el == null) return null;
        final id = _nextNodeId++;
        _domNodes[id] = el;
        return id;

      case 'querySelectorAll':
        final node = _domNodes[args['nodeId']];
        final selector = args['selector']?.toString() ?? '';
        if (node == null || selector.isEmpty) return <int>[];
        final List<dom.Element> els;
        if (node is dom.Document) {
          els = node.querySelectorAll(selector);
        } else if (node is dom.Element) {
          els = node.querySelectorAll(selector);
        } else {
          els = const [];
        }
        final ids = <int>[];
        for (final el in els) {
          final id = _nextNodeId++;
          _domNodes[id] = el;
          ids.add(id);
        }
        return ids;

      case 'text':
        final node = _domNodes[args['nodeId']];
        return node?.text ?? '';

      case 'ownText':
        final node = _domNodes[args['nodeId']];
        if (node is dom.Element) {
          return node.nodes
              .whereType<dom.Text>()
              .map((t) => t.text)
              .join()
              .trim();
        }
        return '';

      case 'tagName':
        final node = _domNodes[args['nodeId']];
        return node is dom.Element ? (node.localName ?? '') : '';

      case 'parent':
        final node = _domNodes[args['nodeId']];
        final parentEl = node?.parent;
        if (parentEl == null) return null;
        final id = _nextNodeId++;
        _domNodes[id] = parentEl;
        return id;

      case 'innerHtml':
        final node = _domNodes[args['nodeId']];
        return node is dom.Element ? node.innerHtml : '';

      case 'outerHtml':
        final node = _domNodes[args['nodeId']];
        return node is dom.Element ? node.outerHtml : '';

      case 'attributes':
        final node = _domNodes[args['nodeId']];
        if (node is dom.Element) {
          return node.attributes.map(
            (k, v) => MapEntry(k.toString(), v),
          );
        }
        return <String, String>{};

      case 'attr':
        final node = _domNodes[args['nodeId']];
        final name = args['name']?.toString() ?? '';
        if (node is dom.Element && name.isNotEmpty) {
          return node.attributes[name];
        }
        return null;

      default:
        return null;
    }
  }

  void _registerBridges() {
    _runtime.onMessage('td_html', (dynamic args) {
      if (args is! Map) return jsonEncode(const {'v': null});
      return jsonEncode({'v': _handleHtmlOp(args)});
    });

    _runtime.onMessage('td_network', (dynamic args) {
      if (args is! Map) return;
      final reqId = args['id'];
      final payload = args['payload'];
      if (reqId is! int || payload is! Map) return;

      unawaited(() async {
        try {
          final method = payload['method']?.toString() ?? 'GET';
          final url = payload['url']?.toString() ?? '';
          if (url.isEmpty) {
            throw Exception('Network request URL cannot be empty.');
          }
          final body = payload['body']?.toString();
          final rawHeaders = payload['headers'];
          final headers = <String, String>{};
          if (rawHeaders is Map) {
            rawHeaders.forEach((k, v) {
              if (k != null && v != null) {
                headers[k.toString()] = v.toString();
              }
            });
          }

          final resp = await sendHttpRequest(
            url,
            method: method,
            headers: headers.isEmpty ? null : headers,
            body: (body == null || body.isEmpty) ? null : body,
          );

          if (_disposed) return;
          final responsePayload = jsonEncode({
            'status': resp.statusCode,
            'body': resp.body,
            'url': resp.finalUri.toString(),
            'headers': resp.headers,
          });
          _runtime.evaluate(
            '__tdResolveAsync($reqId, false, ${jsonEncode(responsePayload)});',
          );
          _runtime.executePendingJob();
        } catch (e) {
          if (_disposed) return;
          final errJson = jsonEncode(e.toString());
          _runtime.evaluate(
            '__tdResolveAsync($reqId, true, ${jsonEncode(errJson)});',
          );
          _runtime.executePendingJob();
        }
      }());
    });

    _runtime.onMessage('td_search_result', (dynamic args) {
      if (args is! Map) return;
      final taskId = args['taskId'];
      if (taskId is! int) return;
      final completer = _searchCompleters.remove(taskId);
      if (completer != null && !completer.isCompleted) {
        completer.complete(Map<String, dynamic>.from(args));
      }
    });
  }

  /// Loads the extension script, handles fallback class instantiation if `registerSource`
  /// wasn't explicitly called, and returns its parsed metadata.
  JsExtensionMetadata loadScript(String script) {
    final evalResult = _runtime.evaluate(script);
    if (evalResult.isError) {
      throw Exception('JS syntax/runtime error: ${evalResult.stringResult}');
    }
    _runtime.executePendingJob();

    // Auto-register fallback if author declared `class Foo extends TorrentSource`
    // without calling `registerSource(new Foo())` or exporting it.
    final checkMeta = _runtime.evaluate('__tdResolveSourceInstance() !== null');
    if (checkMeta.stringResult != 'true') {
      final classMatch = RegExp(
        r'class\s+([A-Za-z_$][A-Za-z0-9_$]*)\s+extends\s+TorrentSource\b',
      ).firstMatch(script);
      if (classMatch != null) {
        final className = classMatch.group(1)!;
        final regRes = _runtime.evaluate('registerSource(new $className());');
        if (regRes.isError) {
          throw Exception(
            'Failed to instantiate $className: ${regRes.stringResult}',
          );
        }
      }
    }

    final metaResult = _runtime.evaluate('__tdGetSourceMetadata()');
    if (metaResult.isError) {
      throw Exception('Failed to read extension metadata: ${metaResult.stringResult}');
    }

    final decoded = jsonDecode(metaResult.stringResult) as Map<String, dynamic>;
    final name = (decoded['name'] as String? ?? '').trim();
    final key = (decoded['key'] as String? ?? '').trim();
    if (name.isEmpty) {
      throw Exception('Extension "name" cannot be empty.');
    }
    if (key.isEmpty) {
      throw Exception('Extension "key" cannot be empty.');
    }
    _sourceKey = key;

    List<String> toStringList(dynamic v) {
      if (v is! List) return const [];
      return v.map((e) => e.toString()).toList();
    }

    return JsExtensionMetadata(
      name: name,
      key: key,
      version: (decoded['version'] as String? ?? '1.0.0').trim(),
      description: decoded['description'] as String? ?? '',
      author: decoded['author'] as String? ?? '',
      isNsfw: decoded['isNsfw'] as bool? ?? false,
      categories: toStringList(decoded['categories']),
      filters: toStringList(decoded['filters']),
      sortings: toStringList(decoded['sortings']),
      sortingOrders: toStringList(decoded['sortingOrders']),
      customListings: toStringList(decoded['customListings']),
      supportsPagination: decoded['supportsPagination'] as bool? ?? true,
    );
  }

  Future<(List<Torrent>, Pagination)> search({
    required String query,
    required int categoryIndex,
    required int filterIndex,
    required int sortingIndex,
    required int sortingOrderIndex,
    int? page,
  }) async {
    final taskId = _nextTaskId++;
    final callJs =
        '__tdRunSearch($taskId, ${jsonEncode(query)}, $categoryIndex, $filterIndex, $sortingIndex, $sortingOrderIndex, ${page ?? 'null'});';
    return _runJsSearchTask(
      taskId,
      callJs,
      actionLabel: 'search("$query", page=${page ?? 'null'})',
      page: page,
    );
  }

  Future<(List<Torrent>, Pagination)> searchCustom({
    required int listingIndex,
    int? page,
  }) async {
    final taskId = _nextTaskId++;
    final callJs = '__tdRunCustomSearch($taskId, $listingIndex, ${page ?? 'null'});';
    return _runJsSearchTask(
      taskId,
      callJs,
      actionLabel: 'searchCustom($listingIndex, page=${page ?? 'null'})',
      page: page,
    );
  }

  Future<(List<Torrent>, Pagination)> _runJsSearchTask(
    int taskId,
    String callJs, {
    required String actionLabel,
    int? page,
  }) async {
    final stopwatch = Stopwatch()..start();
    final completer = Completer<Map<String, dynamic>>();
    _searchCompleters[taskId] = completer;

    final evalRes = _runtime.evaluate(callJs);
    if (evalRes.isError) {
      _searchCompleters.remove(taskId);
      throw Exception('JS search error: ${evalRes.stringResult}');
    }
    _runtime.executePendingJob();

    // Pump microtask jobs periodically only while this search is awaiting completion
    final jobPump = Timer.periodic(const Duration(milliseconds: 15), (_) {
      if (!_disposed && !completer.isCompleted) {
        _runtime.executePendingJob();
      }
    });

    final Map<String, dynamic> result;
    try {
      result = await completer.future.timeout(
        const Duration(seconds: 90),
        onTimeout: () {
          _searchCompleters.remove(taskId);
          unawaited(
            DeveloperDebugLogger.instance.logExtension(
              sourceKey: _sourceKey,
              action: actionLabel,
              ok: false,
              durationMs: stopwatch.elapsedMilliseconds,
              error: 'JS extension search timed out after 90s',
            ),
          );
          throw TimeoutException('JS extension search timed out after 90s');
        },
      );
    } finally {
      jobPump.cancel();
    }

    if (result['ok'] != true) {
      final err = result['error']?.toString() ?? 'Unknown JS extension error';
      unawaited(
        DeveloperDebugLogger.instance.logExtension(
          sourceKey: _sourceKey,
          action: actionLabel,
          ok: false,
          durationMs: stopwatch.elapsedMilliseconds,
          error: err,
        ),
      );
      // Preserve CLOUDFLARE_CHALLENGE marker cleanly so TorrentBloc opens the solver
      if (err.contains('CLOUDFLARE_CHALLENGE:')) {
        final challengeUrl = err.split('CLOUDFLARE_CHALLENGE:').last.trim();
        throw Exception('CLOUDFLARE_CHALLENGE:$challengeUrl');
      }
      throw Exception(err);
    }

    final data = result['data'];
    final List rawTorrents;
    int? prevPage;
    int? currPage;
    int? nextPage;

    if (data is List) {
      rawTorrents = data;
    } else if (data is Map) {
      rawTorrents = (data['torrents'] as List?) ?? const [];
      prevPage = _toNullableInt(data['previousPage']);
      currPage = _toNullableInt(data['currentPage']);
      nextPage = _toNullableInt(data['nextPage']);
    } else {
      rawTorrents = const [];
    }

    final torrents = <Torrent>[];
    for (final item in rawTorrents) {
      if (item is! Map) continue;
      final magnet = item['magnet']?.toString() ?? '';
      var infoHash = normalizeInfoHash(item['infoHash']?.toString() ?? '');
      if (infoHash.startsWith('magnet:?')) {
        try {
          infoHash = prepareInfoHash(infoHash);
        } catch (_) {}
      }
      if (infoHash.isEmpty && magnet.isNotEmpty) {
        try {
          infoHash = prepareInfoHash(magnet);
        } catch (_) {}
      }
      infoHash = normalizeInfoHash(infoHash);
      final sourceUrl = item['sourceUrl']?.toString().trim();

      torrents.add(
        Torrent(
          infoHash: infoHash,
          name: item['name']?.toString() ?? 'Unknown',
          magnet: magnet,
          size: item['size']?.toString() ?? '0 B',
          date: item['date']?.toString() ?? '',
          seeders: item['seeders']?.toString() ?? '0',
          leechers: item['leechers']?.toString() ?? '0',
          totalDownloads: item['totalDownloads']?.toString() ?? '0',
          sourceUrl: (sourceUrl == null || sourceUrl.isEmpty) ? null : sourceUrl,
        ),
      );
    }

    final pagination = Pagination(
      previousPage: prevPage,
      currentPage: currPage ?? page,
      nextPage: nextPage,
    );

    unawaited(
      DeveloperDebugLogger.instance.logExtension(
        sourceKey: _sourceKey,
        action: actionLabel,
        ok: true,
        durationMs: stopwatch.elapsedMilliseconds,
        torrentCount: torrents.length,
      ),
    );

    return (torrents, pagination);
  }

  int? _toNullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _domNodes.clear();
    for (final completer in _searchCompleters.values) {
      if (!completer.isCompleted) {
        completer.completeError(Exception('JS runtime disposed'));
      }
    }
    _searchCompleters.clear();
    _runtime.dispose();
  }
}
