import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:torrents_digger/blocs/customs_blocs/customs_dropdown_bloc/customs_bloc.dart';
import 'package:torrents_digger/blocs/sources_bloc/source_bloc.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/js_extensions/js_extension_manager.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';

class JsExtensionsScreen extends StatefulWidget {
  const JsExtensionsScreen({super.key});

  @override
  State<JsExtensionsScreen> createState() => _JsExtensionsScreenState();
}

class _JsExtensionsScreenState extends State<JsExtensionsScreen> {
  final TextEditingController _repoUrlController = TextEditingController();

  List<LoadedJsExtension> _installed = [];
  List<JsRepoExtensionItem> _repoItems = [];
  bool _isLoading = true;
  bool _isFetchingRepo = false;
  String? _busyKey;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _repoUrlController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    bool shouldAutoFetch = false;
    try {
      final loaded = await JsExtensionManager.instance.reloadAll();
      final savedRepo = await JsExtensionManager.instance.getSavedRepoUrl();
      if (mounted) {
        setState(() {
          _installed = loaded;
          if (_repoUrlController.text.isEmpty) {
            _repoUrlController.text = savedRepo;
          }
          shouldAutoFetch =
              _repoItems.isEmpty && _repoUrlController.text.trim().isNotEmpty;
        });
      }
    } catch (e) {
      createSnackBar(message: 'Failed to load extensions: $e', duration: 4);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
    if (shouldAutoFetch && mounted) {
      await _fetchRepo();
    }
  }

  void _refreshSourcesBloc() {
    if (mounted) {
      setState(() => _installed = JsExtensionManager.instance.loadedExtensions);
      context.read<SourceBloc>().add(LoadSources());
      context.read<CustomsBloc>().add(const CustomsEvent.loadCustoms());
    }
  }

