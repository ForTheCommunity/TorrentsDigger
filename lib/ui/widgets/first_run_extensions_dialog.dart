import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:torrents_digger/blocs/customs_blocs/customs_dropdown_bloc/customs_bloc.dart';
import 'package:torrents_digger/blocs/sources_bloc/source_bloc.dart';
import 'package:torrents_digger/configs/extensions.dart';
import 'package:torrents_digger/js_extensions/js_extension_manager.dart';
import 'package:torrents_digger/models/models.dart';
import 'package:torrents_digger/routes/routes_name.dart';
import 'package:torrents_digger/ui/widgets/scaffold_messenger.dart';

Future<void> showFirstRunExtensionsDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => const FirstRunExtensionsDialog(),
  );
}

class FirstRunExtensionsDialog extends StatefulWidget {
  const FirstRunExtensionsDialog({super.key});

  @override
  State<FirstRunExtensionsDialog> createState() =>
      _FirstRunExtensionsDialogState();
}

class _FirstRunExtensionsDialogState extends State<FirstRunExtensionsDialog> {
  final TextEditingController _repoUrlController = TextEditingController();
  final Set<String> _selectedKeys = {};
  final Set<String> _installedKeys = {};

  List<JsRepoExtensionItem> _items = const [];
  bool _isLoadingIndex = true;
  bool _isInstalling = false;
  bool _showRepoField = false;
  String? _errorMessage;
  int _installDone = 0;
  int _installTotal = 0;
  String _currentInstallName = '';

  @override
  void initState() {
    super.initState();
    _initAndFetch();
  }

  @override
  void dispose() {
    _repoUrlController.dispose();
    super.dispose();
  }

  Future<void> _initAndFetch() async {
    final repoUrl = await JsExtensionManager.instance.getSavedRepoUrl();
    final existing = await JsExtensionManager.instance.getAllExtensions();
    if (!mounted) return;
    _repoUrlController.text = repoUrl;
    _installedKeys
      ..clear()
      ..addAll(existing.map((e) => e.key));
    await _fetchIndex();
  }

  Future<void> _fetchIndex() async {
    final url = _repoUrlController.text.trim();
    if (url.isEmpty) {
      setState(() {
        _isLoadingIndex = false;
        _errorMessage = 'Repository URL cannot be empty.';
      });
      return;
    }
    setState(() {
      _isLoadingIndex = true;
      _errorMessage = null;
    });
    try {
      final items = await JsExtensionManager.instance.fetchRepoIndex(url);
      if (!mounted) return;
      setState(() {
        _items = items;
        _isLoadingIndex = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingIndex = false;
        _errorMessage = e.toString();
      });
    }
  }

  void _selectClean() {
    setState(() {
      _selectedKeys
        ..clear()
        ..addAll(
          _items.where((e) => !e.isNsfw).map((e) => e.key),
        );
    });
  }

  void _selectAll() {
    setState(() {
      _selectedKeys
        ..clear()
        ..addAll(_items.map((e) => e.key));
    });
  }

  void _clearSelection() {
    setState(() => _selectedKeys.clear());
  }

  Future<void> _installSelected() async {
    final chosen =
        _items.where((item) => _selectedKeys.contains(item.key)).toList();
    if (chosen.isEmpty) return;

    setState(() {
      _isInstalling = true;
      _installDone = 0;
      _installTotal = chosen.length;
      _currentInstallName = chosen.first.name;
    });

    int successCount = 0;
    final failedNames = <String>[];

    for (final item in chosen) {
      if (!mounted) break;
      setState(() => _currentInstallName = item.name);
      try {
        await JsExtensionManager.instance.installFromUrl(item.url);
        successCount++;
      } catch (_) {
        failedNames.add(item.name);
      }
      if (mounted) {
        setState(() => _installDone++);
      }
    }

    await JsExtensionManager.instance.markFirstRunSetupDone();
    if (!mounted) return;

    context.read<SourceBloc>().add(LoadSources());
    context.read<CustomsBloc>().add(const CustomsEvent.loadCustoms());

    Navigator.of(context).pop();

    if (failedNames.isEmpty) {
      createSnackBar(
        message: 'Installed $successCount extension(s).',
        duration: 3,
      );
    } else {
      createSnackBar(
        message:
            'Installed $successCount extension(s); failed: ${failedNames.join(', ')}.',
        duration: 5,
      );
    }
  }

