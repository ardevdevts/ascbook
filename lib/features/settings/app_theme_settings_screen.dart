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

  Future<void> _openColorPicker() async {
    final hex = await showDialog<String>(
      context: context,
      builder: (_) =>
          _AccentColorPickerDialog(initialColor: settings.appAccentColor),
    );
    if (hex != null && mounted) _selectAccent(hex);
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
                            icon: AppIcon(AppIcons.lightMode, size: 18),
                            label: AppStrings.themeLight,
                          ),
                          M3ESegment(
                            value: 'dark',
                            icon: AppIcon(AppIcons.darkMode, size: 18),
                            label: AppStrings.themeDark,
                          ),
                          M3ESegment(
                            value: 'system',
                            icon: AppIcon(AppIcons.systemMode, size: 18),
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
                    ...[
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
                              style: theme.textTheme.bodyLargeEmphasized,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppStrings.appAccentDescription,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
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
                                M3EButton.text(
                                  onPressed: _openColorPicker,
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AppIcon(AppIcons.palette, size: 18),
                                      SizedBox(width: 6),
                                      Text(AppStrings.appAccentPickColor),
                                    ],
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
                ? AppIcon(AppIcons.check, size: 20, color: checkColor)
                : null,
          ),
        ),
      ),
    );
  }
}

/// Custom accent picker: live preview plus hue/saturation/lightness sliders
/// and a synced hex field. Returns the chosen `#RRGGBB` on confirmation.
class _AccentColorPickerDialog extends StatefulWidget {
  const _AccentColorPickerDialog({required this.initialColor});

  final Color initialColor;

  @override
  State<_AccentColorPickerDialog> createState() =>
      _AccentColorPickerDialogState();
}

class _AccentColorPickerDialogState extends State<_AccentColorPickerDialog> {
  late Color _color;
  late HSLColor _hsl;
  late final TextEditingController _hexController;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
    _hsl = HSLColor.fromColor(_color);
    _hexController = TextEditingController(text: colorToHex(_color));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  void _setHsl(HSLColor hsl) {
    setState(() {
      _hsl = hsl;
      _color = hsl.toColor();
      _hexController.text = colorToHex(_color);
    });
  }

  void _onHexChanged(String value) {
    if (!isValidHexColor(value)) return;
    final picked = parseHexColor(value);
    setState(() {
      _color = picked;
      _hsl = HSLColor.fromColor(picked);
    });
  }

  Widget _sliderRow(
    BuildContext context,
    String label,
    double value,
    double min,
    double max,
    String display,
    ValueChanged<double> onChanged,
  ) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(label, style: theme.textTheme.labelLarge),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: _color,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            display,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelLarge,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AlertDialog(
      title: const Text(AppStrings.appAccentSection),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 56,
              decoration: BoxDecoration(
                color: _color,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant),
              ),
            ),
            const SizedBox(height: 16),
            _sliderRow(
              context,
              'Hue',
              _hsl.hue,
              0,
              360,
              '${_hsl.hue.round()}°',
              (value) => _setHsl(_hsl.withHue(value)),
            ),
            _sliderRow(
              context,
              'Saturation',
              _hsl.saturation,
              0,
              1,
              '${(_hsl.saturation * 100).round()}%',
              (value) => _setHsl(_hsl.withSaturation(value)),
            ),
            _sliderRow(
              context,
              'Lightness',
              _hsl.lightness,
              0,
              1,
              '${(_hsl.lightness * 100).round()}%',
              (value) => _setHsl(_hsl.withLightness(value)),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _hexController,
              autocorrect: false,
              enableSuggestions: false,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onChanged: _onHexChanged,
              decoration: const InputDecoration(
                labelText: AppStrings.appAccentHexLabel,
              ),
              validator: (value) =>
                  isValidHexColor(value ?? '') ? null : AppStrings.invalidColor,
            ),
          ],
        ),
      ),
      actions: [
        M3EButton.text(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancel),
        ),
        M3EButton.filled(
          onPressed: () => Navigator.of(context).pop(colorToHex(_color)),
          child: const Text(AppStrings.ok),
        ),
      ],
    );
  }
}
