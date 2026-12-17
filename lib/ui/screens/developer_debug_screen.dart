import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/services/developer_debug_logger.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';

class DeveloperDebugScreen extends StatefulWidget {
  const DeveloperDebugScreen({super.key});

  @override
  State<DeveloperDebugScreen> createState() => _DeveloperDebugScreenState();
}

class _DeveloperDebugScreenState extends State<DeveloperDebugScreen> {
  List<DebugLogEntry> _entries = [];
  String _debugDirPath = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showMessage = false}) async {
    setState(() => _isLoading = true);
    try {
      final dir = await DeveloperDebugLogger.instance.getDebugDir();
      final entries = await DeveloperDebugLogger.instance.listEntries();
      if (mounted) {
        setState(() {
          _debugDirPath = dir.path;
          _entries = entries;
        });
      }
      if (showMessage) {
        createSnackBar(message: 'Debug logs refreshed.', duration: 2);
      }
    } catch (e) {
      createSnackBar(message: 'Failed to load debug logs: $e', duration: 4);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: dialogContext.appColors.cardColor,
        title: Text(
          'Clear Debug Logs?',
          style: TextStyle(color: dialogContext.appColors.settingsTextColor),
        ),
        content: Text(
          'This will delete all saved metadata and HTML/CSS/JS/JSON files inside developer_debug/.',
          style: TextStyle(
            color: dialogContext.appColors.settingsTextColor.withValues(
              alpha: 0.85,
            ),
            fontSize: 13.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'Clear',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final count = await DeveloperDebugLogger.instance.clearAll();
    if (mounted) {
      setState(() => _entries = []);
    }
    createSnackBar(message: 'Cleared $count debug log(s).', duration: 2);
  }

  Future<void> _openEntry(DebugLogEntry entry) async {
    final body = await DeveloperDebugLogger.instance.readBody(entry);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _DebugLogDetailScreen(entry: entry, body: body),
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Color _badgeColor(DebugLogEntry entry) {
    if (entry.type == 'extension') {
      return entry.error == null ? Colors.tealAccent : Colors.redAccent;
    }
    final code = entry.statusCode;
    if (code == null || code >= 500) return Colors.redAccent;
    if (code >= 400) return Colors.orangeAccent;
    if (code >= 300) return Colors.amberAccent;
    return Colors.greenAccent;
  }

  String _badgeLabel(DebugLogEntry entry) {
    if (entry.type == 'extension') {
      return entry.error == null ? 'EXT OK' : 'EXT ERR';
    }
    final method = entry.method ?? 'HTTP';
    final code = entry.statusCode?.toString() ?? 'ERR';
    return '$method $code';
  }

  @override
  Widget build(BuildContext context) {
    final textColor = context.appColors.settingsTextColor;
    final iconColor = context.appColors.settingsIconsColor;

    return Scaffold(
      backgroundColor: context.appColors.scaffoldColor,
      appBar: AppBar(
        title: Text(
          'Developer Debug Logs',
          style: TextStyle(color: context.appColors.appBarTextColor),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _isLoading ? null : () => _load(showMessage: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Clear All',
            onPressed: _entries.isEmpty ? null : _clearAll,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: context.appColors.circularProgressIndicatorColor,
              ),
            )
          : Column(
              children: [
                if (_debugDirPath.isNotEmpty)
                  Container(
                    width: double.infinity,
                    color: context.appColors.cardColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.folder_outlined, size: 16, color: iconColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _debugDirPath,
                            style: TextStyle(
                              color: textColor.withValues(alpha: 0.75),
                              fontSize: 11.5,
                              fontFamily: 'monospace',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy folder path',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.copy, size: 16, color: iconColor),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: _debugDirPath),
                            );
                            createSnackBar(
                              message: 'Debug folder path copied.',
                              duration: 2,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _entries.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'No debug logs recorded yet.\n'
                              'Run a search or fetch extensions while Developer Mode is enabled.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: textColor.withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _entries.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final entry = _entries[index];
                            final color = _badgeColor(entry);
                            final subtitleParts = <String>[
                              '${entry.durationMs} ms',
                              if (entry.bodyBytes > 0)
                                _formatBytes(entry.bodyBytes),
                              if (entry.extra['torrentCount'] != null)
                                '${entry.extra['torrentCount']} torrent(s)',
                              if (entry.timestamp.isNotEmpty)
                                entry.timestamp
                                    .replaceFirst('T', ' ')
                                    .split('.')
                                    .first,
                            ];

                            return Card(
                              color: context.appColors.cardColor,
                              margin: EdgeInsets.zero,
                              child: ListTile(
                                dense: true,
                                onTap: () => _openEntry(entry),
                                leading: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: color.withValues(alpha: 0.5),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    _badgeLabel(entry),
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                                title: Text(
                                  entry.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      subtitleParts.join(' • '),
                                      style: TextStyle(
                                        color: textColor.withValues(alpha: 0.6),
                                        fontSize: 11,
                                      ),
                                    ),
                                    if (entry.error != null &&
                                        entry.error!.isNotEmpty)
                                      Text(
                                        entry.error!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.redAccent,
                                          fontSize: 11,
                                        ),
                                      ),
                                  ],
                                ),
                                trailing: Icon(
                                  Icons.chevron_right,
                                  color: iconColor,
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class _DebugLogDetailScreen extends StatefulWidget {
  final DebugLogEntry entry;
  final String? body;

  const _DebugLogDetailScreen({required this.entry, required this.body});

  @override
  State<_DebugLogDetailScreen> createState() => _DebugLogDetailScreenState();
}

class _DebugLogDetailScreenState extends State<_DebugLogDetailScreen> {
  static const int _previewLimit = 100000;
  bool _showFullBody = false;

  String _formatMeta() {
    final e = widget.entry;
    final map = <String, dynamic>{
      'type': e.type,
      'timestamp': e.timestamp,
      'method': ?e.method,
      'url': ?e.url,
      if (e.finalUrl != null && e.finalUrl != e.url) 'finalUrl': e.finalUrl,
      'statusCode': ?e.statusCode,
      'durationMs': e.durationMs,
      'contentType': ?e.contentType,
      if (e.bodyBytes > 0) 'bodyBytes': e.bodyBytes,
      'bodyFilePath': ?e.bodyFilePath,
      'metaFilePath': e.metaFilePath,
      'error': ?e.error,
      if (e.extra.isNotEmpty) 'extra': e.extra,
      if (e.requestHeaders.isNotEmpty) 'requestHeaders': e.requestHeaders,
      if (e.responseHeaders.isNotEmpty) 'responseHeaders': e.responseHeaders,
      if (e.requestBody != null && e.requestBody!.isNotEmpty)
        'requestBody': e.requestBody,
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  @override
  Widget build(BuildContext context) {
    final textColor = context.appColors.generalTextColor;
    final body = widget.body ?? '';
    final isTruncated = !_showFullBody && body.length > _previewLimit;
    final displayedBody = isTruncated ? body.substring(0, _previewLimit) : body;
    final metaText = _formatMeta();

    return Scaffold(
      backgroundColor: context.appColors.scaffoldColor,
      appBar: AppBar(
        title: Text(
          widget.entry.title,
          style: TextStyle(
            color: context.appColors.appBarTextColor,
            fontSize: 15,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (widget.entry.bodyFilePath != null)
            IconButton(
              tooltip: 'Copy body file path',
              icon: const Icon(Icons.folder_copy_outlined),
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(text: widget.entry.bodyFilePath!),
                );
                createSnackBar(message: 'Body file path copied.', duration: 2);
              },
            ),
          IconButton(
            tooltip: body.isNotEmpty ? 'Copy raw body' : 'Copy metadata',
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(
                ClipboardData(text: body.isNotEmpty ? body : metaText),
              );
              createSnackBar(
                message: body.isNotEmpty
                    ? 'Raw response copied.'
                    : 'Metadata copied.',
                duration: 2,
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Text(
            'Metadata & Headers',
            style: TextStyle(
              color: context.appColors.settingsTextColor,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.appColors.cardColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              metaText,
              style: TextStyle(
                color: textColor,
                fontFamily: 'monospace',
                fontSize: 11.5,
              ),
            ),
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Response Body (${body.length} chars)',
                  style: TextStyle(
                    color: context.appColors.settingsTextColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (isTruncated)
                  TextButton(
                    onPressed: () => setState(() => _showFullBody = true),
                    child: const Text('Show Full'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.appColors.cardColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                displayedBody,
                style: TextStyle(
                  color: textColor,
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
