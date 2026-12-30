import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import 'app_settings.dart';
import 'reader_theme_editor_screen.dart';
import 'settings_widgets.dart';
import '../../core/app_icon_button.dart';

/// Reader theme presets: select, edit, or add reader themes.
class ReaderThemesSettingsScreen extends StatefulWidget {
  const ReaderThemesSettingsScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  State<ReaderThemesSettingsScreen> createState() =>
      _ReaderThemesSettingsScreenState();
}

class _ReaderThemesSettingsScreenState
    extends State<ReaderThemesSettingsScreen> {
  AppSettingsController get settings => widget.settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final themes = settings.readerThemes;
        final rows = <Widget>[];
        for (final preset in themes) {
          if (rows.isNotEmpty) {
            rows.add(
              Divider(
                height: 0.6,
                thickness: 0.6,
                indent: 16,
                color: scheme.outlineVariant,
              ),
            );
          }
          final selected = settings.selectedReaderThemeId == preset.id;
          rows.add(
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              selected: selected,
              leading: _ThemeSwatch(preset: preset),
              title: Text(preset.name),
              subtitle: preset.id == AppSettingsController.dynamicThemeId
                  ? const Text(AppStrings.dynamicThemeNote)
                  : selected
                  ? const Text(AppStrings.themeSelected)
                  : null,
              onTap: () => settings.selectReaderTheme(preset.id),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AppIcon(
                        AppIcons.check,
                        size: 20,
                        color: scheme.primary,
                      ),
                    ),
                  if (preset.id != AppSettingsController.dynamicThemeId)
                    AppIconButton(
                      tooltip: AppStrings.editReaderTheme,
                      icon: const AppIcon(AppIcons.edit, size: 20),
                      variant: AppIconButtonVariant.standard,
                      size: AppIconButtonSize.xs,
                      onPressed: () => _openEditor(context, preset),
                    ),
                ],
              ),
            ),
          );
        }
        rows.add(
          Divider(
            height: 0.6,
            thickness: 0.6,
            indent: 16,
            color: scheme.outlineVariant,
          ),
        );
        rows.add(
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            leading: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: AppIcon(AppIcons.add, size: 20, color: scheme.primary),
            ),
            title: Text(
              AppStrings.newReaderTheme,
              style: theme.textTheme.bodyLargeEmphasized?.copyWith(
                color: scheme.primary,
              ),
            ),
            onTap: () => _openEditor(context, null),
          ),
        );
        return Scaffold(
          appBar: AppBar(
            leading: const AppBackButton(),
            title: const Text(AppStrings.readerThemesSection),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  const SettingsSectionHeader(
                    title: AppStrings.readerThemesSection,
                    description: AppStrings.readerThemesDescription,
                  ),
                  SettingsPanel(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              AppStrings.readerModeLabel,
                              style: theme.textTheme.bodyLargeEmphasized,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppStrings.readerModeDescription,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(
                                  value: 'light',
                                  icon: AppIcon(AppIcons.lightMode, size: 18),
                                  label: Text(AppStrings.themeLight),
                                ),
                                ButtonSegment(
                                  value: 'dark',
                                  icon: AppIcon(AppIcons.darkMode, size: 18),
                                  label: Text(AppStrings.themeDark),
                                ),
                                ButtonSegment(
                                  value: 'system',
                                  icon: AppIcon(AppIcons.systemMode, size: 18),
                                  label: Text(AppStrings.themeSystem),
                                ),
                              ],
                              selected: {settings.readerThemeMode},
                              showSelectedIcon: false,
                              onSelectionChanged: (selection) {
                                settings.setReaderThemeMode(selection.first);
                              },
                            ),
                          ],
                        ),
                      ),
                      Divider(
                        height: 0.6,
                        thickness: 0.6,
                        indent: 16,
                        color: scheme.outlineVariant,
                      ),
                      ...rows,
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _openEditor(BuildContext context, ReaderThemePreset? preset) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReaderThemeEditorScreen(settings: settings, theme: preset),
      ),
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({required this.preset});

  final ReaderThemePreset preset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = preset.id == AppSettingsController.dynamicThemeId
        ? ReaderColors(
            background: colorToHex(scheme.surface),
            foreground: colorToHex(scheme.onSurface),
          )
        : preset.light;
    final dark = preset.id == AppSettingsController.dynamicThemeId
        ? ReaderColors(
            background: colorToHex(scheme.inverseSurface),
            foreground: colorToHex(scheme.onInverseSurface),
          )
        : preset.dark;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(child: _Half(colors: light)),
          Expanded(child: _Half(colors: dark)),
        ],
      ),
    );
  }
}

class _Half extends StatelessWidget {
  const _Half({required this.colors});

  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: colors.backgroundColor,
      child: Center(
        child: Text(
          'A',
          style: Theme.of(context).textTheme.labelMediumEmphasized
              ?.copyWith(color: colors.foregroundColor),
        ),
      ),
    );
  }
}
