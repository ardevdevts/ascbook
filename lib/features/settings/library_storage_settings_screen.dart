import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../library/library_location.dart';
import '../library/library_store.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// Library storage settings: location, used space, and change location.
class LibraryStorageSettingsScreen extends StatefulWidget {
  const LibraryStorageSettingsScreen({
    super.key,
    required this.settings,
    required this.store,
  });

  final AppSettingsController settings;
  final LibraryStore store;

  @override
  State<LibraryStorageSettingsScreen> createState() =>
      _LibraryStorageSettingsScreenState();
}

class _LibraryStorageSettingsScreenState
    extends State<LibraryStorageSettingsScreen> {
  AppSettingsController get settings => widget.settings;
  LibraryStore get store => widget.store;

  bool _busy = false;
  int? _usedBytes;

  @override
  void initState() {
    super.initState();
    _refreshStorage();
  }

  Future<void> _refreshStorage() async {
    try {
      final bytes = await store.usedSpaceBytes();
      if (mounted) setState(() => _usedBytes = bytes);
    } on Object {
      if (mounted) setState(() => _usedBytes = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final path = store.rootDirectory.path;
    return Scaffold(
      appBar: M3EAppBar.top(
        leading: const AppBackButton(),
        title: const Text(AppStrings.libraryStorageSection),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const SettingsSectionHeader(
                title: AppStrings.libraryStorageSection,
                description: AppStrings.libraryStorageDescription,
              ),
              SettingsPanel(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    leading: const AppIcon(AppIcons.folder, size: 20),
                    title: const Text(AppStrings.libraryLocationLabel),
                    subtitle: Text(
                      isDesktopPlatform
                          ? path
                          : AppStrings.libraryMobileStorageNote,
                    ),
                  ),
                  Divider(
                    height: 0.6,
                    thickness: 0.6,
                    indent: 16,
                    color: scheme.outlineVariant,
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    leading: const AppIcon(AppIcons.archive, size: 20),
                    title: const Text(AppStrings.libraryUsedSpaceLabel),
                    trailing: Text(
                      _usedBytes == null
                          ? '…'
                          : formatStorageBytes(_usedBytes!),
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  if (isDesktopPlatform) ...[
                    Divider(
                      height: 0.6,
                      thickness: 0.6,
                      indent: 16,
                      color: scheme.outlineVariant,
                    ),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      leading: const AppIcon(AppIcons.folder, size: 20),
                      title: const Text(AppStrings.changeLocation),
                      trailing: AppIcon(
                        AppIcons.chevronRight,
                        size: 18,
                        color: scheme.outline,
                      ),
                      onTap: _busy ? null : _changeLocation,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _changeLocation() async {
    final folderUri = await FilePicker.pickDirectory();
    if (folderUri == null || !mounted) return;
    final String path;
    try {
      path = folderUri.toFilePath();
    } on UnsupportedError {
      return;
    }
    if (path == store.rootDirectory.path) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.moveLibraryTitle),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(AppStrings.moveLibraryBody),
              const SizedBox(height: 8),
              Text(path, style: Theme.of(dialogContext).textTheme.bodySmall),
            ],
          ),
        ),
        actions: [
          M3EButton.text(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text(AppStrings.cancel),
          ),
          M3EButton.text(
            onPressed: () => Navigator.of(dialogContext).pop('empty'),
            child: const Text(AppStrings.useEmptyLibrary),
          ),
          M3EButton.filled(
            onPressed: () => Navigator.of(dialogContext).pop('move'),
            child: const Text(AppStrings.move),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final directory = Directory(path);
      if (choice == 'move') {
        await store.moveTo(directory);
      } else {
        await store.switchTo(directory);
      }
      await settings.load(store.repository!);
      await _refreshStorage();
      if (mounted) _showMessage(AppStrings.libraryLocationChanged);
    } on Object {
      if (mounted) _showMessage(AppStrings.libraryLocationFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
