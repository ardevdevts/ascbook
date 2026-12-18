import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import '../../core/app_icons.dart';

/// Full-width bottom bar with page navigation and quick drawers for contents,
/// theme, layout, and font.
///
/// Shows the reading progress and page position above the buttons when given.
/// Previous and next are disabled when their callback is `null`.
class ReaderBottomBar extends StatelessWidget {
  const ReaderBottomBar({
    super.key,
    required this.colors,
    required this.onContents,
    required this.onTheme,
    required this.onLayout,
    required this.onFont,
    this.onBookmark,
    this.onPrevious,
    this.onNext,
    this.progress,
    this.pageLabel,
  });

  final ReaderColors colors;
  final VoidCallback onContents;
  final VoidCallback onTheme;
  final VoidCallback onLayout;
  final VoidCallback onFont;
  final VoidCallback? onBookmark;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final double? progress;
  final String? pageLabel;

  @override
  Widget build(BuildContext context) {
    final fg = colors.foregroundColor;
    Widget button(IconData icon, String label, VoidCallback? onTap) {
      return Expanded(
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: fg,
            shape: const RoundedRectangleBorder(),
            minimumSize: const Size.fromHeight(56),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: fg),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 12, color: fg)),
            ],
          ),
        ),
      );
    }

    Widget navButton(IconData icon, String tooltip, VoidCallback? onTap) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(
          icon,
          size: 28,
          color: onTap == null ? fg.withValues(alpha: 0.3) : fg,
        ),
      );
    }

    final value = progress?.clamp(0.0, 1.0);
    final showPosition =
        value != null ||
        pageLabel != null ||
        onPrevious != null ||
        onNext != null;
    return Material(
      color: colors.backgroundColor,
      elevation: 8,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: fg.withValues(alpha: 0.2))),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showPosition)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                  child: Row(
                    children: [
                      navButton(
                        AppIcons.chevronLeft,
                        AppStrings.previousPage,
                        onPrevious,
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (value != null)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: value,
                                  minHeight: 4,
                                  backgroundColor: fg.withValues(alpha: 0.15),
                                  color: fg,
                                ),
                              ),
                            if (pageLabel != null || value != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: pageLabel == null
                                          ? const SizedBox.shrink()
                                          : Text(
                                              pageLabel!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: fg,
                                                fontSize: 12,
                                              ),
                                            ),
                                    ),
                                    if (value != null)
                                      Text(
                                        '${(value * 100).round()}%',
                                        style: TextStyle(
                                          color: fg,
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      navButton(
                        AppIcons.chevronRight,
                        AppStrings.nextPage,
                        onNext,
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  button(
                    AppIcons.bookmarkAdd,
                    AppStrings.bookmarkAction,
                    onBookmark,
                  ),
                  button(
                    AppIcons.contents,
                    AppStrings.readerDrawerContents,
                    onContents,
                  ),
                  button(
                    AppIcons.theme,
                    AppStrings.readerDrawerTheme,
                    onTheme,
                  ),
                  button(
                    AppIcons.layout,
                    AppStrings.readerDrawerLayout,
                    onLayout,
                  ),
                  button(
                    AppIcons.font,
                    AppStrings.readerDrawerFont,
                    onFont,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-width top bar with a back button and the book title.
class ReaderTopBar extends StatelessWidget {
  const ReaderTopBar({
    super.key,
    required this.colors,
    required this.title,
    this.trailing,
  });

  final ReaderColors colors;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final fg = colors.foregroundColor;
    return Material(
      color: colors.backgroundColor,
      elevation: 4,
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: fg.withValues(alpha: 0.2))),
        ),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                IconButton(
                  tooltip: AppStrings.back,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(AppIcons.back, color: fg),
                ),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (trailing != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: DefaultTextStyle(
                      style: TextStyle(color: fg, fontSize: 13),
                      child: trailing!,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets the reader pick a saved reader theme.
Future<void> showReaderThemeDrawer(
  BuildContext context, {
  required AppSettingsController settings,
}) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.readerThemesSection,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final preset in settings.readerThemes)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: _ThemeSwatch(preset: preset),
                          title: Text(preset.name),
                          selected: settings.selectedReaderThemeId == preset.id,
                          trailing: settings.selectedReaderThemeId == preset.id
                              ? const Icon(AppIcons.checkCircle, size: 20)
                              : null,
                          onTap: () {
                            settings.selectReaderTheme(preset.id);
                            Navigator.of(sheetContext).pop();
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Layout quick drawer. EPUB has reading mode and margins; PDF shows a note.
Future<void> showReaderLayoutDrawer(
  BuildContext context, {
  required bool isEpub,
  required String mode,
  required double margin,
  required ValueChanged<String> onModeChanged,
  required ValueChanged<double> onMarginChanged,
}) {
  var selectedMode = mode;
  var selectedMargin = margin;
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheetState) {
        final theme = Theme.of(context);
        String marginKey(double value) {
          if (value <= 16) return 'compact';
          if (value >= 32) return 'wide';
          return 'normal';
        }

        final currentMargin = marginKey(selectedMargin);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.readerDrawerLayout,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (!isEpub)
                  const Text(AppStrings.layoutPdfNote)
                else ...[
                  Text(
                    AppStrings.readingModeLabel,
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in const [
                        ('single', AppStrings.modeSinglePage),
                        ('spread', AppStrings.modeSpread),
                        ('scroll', AppStrings.modeScroll),
                      ])
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: selectedMode == entry.$1,
                          onSelected: (_) {
                            setSheetState(() => selectedMode = entry.$1);
                            onModeChanged(entry.$1);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    AppStrings.marginsLabel,
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in const [
                        ('compact', 12.0, AppStrings.marginCompact),
                        ('normal', 24.0, AppStrings.marginNormal),
                        ('wide', 40.0, AppStrings.marginWide),
                      ])
                        ChoiceChip(
                          label: Text(entry.$3),
                          selected: currentMargin == entry.$1,
                          onSelected: (_) {
                            setSheetState(() => selectedMargin = entry.$2);
                            onMarginChanged(entry.$2);
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Font quick drawer with all typography settings (EPUB only).
Future<void> showReaderFontDrawer(
  BuildContext context, {
  required bool isEpub,
  required AppSettingsController settings,
  required VoidCallback onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final theme = Theme.of(context);
        final t = settings.typography;
        void update(ReaderTypography next) {
          settings.updateTypography(next);
          onChanged();
        }

        final maxHeight = MediaQuery.of(context).size.height * 0.8;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppStrings.readerDrawerFont,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      if (isEpub)
                        TextButton(
                          onPressed: () {
                            settings.resetTypography();
                            onChanged();
                          },
                          child: const Text(AppStrings.resetDefaults),
                        ),
                      IconButton(
                        tooltip: AppStrings.close,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(AppIcons.close),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: !isEpub
                        ? const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text(AppStrings.fontPdfNote),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const _SettingLabel(AppStrings.fontFamilyLabel),
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                title: Text(
                                  t.fontFamily ?? AppStrings.publisherDefault,
                                ),
                                trailing: const Icon(AppIcons.chevronDown),
                                onTap: () async {
                                  final family = await showDialog<String>(
                                    context: context,
                                    builder: (_) => _FontFamilyDialog(
                                      settings: settings,
                                      current: t.fontFamily,
                                    ),
                                  );
                                  if (family == null || !context.mounted)
                                    return;
                                  update(
                                    settings.typography.copyWith(
                                      fontFamily: family.isEmpty
                                          ? null
                                          : family,
                                    ),
                                  );
                                },
                              ),
                              if (t.fontFamily != null)
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: const Text(
                                    AppStrings.preserveHeadingFontsLabel,
                                  ),
                                  value: t.preserveHeadingFonts,
                                  onChanged: (value) => update(
                                    t.copyWith(preserveHeadingFonts: value),
                                  ),
                                ),
                              const _SettingLabel(AppStrings.fontWeightLabel),
                              _ChoiceRow<int?>(
                                options: const [
                                  (null, AppStrings.weightDefault),
                                  (300, AppStrings.weightLight),
                                  (400, AppStrings.weightRegular),
                                  (500, AppStrings.weightMedium),
                                  (600, AppStrings.weightSemiBold),
                                  (700, AppStrings.weightBold),
                                  (800, AppStrings.weightExtraBold),
                                  (900, AppStrings.weightBlack),
                                ],
                                selected: t.fontWeight,
                                onSelected: (value) =>
                                    update(t.copyWith(fontWeight: value)),
                              ),
                              const _SettingLabel(AppStrings.fontSizeLabel),
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: AppStrings.decreaseFont,
                                    onPressed: t.fontScale <= 0.7
                                        ? null
                                        : () => update(
                                            t.copyWith(
                                              fontScale: (t.fontScale - 0.1)
                                                  .clamp(0.7, 2),
                                            ),
                                          ),
                                    icon: const Icon(AppIcons.fontDecrease),
                                  ),
                                  SizedBox(
                                    width: 64,
                                    child: Text(
                                      '${(t.fontScale * 100).round()}%',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: AppStrings.increaseFont,
                                    onPressed: t.fontScale >= 2
                                        ? null
                                        : () => update(
                                            t.copyWith(
                                              fontScale: (t.fontScale + 0.1)
                                                  .clamp(0.7, 2),
                                            ),
                                          ),
                                    icon: const Icon(AppIcons.fontIncrease),
                                  ),
                                ],
                              ),
                              const _SettingLabel(AppStrings.lineSpacingLabel),
                              _ChoiceRow<double?>(
                                options: const [
                                  (null, AppStrings.defaultOption),
                                  (1.2, AppStrings.spacingTight),
                                  (1.5, AppStrings.spacingNormal),
                                  (1.8, AppStrings.spacingRelaxed),
                                ],
                                selected: t.lineHeight,
                                onSelected: (value) =>
                                    update(t.copyWith(lineHeight: value)),
                              ),
                              const _SettingLabel(AppStrings.alignmentLabel),
                              _ChoiceRow<String?>(
                                options: const [
                                  (null, AppStrings.defaultOption),
                                  ('start', AppStrings.alignStart),
                                  ('left', AppStrings.alignLeft),
                                  ('center', AppStrings.alignCenter),
                                  ('right', AppStrings.alignRight),
                                  ('justify', AppStrings.alignJustify),
                                ],
                                selected: t.textAlign,
                                onSelected: (value) =>
                                    update(t.copyWith(textAlign: value)),
                              ),
                              const _SettingLabel(AppStrings.hyphenationLabel),
                              _ChoiceRow<bool?>(
                                options: const [
                                  (null, AppStrings.defaultOption),
                                  (true, AppStrings.onOption),
                                  (false, AppStrings.offOption),
                                ],
                                selected: t.hyphenation,
                                onSelected: (value) =>
                                    update(t.copyWith(hyphenation: value)),
                              ),
                              const _SettingLabel(
                                AppStrings.paragraphSpacingLabel,
                              ),
                              _ChoiceRow<double?>(
                                options: const [
                                  (null, AppStrings.defaultOption),
                                  (0.0, AppStrings.optionNone),
                                  (0.5, AppStrings.optionSmall),
                                  (1.0, AppStrings.optionLarge),
                                ],
                                selected: t.paragraphSpacing,
                                onSelected: (value) =>
                                    update(t.copyWith(paragraphSpacing: value)),
                              ),
                              const _SettingLabel(AppStrings.textIndentLabel),
                              _ChoiceRow<double?>(
                                options: const [
                                  (null, AppStrings.defaultOption),
                                  (0.0, AppStrings.optionNone),
                                  (1.0, AppStrings.optionSmall),
                                  (1.5, AppStrings.optionLarge),
                                ],
                                selected: t.textIndent,
                                onSelected: (value) =>
                                    update(t.copyWith(textIndent: value)),
                              ),
                              const _SettingLabel(
                                AppStrings.letterSpacingLabel,
                              ),
                              _ChoiceRow<double?>(
                                options: const [
                                  (null, AppStrings.defaultOption),
                                  (-0.02, AppStrings.optionTight),
                                  (0.04, AppStrings.optionWide),
                                  (0.08, AppStrings.optionWider),
                                ],
                                selected: t.letterSpacing,
                                onSelected: (value) =>
                                    update(t.copyWith(letterSpacing: value)),
                              ),
                              const _SettingLabel(AppStrings.wordSpacingLabel),
                              _ChoiceRow<double?>(
                                options: const [
                                  (null, AppStrings.defaultOption),
                                  (-0.05, AppStrings.optionNarrow),
                                  (0.1, AppStrings.optionWide),
                                  (0.2, AppStrings.optionWider),
                                ],
                                selected: t.wordSpacing,
                                onSelected: (value) =>
                                    update(t.copyWith(wordSpacing: value)),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _SettingLabel extends StatelessWidget {
  const _SettingLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Text(text, style: Theme.of(context).textTheme.labelLarge),
    );
  }
}

class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          ChoiceChip(
            label: Text(option.$2),
            selected: selected == option.$1,
            onSelected: (_) => onSelected(option.$1),
          ),
      ],
    );
  }
}

class _FontFamilyDialog extends StatefulWidget {
  const _FontFamilyDialog({required this.settings, required this.current});

  final AppSettingsController settings;
  final String? current;

  @override
  State<_FontFamilyDialog> createState() => _FontFamilyDialogState();
}

class _FontFamilyDialogState extends State<_FontFamilyDialog> {
  final _search = TextEditingController();
  List<String> _system = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final fonts = await widget.settings.systemFontFamilies();
    if (!mounted) return;
    setState(() {
      _system = fonts;
      _loading = false;
    });
  }

  Future<void> _import() async {
    final fonts = await widget.settings.importFonts();
    if (!mounted || fonts.isEmpty) return;
    Navigator.of(context).pop(fonts.last.family);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final imported = [
      for (final font in widget.settings.importedFonts)
        if (query.isEmpty || font.family.toLowerCase().contains(query))
          font.family,
    ];
    final system = [
      for (final family in _system)
        if (query.isEmpty || family.toLowerCase().contains(query)) family,
    ];
    return Dialog(
      child: SizedBox(
        width: 440,
        height: 560,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.fontFamilyLabel,
                      style:
                          theme.dialogTheme.titleTextStyle ??
                          theme.textTheme.titleLarge,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _import,
                    icon: const Icon(AppIcons.upload, size: 18),
                    label: const Text(AppStrings.importFont),
                  ),
                  IconButton(
                    tooltip: AppStrings.close,
                    icon: const Icon(AppIcons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _search,
                decoration: const InputDecoration(
                  prefixIcon: Icon(AppIcons.search),
                  hintText: AppStrings.searchFontsHint,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      children: [
                        ListTile(
                          leading: const Icon(AppIcons.book),
                          title: const Text(AppStrings.publisherDefault),
                          trailing: widget.current == null
                              ? const Icon(AppIcons.check)
                              : null,
                          onTap: () => Navigator.of(context).pop(''),
                        ),
                        if (imported.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                            child: Text(
                              AppStrings.importedFontsLabel,
                              style: theme.textTheme.labelMedium,
                            ),
                          ),
                          for (final family in imported)
                            ListTile(
                              leading: const Icon(AppIcons.fontDownload),
                              title: Text(family),
                              trailing: widget.current == family
                                  ? const Icon(AppIcons.check)
                                  : null,
                              onTap: () => Navigator.of(context).pop(family),
                            ),
                        ],
                        if (system.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                            child: Text(
                              AppStrings.systemFontsLabel,
                              style: theme.textTheme.labelMedium,
                            ),
                          ),
                          for (final family in system)
                            ListTile(
                              title: Text(family),
                              trailing: widget.current == family
                                  ? const Icon(AppIcons.check)
                                  : null,
                              onTap: () => Navigator.of(context).pop(family),
                            ),
                        ],
                        if (system.isEmpty &&
                            imported.isEmpty &&
                            query.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: Text(AppStrings.noFontsFound)),
                          ),
                      ],
                    ),
            ),
          ],
        ),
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
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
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
          style: TextStyle(
            color: colors.foregroundColor,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