  Future<void> _skipSetup() async {
    await JsExtensionManager.instance.markFirstRunSetupDone();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _openExtensionManager() async {
    await JsExtensionManager.instance.markFirstRunSetupDone();
    if (!mounted) return;
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.pushNamed(RoutesName.jsExtensionsScreen);
  }

  @override
  Widget build(BuildContext context) {
    final textColor = context.appColors.generalTextColor;

    return AlertDialog(
      backgroundColor: context.appColors.cardColor,
      title: Row(
        children: [
          Icon(
            Icons.extension_outlined,
            color: context.appColors.settingsIconsColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Install Torrent Extensions',
              style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Torrents Digger uses external extensions for sources. '
                'Choose which extensions to install from the official index:',
                style: TextStyle(
                  color: textColor.withValues(alpha: 0.85),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: Icon(
                    _showRepoField ? Icons.expand_less : Icons.tune,
                    size: 16,
                  ),
                  label: Text(
                    _showRepoField
                        ? 'Hide Repository URL'
                        : 'Change Repository Index URL',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: _isInstalling
                      ? null
                      : () => setState(() => _showRepoField = !_showRepoField),
                ),
              ),
              if (_showRepoField) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _repoUrlController,
                        enabled: !_isInstalling && !_isLoadingIndex,
                        style: TextStyle(color: textColor, fontSize: 12.5),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(),
                          labelText: 'Repository index.json URL',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed:
                          (_isInstalling || _isLoadingIndex) ? null : _fetchIndex,
                      child: const Text('Fetch'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              if (_isInstalling) ...[
                LinearProgressIndicator(
                  value: _installTotal > 0 ? _installDone / _installTotal : null,
                ),
                const SizedBox(height: 8),
                Text(
                  'Installing $_installDone / $_installTotal: $_currentInstallName...',
                  style: TextStyle(color: textColor, fontSize: 13),
                ),
              ] else if (_isLoadingIndex) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ] else if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Could not load the official extension index:',
                        style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        onPressed: _fetchIndex,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ] else if (_items.isEmpty) ...[
                Text(
                  'No extensions found in repository index.',
                  style: TextStyle(color: textColor.withValues(alpha: 0.75)),
                ),
              ] else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      label: const Text('Select Clean', style: TextStyle(fontSize: 12)),
                      onPressed: _selectClean,
                    ),
                    ActionChip(
                      label: const Text('Select All', style: TextStyle(fontSize: 12)),
                      onPressed: _selectAll,
                    ),
                    ActionChip(
                      label: const Text('Clear', style: TextStyle(fontSize: 12)),
                      onPressed: _clearSelection,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _items.length,
                    itemBuilder: (ctx, index) {
                      final item = _items[index];
                      final checked = _selectedKeys.contains(item.key);
                      final alreadyInstalled = _installedKeys.contains(item.key);
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: checked,
                        onChanged: (val) {
                          setState(() {
                            if (val == true) {
                              _selectedKeys.add(item.key);
                            } else {
                              _selectedKeys.remove(item.key);
                            }
                          });
                        },
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${item.name} (v${item.version})',
                                style: TextStyle(
                                  color: textColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            if (item.isNsfw) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1,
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
                            if (alreadyInstalled) ...[
                              const SizedBox(width: 6),
                              const Text(
                                'Installed',
                                style: TextStyle(
                                  color: Colors.tealAccent,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: item.description != null &&
                                item.description!.isNotEmpty
                            ? Text(
                                item.description!,
                                style: TextStyle(
                                  color: textColor.withValues(alpha: 0.7),
                                  fontSize: 11.5,
                                ),
                              )
                            : null,
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isInstalling ? null : _openExtensionManager,
          child: const Text('Extension Manager'),
        ),
        TextButton(
          onPressed: _isInstalling ? null : _skipSetup,
          child: const Text('Skip'),
        ),
        ElevatedButton(
          onPressed: (_isInstalling || _isLoadingIndex || _selectedKeys.isEmpty)
              ? null
              : _installSelected,
          child: Text('Install (${_selectedKeys.length})'),
        ),
      ],
    );
  }
}