  Future<void> _installRepoExtension(String url, {required String busyKey}) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      createSnackBar(message: 'Please enter a .js extension URL.', duration: 2);
      return;
    }
    setState(() => _busyKey = busyKey);
    try {
      final installed = await JsExtensionManager.instance.installFromUrl(
        trimmed,
      );
      _refreshSourcesBloc();
      createSnackBar(
        message:
            'Installed "${installed.metadata.name}" v${installed.metadata.version}',
        duration: 3,
      );
    } catch (e) {
      createSnackBar(message: 'Install failed: $e', duration: 5);
    } finally {
      if (mounted) {
        setState(() => _busyKey = null);
      }
    }
  }

  Future<void> _updateExtension(String key) async {
    setState(() => _busyKey = key);
    try {
      final updated = await JsExtensionManager.instance.updateExtension(key);
      _refreshSourcesBloc();
      createSnackBar(
        message:
            'Updated "${updated.metadata.name}" to v${updated.metadata.version}',
        duration: 3,
      );
    } catch (e) {
      createSnackBar(message: 'Update failed: $e', duration: 5);
    } finally {
      if (mounted) {
        setState(() => _busyKey = null);
      }
    }
  }

  Future<void> _uninstallExtension(LoadedJsExtension ext) async {
    setState(() => _busyKey = ext.record.key);
    try {
      await JsExtensionManager.instance.uninstall(ext.record.key);
      _refreshSourcesBloc();
      createSnackBar(message: 'Removed "${ext.metadata.name}"', duration: 2);
    } catch (e) {
      createSnackBar(message: 'Uninstall failed: $e', duration: 4);
    } finally {
      if (mounted) {
        setState(() => _busyKey = null);
      }
    }
  }

  Future<void> _fetchRepo() async {
    final url = _repoUrlController.text.trim();
    if (url.isEmpty) {
      createSnackBar(
        message: 'Please enter a repository JSON URL.',
        duration: 2,
      );
      return;
    }
    setState(() => _isFetchingRepo = true);
    try {
      final items = await JsExtensionManager.instance.fetchRepoIndex(url);
      if (mounted) {
        setState(() => _repoItems = items);
      }
      if (items.isEmpty) {
        createSnackBar(
          message: 'Repository returned no extensions.',
          duration: 3,
        );
      }
    } catch (e) {
      createSnackBar(message: 'Repo fetch failed: $e', duration: 5);
    } finally {
      if (mounted) {
        setState(() => _isFetchingRepo = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.appColors.scaffoldColor,
      appBar: AppBar(
        title: Text(
          'Extensions',
          style: TextStyle(color: context.appColors.appBarTextColor),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: context.appColors.circularProgressIndicatorColor,
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildRepoCard(context),
                const SizedBox(height: 20),
                _buildInstalledSection(context),
              ],
            ),
    );
  }

  bool _isVersionNewer(String remote, String local) {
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

  Widget _buildRepoCard(BuildContext context) {
    final installedByKey = {for (final e in _installed) e.record.key: e};

    return Card(
      color: context.appColors.cardColor,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Repository Index (JSON)',
              style: TextStyle(
                color: context.appColors.settingsTextColor,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Load a community index.json for Torrents Digger',
              style: TextStyle(
                color: context.appColors.settingsTextColor.withValues(
                  alpha: 0.65,
                ),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _repoUrlController,
                    style: TextStyle(
                      color: context.appColors.generalTextColor,
                      fontSize: 13.5,
                    ),
                    decoration: InputDecoration(
                      hintText: 'https://example.com/extensions/index.json',
                      hintStyle: TextStyle(
                        color: context.appColors.generalTextColor.withValues(
                          alpha: 0.45,
                        ),
                      ),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _isFetchingRepo ? null : _fetchRepo,
                  child: _isFetchingRepo
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Fetch'),
                ),
              ],
            ),
            if (_repoItems.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 8),
              ..._repoItems.map((item) {
                final installed = installedByKey[item.key];
                final isInstalled = installed != null;
                final hasUpdate =
                    installed != null &&
                    _isVersionNewer(item.version, installed.metadata.version);
                final isUpToDate = isInstalled && !hasUpdate;
                final isBusy = _busyKey == item.key;
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${item.name} (v${item.version})',
                    style: TextStyle(
                      color: context.appColors.settingsTextColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle:
                      item.description != null && item.description!.isNotEmpty
                      ? Text(
                          item.description!,
                          style: TextStyle(
                            color: context.appColors.settingsTextColor
                                .withValues(alpha: 0.7),
                            fontSize: 12,
                          ),
                        )
                      : null,
                  trailing: ElevatedButton(
                    onPressed: (isBusy || isUpToDate)
                        ? null
                        : () => _installRepoExtension(item.url, busyKey: item.key),
                    child: isBusy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            hasUpdate
                                ? 'Update'
                                : (isInstalled ? 'Installed' : 'Install'),
                          ),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInstalledSection(BuildContext context) {
    final repoByKey = {for (final item in _repoItems) item.key: item};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Installed Extensions (${_installed.length})',
          style: TextStyle(
            color: context.appColors.settingsTextColor,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 8),
        if (_installed.isEmpty)
          Card(
            color: context.appColors.cardColor,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'No external extensions installed yet.\n'
                  'Fetch a repository index above to install extensions.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.appColors.settingsTextColor.withValues(
                      alpha: 0.7,
                    ),
                  ),
                ),
              ),
            ),
          )
        else
          ..._installed.map((ext) {
            final isBusy = _busyKey == ext.record.key;
            final hasRemote =
                ext.record.sourceUrl != null &&
                ext.record.sourceUrl!.isNotEmpty;
            final repoItem = repoByKey[ext.record.key];
            final hasUpdate =
                repoItem != null &&
                _isVersionNewer(repoItem.version, ext.metadata.version);
            return Card(
              color: context.appColors.cardColor,
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.extension_rounded,
                          color: context.appColors.settingsIconsColor,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${ext.metadata.name}  v${ext.metadata.version}',
                            style: TextStyle(
                              color: context.appColors.settingsTextColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (ext.metadata.isNsfw)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.redAccent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'NSFW',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Key: ${ext.record.key}'
                      '${ext.metadata.author.isNotEmpty ? ' • Author: ${ext.metadata.author}' : ''}',
                      style: TextStyle(
                        color: context.appColors.settingsTextColor.withValues(
                          alpha: 0.65,
                        ),
                        fontSize: 12,
                      ),
                    ),
                    if (ext.metadata.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        ext.metadata.description,
                        style: TextStyle(
                          color: context.appColors.settingsTextColor.withValues(
                            alpha: 0.85,
                          ),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (hasRemote && repoItem != null && hasUpdate)
                          TextButton.icon(
                            onPressed: isBusy
                                ? null
                                : () => _updateExtension(ext.record.key),
                            icon: const Icon(Icons.refresh_rounded, size: 17),
                            label: Text('Update (v${repoItem.version})'),
                          ),
                        TextButton.icon(
                          onPressed: isBusy
                              ? null
                              : () => _uninstallExtension(ext),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 17,
                            color: Colors.redAccent,
                          ),
                          label: const Text(
                            'Uninstall',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
