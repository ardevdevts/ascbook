import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../library/library_store.dart';
import '../sync/google_drive_auth.dart';
import '../sync/google_drive_sync.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// Connect a Google account and sync the library through the user's Drive.
class GoogleDriveSettingsScreen extends StatefulWidget {
  const GoogleDriveSettingsScreen({
    super.key,
    required this.settings,
    required this.store,
  });

  final AppSettingsController settings;
  final LibraryStore store;

  @override
  State<GoogleDriveSettingsScreen> createState() =>
      _GoogleDriveSettingsScreenState();
}

class _GoogleDriveSettingsScreenState extends State<GoogleDriveSettingsScreen> {
  final GoogleDriveAuth _auth = GoogleDriveAuth();
  final TextEditingController _clientId = TextEditingController();
  final TextEditingController _clientSecret = TextEditingController();

  late DriveSyncConfig _config = DriveSyncConfig();
  bool _loading = true;
  bool _busy = false;
  bool _connected = false;
  String _status = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _clientId.dispose();
    _clientSecret.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repository = widget.store.repository;
    if (repository == null) return;
    final config = DriveSyncConfig.load(repository);
    final tokens = await _auth.loadTokens();
    if (!mounted) return;
    setState(() {
      _config = config;
      _connected = tokens != null;
      _clientId.text = config.clientId.isNotEmpty
          ? config.clientId
          : _auth.defaultClientId;
      _clientSecret.text = config.clientSecret.isNotEmpty
          ? config.clientSecret
          : _auth.defaultClientSecret;
      _loading = false;
    });
  }

  Future<void> _connect() async {
    final repository = widget.store.repository;
    if (repository == null || _busy) return;
    final clientId = _clientId.text.trim();
    if (clientId.isEmpty) {
      _showMessage(AppStrings.googleDriveClientIdMissing);
      return;
    }
    final clientSecret = _clientSecret.text.trim();
    setState(() {
      _busy = true;
      _status = AppStrings.googleDriveOpeningBrowser;
    });
    try {
      final label = await _auth.connect(
        clientId: clientId,
        clientSecret: clientSecret,
      );
      _config
        ..clientId = clientId
        ..clientSecret = clientSecret
        ..account = label ?? ''
        ..save(repository);
      if (!mounted) return;
      setState(() => _connected = true);
      _showMessage(
        AppStrings.googleDriveConnectDone(
          _config.account.isEmpty ? 'Google Drive' : _config.account,
        ),
      );
    } on Object catch (error) {
      if (mounted) {
        _showMessage(AppStrings.googleDriveConnectFailed('$error'));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = '';
        });
      }
    }
  }

  Future<void> _disconnect() async {
    final repository = widget.store.repository;
    if (repository == null || _busy) return;
    await _auth.disconnect();
    _config
      ..account = ''
      ..save(repository);
    if (!mounted) return;
    setState(() => _connected = false);
    _showMessage(AppStrings.googleDriveDisconnected);
  }

  Future<void> _syncNow() async {
    final repository = widget.store.repository;
    if (repository == null || _busy || !_connected) return;
    setState(() {
      _busy = true;
      _status = AppStrings.googleDriveSyncing;
    });
    try {
      final service = GoogleDriveSyncService(
        rootDirectory: widget.store.rootDirectory,
        repository: repository,
        settings: widget.settings,
        auth: _auth,
      );
      final result = await service.sync(
        config: _config,
        onProgress: (message) {
          if (mounted) setState(() => _status = message);
        },
      );
      widget.store.reload();
      if (!mounted) return;
      setState(() {});
      _showMessage(
        AppStrings.googleDriveSyncDone(
          result.pulledBooks,
          result.uploadedFiles,
        ),
      );
    } on Object catch (error) {
      if (mounted) {
        _showMessage(AppStrings.googleDriveSyncFailed('$error'));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = '';
        });
      }
    }
  }

  void _setIncludeBooks(bool value) {
    final repository = widget.store.repository;
    if (repository == null) return;
    setState(() {
      _config.includeBooks = value;
      _config.save(repository);
    });
  }

  String _lastSyncText(ThemeData theme) {
    final time = _config.lastSyncAt;
    if (time == null) return AppStrings.googleDriveNeverSynced;
    final local = DateTime.fromMillisecondsSinceEpoch(time).toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return AppStrings.googleDriveLastSync(
      '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final divider = Divider(
      height: 0.6,
      thickness: 0.6,
      indent: 14,
      color: scheme.outlineVariant,
    );
    final rows = <Widget>[
      if (_busy)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ClipRRect(
                borderRadius: BorderRadius.all(Radius.circular(2)),
                child: LinearProgressIndicator(),
              ),
              const SizedBox(height: 8),
              Text(
                _status.isEmpty ? AppStrings.googleDriveSyncing : _status,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      if (_busy) divider,
      if (_loading)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_connected) ...[
        ListTile(
          leading: const Icon(AppIcons.cloud, size: 20),
          title: Text(
            _config.account.isEmpty
                ? AppStrings.googleDriveConnected
                : AppStrings.googleDriveConnectedAs(_config.account),
          ),
          subtitle: Text(_lastSyncText(theme)),
        ),
        divider,
        ListTile(
          leading: const Icon(AppIcons.sync, size: 20),
          title: const Text(AppStrings.googleDriveSyncNow),
          enabled: !_busy,
          onTap: _syncNow,
        ),
        divider,
        SwitchListTile(
          secondary: const Icon(AppIcons.upload, size: 20),
          title: const Text(AppStrings.googleDriveIncludeBooks),
          subtitle: const Text(AppStrings.googleDriveIncludeBooksHint),
          value: _config.includeBooks,
          onChanged: _busy ? null : _setIncludeBooks,
        ),
        divider,
        ListTile(
          leading: const Icon(AppIcons.delete, size: 20),
          title: const Text(AppStrings.googleDriveDisconnect),
          enabled: !_busy,
          onTap: _disconnect,
        ),
      ] else ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
          child: Text(
            AppStrings.googleDriveSetupHelp,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
          child: TextField(
            controller: _clientId,
            enabled: !_busy,
            decoration: const InputDecoration(
              labelText: AppStrings.googleDriveClientIdLabel,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: TextField(
            controller: _clientSecret,
            enabled: !_busy,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: AppStrings.googleDriveClientSecretLabel,
            ),
          ),
        ),
        divider,
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: _busy ? null : _connect,
              child: const Text(AppStrings.googleDriveConnect),
            ),
          ),
        ),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.googleDriveSection)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const SettingsSectionHeader(
                title: AppStrings.googleDriveSection,
                description: AppStrings.googleDriveDescription,
              ),
              SettingsPanel(children: rows),
            ],
          ),
        ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
