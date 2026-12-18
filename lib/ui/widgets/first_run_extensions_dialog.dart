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
  final Set<String> _selectedKeys = {};
  final Set<String> _installedKeys = {};

  List<JsRepoExtensionItem> _items = const [];
  bool _isLoadingIndex = true;
  bool _isInstalling = false;
  String? _errorMessage;
  int _installDone = 0;
  int _installTotal = 0;
  String _currentInstallName = '';

  @override
  void initState() {
    super.initState();
    _initAndFetch();
  }

  Future<void> _initAndFetch() async {
    final existing = await JsExtensionManager.instance.getAllExtensions();
    if (!mounted) return;
    _installedKeys
      ..clear()
      ..addAll(existing.map((e) => e.key));
    await _fetchIndex();
  }

  Future<void> _fetchIndex() async {
    setState(() {
      _isLoadingIndex = true;
      _errorMessage = null;
    });
    try {
      final items = await JsExtensionManager.instance.fetchRepoIndex(
        kOfficialExtensionRepoUrl,
      );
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
    final screenSize = MediaQuery.sizeOf(context);
    final isCompact = screenSize.width < 480;
    final chipStyle = const TextStyle(fontSize: 12);

    return AlertDialog(
      backgroundColor: context.appColors.cardColor,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 40,
        vertical: isCompact ? 16 : 24,
      ),
      titlePadding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 24,
        isCompact ? 16 : 20,
        isCompact ? 16 : 24,
        8,
      ),
      contentPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 16 : 24,
        vertical: 4,
      ),
      actionsPadding: EdgeInsets.fromLTRB(
        isCompact ? 12 : 20,
        8,
        isCompact ? 12 : 20,
        isCompact ? 12 : 16,
      ),
      title: Row(
        children: [
          Icon(
            Icons.extension_outlined,
            size: isCompact ? 20 : 24,
            color: context.appColors.settingsIconsColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Install Torrent Extensions',
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: isCompact ? 17 : 20,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: screenSize.height * (isCompact ? 0.68 : 0.6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Torrents Digger uses external extensions for sources. '
                'Choose which to install from the official index:',
                style: TextStyle(
                  color: textColor.withValues(alpha: 0.85),
                  fontSize: isCompact ? 12.5 : 13,
                ),
              ),
              const SizedBox(height: 8),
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
                Flexible(
                  child: SingleChildScrollView(
                    child: Container(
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
                  ),
                ),
              ] else if (_items.isEmpty) ...[
                Text(
                  'No extensions found in repository index.',
                  style: TextStyle(color: textColor.withValues(alpha: 0.75)),
                ),
              ] else ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      label: Text('Select Clean', style: chipStyle),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                      onPressed: _selectClean,
                    ),
                    ActionChip(
                      label: Text('Select All', style: chipStyle),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                      onPressed: _selectAll,
                    ),
                    ActionChip(
                      label: Text('Clear', style: chipStyle),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                      onPressed: _clearSelection,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Divider(height: 1, color: textColor.withValues(alpha: 0.12)),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _items.length,
                    itemBuilder: (ctx, index) {
                      final item = _items[index];
                      final checked = _selectedKeys.contains(item.key);
                      final alreadyInstalled = _installedKeys.contains(item.key);
                      return CheckboxListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -2),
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
                                overflow: TextOverflow.ellipsis,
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
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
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
                Divider(height: 1, color: textColor.withValues(alpha: 0.12)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        Row(
          children: [
            TextButton(
              onPressed: _isInstalling ? null : _openExtensionManager,
              style: isCompact
                  ? TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                    )
                  : null,
              child: Text(isCompact ? 'Manager' : 'Extension Manager'),
            ),
            const Spacer(),
            TextButton(
              onPressed: _isInstalling ? null : _skipSetup,
              style: isCompact
                  ? TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: Size.zero,
                    )
                  : null,
              child: const Text('Skip'),
            ),
            const SizedBox(width: 4),
            ElevatedButton(
              onPressed:
                  (_isInstalling || _isLoadingIndex || _selectedKeys.isEmpty)
                      ? null
                      : _installSelected,
              style: isCompact
                  ? ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    )
                  : null,
              child: Text('Install (${_selectedKeys.length})'),
            ),
          ],
        ),
      ],
    );
  }
}
