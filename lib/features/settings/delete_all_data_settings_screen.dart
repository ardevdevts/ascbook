import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart' hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../library/library_store.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// Destructive settings: delete all app data with confirmation.
class DeleteAllDataSettingsScreen extends StatefulWidget {
  const DeleteAllDataSettingsScreen({
    super.key,
    required this.settings,
    required this.store,
  });

  final AppSettingsController settings;
  final LibraryStore store;

  @override
  State<DeleteAllDataSettingsScreen> createState() =>
      _DeleteAllDataSettingsScreenState();
}

class _DeleteAllDataSettingsScreenState
    extends State<DeleteAllDataSettingsScreen> {
  AppSettingsController get settings => widget.settings;
  LibraryStore get store => widget.store;

  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: M3EAppBar.top(
        leading: const AppBackButton(),
        title: const Text(AppStrings.deleteAllDataSection),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const SettingsSectionHeader(
                title: AppStrings.deleteAllDataSection,
                description: AppStrings.deleteAllDataDescription,
              ),
              SettingsPanel(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    leading: Icon(
                      AppIcons.delete,
                      size: 20,
                      color: scheme.error,
                    ),
                    title: Text(
                      AppStrings.deleteAllData,
                      style: TextStyle(
                        color: scheme.error,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    enabled: !_busy,
                    onTap: _deleteAllData,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteAllData() async {
    if (_busy) return;
    final counts = store.repository?.dataCounts();
    if (counts == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        Widget line(String text) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•  '),
              Expanded(child: Text(text)),
            ],
          ),
        );
        return AlertDialog(
          title: const Text(AppStrings.deleteAllDataTitle),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(AppStrings.deleteAllDataIntro),
                  line(AppStrings.deleteAllBooksLine(counts.books)),
                  line(AppStrings.deleteAllSessionsLine(counts.sessions)),
                  line(AppStrings.deleteAllNotesLine(counts.notes)),
                  line(AppStrings.deleteAllOtherLine),
                  const SizedBox(height: 12),
                  Text(
                    AppStrings.deleteAllCannotUndo,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            M3EButton.text(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(AppStrings.cancel),
            ),
            M3EButton.filled(
              decoration: M3EButtonDecoration(
                backgroundColor: WidgetStatePropertyAll(
                  theme.colorScheme.error,
                ),
                foregroundColor: WidgetStatePropertyAll(
                  theme.colorScheme.onError,
                ),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(AppStrings.deleteAllData),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await store.deleteAllData();
      final repository = store.repository;
      if (repository != null) settings.resetForNewLibrary(repository);
      if (mounted) _showMessage(AppStrings.deleteAllDone);
    } on Object {
      if (mounted) _showMessage(AppStrings.deleteAllFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
