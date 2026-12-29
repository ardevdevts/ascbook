import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

const List<String> _accentSwatches = [
  AppSettingsController.defaultAccentHex,
  '#6750A4',
  '#006A6A',
  '#2E7D32',
  '#B26A00',
  '#B3261E',
  '#AD1457',
  '#4E342E',
];

/// App theme settings: app theme mode and app palette.
class AppThemeSettingsScreen extends StatefulWidget {
  const AppThemeSettingsScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  State<AppThemeSettingsScreen> createState() => _AppThemeSettingsScreenState();
}

class _AppThemeSettingsScreenState extends State<AppThemeSettingsScreen> {
  late final TextEditingController _accentController;
  late final FocusNode _accentFocus;

  AppSettingsController get settings => widget.settings;

  @override
  void initState() {
    super.initState();
    _accentController = TextEditingController(text: settings.appAccentHex);
    _accentFocus = FocusNode()..addListener(_syncAccentField);
  }

  @override
  void dispose() {
    _accentFocus.dispose();
    _accentController.dispose();
    super.dispose();
  }

  void _syncAccentField() {
    if (_accentFocus.hasFocus) return;
    _syncAccentText(settings.appAccentHex);
  }

  void _syncAccentText(String hex) {
    if (_accentController.text.trim().toUpperCase() == hex) return;
    _accentController.text = hex;
  }

  void _selectAccent(String hex) {
    _syncAccentText(hex);
    settings.setAppAccentColor(hex);
    setState(() {});
  }

  void _onAccentHexChanged(String value) {
    if (isValidHexColor(value)) {
      settings.setAppAccentColor(value);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: M3EAppBar.top(
          leading: const AppBackButton(),
          title: const Text(AppStrings.appThemeSection),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                const SettingsSectionHeader(
                  title: AppStrings.appThemeSection,
                  description: AppStrings.appThemeDescription,
                ),
                SettingsPanel(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: M3ESegmentedButton<String>(
                        segments: const [
                          M3ESegment(
                            value: 'light',
                            icon: Icon(AppIcons.lightMode, size: 18),
                            label: AppStrings.themeLight,
                          ),
                          M3ESegment(
                            value: 'dark',
                            icon: Icon(AppIcons.darkMode, size: 18),
                            label: AppStrings.themeDark,
                          ),
                          M3ESegment(
                            value: 'system',
                            icon: Icon(AppIcons.systemMode, size: 18),
                            label: AppStrings.themeSystem,
                          ),
                        ],
                        selected: {settings.appThemeMode},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          settings.setAppThemeMode(selection.first);
                        },
                      ),
                    ),
                    Divider(
                      height: 0.6,
                      thickness: 0.6,
                      indent: 16,
                      color: scheme.outlineVariant,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.appPaletteSection,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            AppStrings.appPaletteDescription,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 12.5,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: M3ESegmentedButton<bool>(
                        segments: const [
                          M3ESegment(
                            value: false,
                            icon: Icon(AppIcons.tune, size: 18),
                            label: AppStrings.paletteNeutral,
                          ),
                          M3ESegment(
                            value: true,
                            icon: Icon(AppIcons.palette, size: 18),
                            label: AppStrings.paletteDynamic,
                          ),
                        ],
                        selected: {settings.usesDynamicColors},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          settings.setAppColorScheme(
                            selection.first ? 'dynamic' : 'neutral',
                          );
                        },
                      ),
                    ),
                    if (!settings.usesDynamicColors) ...[
                      Divider(
                        height: 0.6,
                        thickness: 0.6,
                        indent: 16,
                        color: scheme.outlineVariant,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.appAccentSection,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppStrings.appAccentDescription,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12.5,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (final hex in _accentSwatches)
                                  _AccentSwatch(
                                    hex: hex,
                                    selected: settings.appAccentHex == hex,
                                    onTap: () => _selectAccent(hex),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SizedBox(
                                  width: 180,
                                  child: TextFormField(
                                    controller: _accentController,
                                    focusNode: _accentFocus,
                                    decoration: const InputDecoration(
                                      labelText: AppStrings.appAccentHexLabel,
                                    ),
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    autovalidateMode:
                                        AutovalidateMode.onUserInteraction,
                                    onChanged: _onAccentHexChanged,
                                    validator: (value) =>
                                        isValidHexColor(value ?? '')
                                        ? null
                                        : AppStrings.invalidColor,
                                  ),
                                ),
                                if (settings.appAccentHex !=
                                    AppSettingsController.defaultAccentHex)
                                  M3EButton.text(
                                    onPressed: () => _selectAccent(
                                      AppSettingsController.defaultAccentHex,
                                    ),
                                    child: const Text(
                                      AppStrings.appAccentReset,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (settings.usesDynamicColors) ...[
                      Divider(
                        height: 0.6,
                        thickness: 0.6,
                        indent: 16,
                        color: scheme.outlineVariant,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.appDynamicVariantSection,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppStrings.appDynamicVariantDescription,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12.5,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: M3EChipGroup(
                          groupLabel: AppStrings.appDynamicVariantSection,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final variant
                                  in AppDynamicColorVariant.values)
                                M3EChip(
                                  label: AppStrings.appDynamicVariantLabel(
                                    variant.id,
                                  ),
                                  type: M3EChipType.filter,
                                  selected:
                                      settings.appDynamicVariant == variant,
                                  onPressed: () =>
                                      settings.setAppDynamicVariant(variant),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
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

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.hex,
    required this.selected,
    required this.onTap,
  });

  final String hex;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = parseHexColor(hex);
    final checkColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return M3ETooltip(
      message: hex,
      child: Semantics(
        button: true,
        selected: selected,
        label: hex,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.onSurface : scheme.outlineVariant,
                width: selected ? 3 : 1,
              ),
            ),
            child: selected
                ? Icon(AppIcons.check, size: 20, color: checkColor)
                : null,
          ),
        ),
      ),
    );
  }
}
