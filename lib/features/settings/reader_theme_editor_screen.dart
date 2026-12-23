import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import 'app_settings.dart';
import '../../core/app_icons.dart';
import '../../core/app_surfaces.dart';
import 'settings_widgets.dart';

const List<String> _swatches = [
  '#FFFFFF',
  '#F4ECD8',
  '#FAF3E0',
  '#E8F0E8',
  '#E6EEF5',
  '#F5E6E8',
  '#CCCCCC',
  '#808080',
  '#5B4636',
  '#2B2620',
  '#333333',
  '#121212',
  '#000000',
  '#8B0000',
  '#1E3A5F',
  '#1A5C3A',
];

/// Creates or edits a reader theme with light and dark variants (FR-TYP-08).
class ReaderThemeEditorScreen extends StatefulWidget {
  const ReaderThemeEditorScreen({
    super.key,
    required this.settings,
    this.theme,
  });

  final AppSettingsController settings;

  /// `null` creates a new theme.
  final ReaderThemePreset? theme;

  @override
  State<ReaderThemeEditorScreen> createState() =>
      _ReaderThemeEditorScreenState();
}

class _ReaderThemeEditorScreenState extends State<ReaderThemeEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _lightBackground;
  late final TextEditingController _lightForeground;
  late final TextEditingController _darkBackground;
  late final TextEditingController _darkForeground;

  @override
  void initState() {
    super.initState();
    final theme = widget.theme;
    _name = TextEditingController(text: theme?.name ?? '');
    _lightBackground = TextEditingController(
      text: theme?.light.background ?? '#FFFFFF',
    );
    _lightForeground = TextEditingController(
      text: theme?.light.foreground ?? '#1A1A1A',
    );
    _darkBackground = TextEditingController(
      text: theme?.dark.background ?? '#121212',
    );
    _darkForeground = TextEditingController(
      text: theme?.dark.foreground ?? '#E6E6E6',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _lightBackground.dispose();
    _lightForeground.dispose();
    _darkBackground.dispose();
    _darkForeground.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final existing = widget.theme;
    final preset = ReaderThemePreset(
      id: existing?.id ?? widget.settings.newThemeId(),
      name: _name.text.trim(),
      light: ReaderColors(
        background: _lightBackground.text.trim().toUpperCase(),
        foreground: _lightForeground.text.trim().toUpperCase(),
      ),
      dark: ReaderColors(
        background: _darkBackground.text.trim().toUpperCase(),
        foreground: _darkForeground.text.trim().toUpperCase(),
      ),
    );
    widget.settings.saveReaderTheme(preset, select: existing == null);
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final theme = widget.theme;
    if (theme == null) return;
    if (widget.settings.readerThemes.length <= 1) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.deleteTheme),
        content: Text(theme.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    widget.settings.deleteReaderTheme(theme.id);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lightContrast = ReaderColors(
      background: _lightBackground.text.trim().toUpperCase(),
      foreground: _lightForeground.text.trim().toUpperCase(),
    ).contrastRatio;
    final darkContrast = ReaderColors(
      background: _darkBackground.text.trim().toUpperCase(),
      foreground: _darkForeground.text.trim().toUpperCase(),
    ).contrastRatio;
    final canDelete =
        widget.theme != null && widget.settings.readerThemes.length > 1;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.theme == null
              ? AppStrings.newReaderTheme
              : AppStrings.editReaderTheme,
        ),
        actions: [
          if (widget.theme != null) ...[
            _TonalIconButton(
              icon: AppIcons.delete,
              tooltip: widget.settings.readerThemes.length <= 1
                  ? AppStrings.lastThemeError
                  : AppStrings.deleteTheme,
              onPressed: canDelete ? _delete : null,
            ),
            const SizedBox(width: 8),
          ],
          TextButton(onPressed: _save, child: const Text(AppStrings.save)),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: AppStrings.readerThemeName,
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? AppStrings.themeNameRequired
                      : null,
                ),
                const SizedBox(height: 24),
                Text(
                  AppStrings.previewLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Preview(
                        title: AppStrings.lightVariant,
                        background: _lightBackground.text,
                        foreground: _lightForeground.text,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Preview(
                        title: AppStrings.darkVariant,
                        background: _darkBackground.text,
                        foreground: _darkForeground.text,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  AppStrings.lightVariant,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                SettingsPanel(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _ColorField(
                      label: AppStrings.backgroundLabel,
                      controller: _lightBackground,
                      onChanged: _refresh,
                    ),
                    const SizedBox(height: 16),
                    _ColorField(
                      label: AppStrings.textColorLabel,
                      controller: _lightForeground,
                      onChanged: _refresh,
                    ),
                    if (lightContrast < 4.5) const _ContrastWarning(),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  AppStrings.darkVariant,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                SettingsPanel(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _ColorField(
                      label: AppStrings.backgroundLabel,
                      controller: _darkBackground,
                      onChanged: _refresh,
                    ),
                    const SizedBox(height: 16),
                    _ColorField(
                      label: AppStrings.textColorLabel,
                      controller: _darkForeground,
                      onChanged: _refresh,
                    ),
                    if (darkContrast < 4.5) const _ContrastWarning(),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TonalIconButton extends StatelessWidget {
  const _TonalIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: Material(
          color: scheme.surfaceContainerHighest,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(
                icon,
                size: 20,
                color: enabled
                    ? scheme.onSurface
                    : scheme.onSurface.withValues(alpha: 0.38),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorField extends StatelessWidget {
  const _ColorField({
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = controller.text.trim().toUpperCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final hex in _swatches)
              Tooltip(
                message: hex,
                child: InkWell(
                  customBorder: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  onTap: () {
                    controller.text = hex;
                    onChanged();
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: parseHexColor(hex),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: selected == hex
                            ? scheme.primary
                            : scheme.outlineVariant,
                        width: selected == hex ? 3 : 1,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: 180,
          child: TextFormField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: AppStrings.hexColorLabel,
            ),
            onChanged: (_) => onChanged(),
            validator: (value) =>
                isValidHexColor(value ?? '') ? null : AppStrings.invalidColor,
          ),
        ),
      ],
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.title,
    required this.background,
    required this.foreground,
  });

  final String title;
  final String background;
  final String foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final surfaces = AppSurfaces.of(context);
    final bg = parseHexColor(background, fallback: const Color(0xFFFFFFFF));
    final fg = parseHexColor(foreground, fallback: const Color(0xFF000000));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          height: 96,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: surfaces.hairline, width: 0.6),
          ),
          child: Text(
            AppStrings.sampleText,
            style: TextStyle(color: fg, fontSize: 14),
          ),
        ),
      ],
    );
  }
}

class _ContrastWarning extends StatelessWidget {
  const _ContrastWarning();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(AppIcons.warning, size: 18, color: scheme.error),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppStrings.lowContrastWarning,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.error,
                fontSize: 12.5,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
