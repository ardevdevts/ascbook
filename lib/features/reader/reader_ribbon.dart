import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';

/// Full-width bottom bar with page navigation and quick drawers for contents,
/// theme, layout, and font.
///
/// Shows the reading progress and page position above the buttons when given.
/// Previous and next are disabled when their callback is `null`. Uses the
/// reader theme colors, not the app theme colors.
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
    final muted = fg.withValues(alpha: 0.65);
    final hairline = fg.withValues(alpha: 0.12);
    Widget button(IconData icon, String label, VoidCallback? onTap) {
      final enabled = onTap != null;
      return Expanded(
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: fg,
            disabledForegroundColor: fg.withValues(alpha: 0.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            minimumSize: const Size.fromHeight(56),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            overlayColor: fg.withValues(alpha: 0.08),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 20,
                color: enabled ? fg : fg.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: enabled ? fg : fg.withValues(alpha: 0.3),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget navButton(IconData icon, String tooltip, VoidCallback? onTap) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        style: IconButton.styleFrom(
          shape: const CircleBorder(),
          foregroundColor: fg,
          disabledForegroundColor: fg.withValues(alpha: 0.3),
        ),
        icon: Icon(
          icon,
          size: 24,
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
      elevation: 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: hairline, width: 0.6)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showPosition)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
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
                                  backgroundColor: fg.withValues(alpha: 0.12),
                                  color: fg,
                                ),
                              ),
                            if (pageLabel != null || value != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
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
                                                color: muted,
                                                fontSize: 12,
                                              ),
                                            ),
                                    ),
                                    if (value != null)
                                      Text(
                                        '${(value * 100).round()}%',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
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
              if (showPosition)
                Divider(height: 0.6, thickness: 0.6, color: hairline),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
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
                    button(AppIcons.font, AppStrings.readerDrawerFont, onFont),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-width top bar with a back button and the centered book title.
/// Uses the reader theme colors, not the app theme colors.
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
    final hairline = fg.withValues(alpha: 0.12);
    return Material(
      color: colors.backgroundColor,
      elevation: 0,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: hairline, width: 0.6)),
        ),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 56),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: fg,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: IconButton(
                      tooltip: AppStrings.back,
                      onPressed: () => Navigator.of(context).maybePop(),
                      style: IconButton.styleFrom(
                        shape: const CircleBorder(),
                        foregroundColor: fg,
                      ),
                      icon: Icon(AppIcons.back, color: fg),
                    ),
                  ),
                ),
                if (trailing != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: DefaultTextStyle(
                        style: TextStyle(
                          color: fg.withValues(alpha: 0.65),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                        child: trailing!,
                      ),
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
        final scheme = theme.colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetHeader(title: AppStrings.readerThemesSection),
                Flexible(
                  child: SingleChildScrollView(
                    child: _Panel(
                      children: [
                        for (final preset in settings.readerThemes) ...[
                          if (preset != settings.readerThemes.first)
                            Divider(
                              height: 0.6,
                              thickness: 0.6,
                              color: scheme.outlineVariant,
                            ),
                          ListTile(
                            leading: _ThemeSwatch(preset: preset),
                            title: Text(preset.name),
                            selected:
                                settings.selectedReaderThemeId == preset.id,
                            trailing:
                                settings.selectedReaderThemeId == preset.id
                                ? Icon(
                                    AppIcons.check,
                                    size: 20,
                                    color: scheme.primary,
                                  )
                                : null,
                            onTap: () {
                              settings.selectReaderTheme(preset.id);
                              Navigator.of(sheetContext).pop();
                            },
                          ),
                        ],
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
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetHeader(title: AppStrings.readerDrawerLayout),
                if (!isEpub)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      AppStrings.layoutPdfNote,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  )
                else ...[
                  const _SettingLabel(AppStrings.readingModeLabel),
                  _SegmentedRow<String>(
                    options: const [
                      ('single', AppStrings.modeSinglePage),
                      ('spread', AppStrings.modeSpread),
                      ('scroll', AppStrings.modeScroll),
                    ],
                    selected: selectedMode,
                    onSelected: (value) {
                      setSheetState(() => selectedMode = value);
                      onModeChanged(value);
                    },
                  ),
                  const SizedBox(height: 16),
                  const _SettingLabel(AppStrings.marginsLabel),
                  _SegmentedRow<String>(
                    options: const [
                      ('compact', AppStrings.marginCompact),
                      ('normal', AppStrings.marginNormal),
                      ('wide', AppStrings.marginWide),
                    ],
                    selected: currentMargin,
                    onSelected: (value) {
                      final next = switch (value) {
                        'compact' => 12.0,
                        'wide' => 40.0,
                        _ => 24.0,
                      };
                      setSheetState(() => selectedMargin = next);
                      onMarginChanged(next);
                    },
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

        final maxHeight = MediaQuery.of(context).size.height * 0.85;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppStrings.readerDrawerFont,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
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
                        icon: const Icon(AppIcons.close, size: 20),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: !isEpub
                        ? Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              AppStrings.fontPdfNote,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.35,
                              ),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const _SettingLabel(AppStrings.fontFamilyLabel),
                              _Panel(
                                children: [
                                  ListTile(
                                    title: Text(
                                      t.fontFamily ??
                                          AppStrings.publisherDefault,
                                    ),
                                    trailing: const Icon(
                                      AppIcons.chevronDown,
                                      size: 18,
                                    ),
                                    onTap: () async {
                                      final family = await showDialog<String>(
                                        context: context,
                                        builder: (_) => _FontFamilyDialog(
                                          settings: settings,
                                          current: t.fontFamily,
                                        ),
                                      );
                                      if (family == null || !context.mounted) {
                                        return;
                                      }
                                      update(
                                        settings.typography.copyWith(
                                          fontFamily: family.isEmpty
                                              ? null
                                              : family,
                                        ),
                                      );
                                    },
                                  ),
                                  if (t.fontFamily != null) ...[
                                    Divider(
                                      height: 0.6,
                                      thickness: 0.6,
                                      color: theme.colorScheme.outlineVariant,
                                    ),
                                    SwitchListTile(
                                      title: const Text(
                                        AppStrings.preserveHeadingFontsLabel,
                                      ),
                                      value: t.preserveHeadingFonts,
                                      onChanged: (value) => update(
                                        t.copyWith(preserveHeadingFonts: value),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const _SettingLabel(AppStrings.fontWeightLabel),
                              _Panel(
                                padded: true,
                                children: [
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
                                ],
                              ),
                              const _SettingLabel(AppStrings.fontSizeLabel),
                              _Panel(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        IconButton(
                                          tooltip: AppStrings.decreaseFont,
                                          onPressed: t.fontScale <= 0.7
                                              ? null
                                              : () => update(
                                                  t.copyWith(
                                                    fontScale:
                                                        (t.fontScale - 0.1)
                                                            .clamp(0.7, 2),
                                                  ),
                                                ),
                                          icon: const Icon(
                                            AppIcons.fontDecrease,
                                            size: 20,
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            '${(t.fontScale * 100).round()}%',
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.bodyLarge
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: AppStrings.increaseFont,
                                          onPressed: t.fontScale >= 2
                                              ? null
                                              : () => update(
                                                  t.copyWith(
                                                    fontScale:
                                                        (t.fontScale + 0.1)
                                                            .clamp(0.7, 2),
                                                  ),
                                                ),
                                          icon: const Icon(
                                            AppIcons.fontIncrease,
                                            size: 20,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const _SettingLabel(AppStrings.lineSpacingLabel),
                              _Panel(
                                padded: true,
                                children: [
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
                                ],
                              ),
                              const _SettingLabel(
                                AppStrings.paragraphSpacingLabel,
                              ),
                              _Panel(
                                padded: true,
                                children: [
                                  _ChoiceRow<double?>(
                                    options: const [
                                      (null, AppStrings.defaultOption),
                                      (0.0, AppStrings.optionNone),
                                      (0.5, AppStrings.optionSmall),
                                      (1.0, AppStrings.optionLarge),
                                    ],
                                    selected: t.paragraphSpacing,
                                    onSelected: (value) => update(
                                      t.copyWith(paragraphSpacing: value),
                                    ),
                                  ),
                                ],
                              ),
                              const _SettingLabel(AppStrings.textIndentLabel),
                              _Panel(
                                padded: true,
                                children: [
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
                                ],
                              ),
                              const _SettingLabel(AppStrings.alignmentLabel),
                              _Panel(
                                padded: true,
                                children: [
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
                                ],
                              ),
                              const _SettingLabel(AppStrings.hyphenationLabel),
                              _Panel(
                                padded: true,
                                children: [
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
                                ],
                              ),
                              const _SettingLabel(
                                AppStrings.letterSpacingLabel,
                              ),
                              _Panel(
                                padded: true,
                                children: [
                                  _ChoiceRow<double?>(
                                    options: const [
                                      (null, AppStrings.defaultOption),
                                      (-0.02, AppStrings.optionTight),
                                      (0.04, AppStrings.optionWide),
                                      (0.08, AppStrings.optionWider),
                                    ],
                                    selected: t.letterSpacing,
                                    onSelected: (value) => update(
                                      t.copyWith(letterSpacing: value),
                                    ),
                                  ),
                                ],
                              ),
                              const _SettingLabel(AppStrings.wordSpacingLabel),
                              _Panel(
                                padded: true,
                                children: [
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

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 0, 12),
      child: Text(
        title,
        style: theme.textTheme.titleLarge?.copyWith(
          color: theme.colorScheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}

/// Grouped panel inside a sheet: 14px radius, hairline border, no tint.
class _Panel extends StatelessWidget {
  const _Panel({required this.children, this.padded = false});

  final List<Widget> children;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
          width: 0.6,
        ),
      ),
      child: Padding(
        padding: padded
            ? const EdgeInsets.all(12)
            : const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}

class _SettingLabel extends StatelessWidget {
  const _SettingLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SegmentedRow<T> extends StatelessWidget {
  const _SegmentedRow({
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<T>(
        segments: [
          for (final option in options)
            ButtonSegment<T>(value: option.$1, label: Text(option.$2)),
        ],
        selected: {selected},
        showSelectedIcon: false,
        onSelectionChanged: (values) => onSelected(values.first),
      ),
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
    if (options.length <= 4) {
      return _SegmentedRow<T>(
        options: options,
        selected: selected,
        onSelected: onSelected,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SegmentedButton<T>(
        segments: [
          for (final option in options)
            ButtonSegment<T>(value: option.$1, label: Text(option.$2)),
        ],
        selected: {selected},
        showSelectedIcon: false,
        onSelectionChanged: (values) => onSelected(values.first),
      ),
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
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
                    icon: const Icon(AppIcons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _search,
                decoration: const InputDecoration(
                  prefixIcon: Icon(AppIcons.search, size: 18),
                  hintText: AppStrings.searchFontsHint,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      children: [
                        ListTile(
                          leading: const Icon(AppIcons.book, size: 20),
                          title: const Text(AppStrings.publisherDefault),
                          trailing: widget.current == null
                              ? Icon(
                                  AppIcons.check,
                                  size: 20,
                                  color: theme.colorScheme.primary,
                                )
                              : null,
                          onTap: () => Navigator.of(context).pop(''),
                        ),
                        if (imported.isNotEmpty) ...[
                          _SettingLabel(AppStrings.importedFontsLabel),
                          for (final family in imported)
                            ListTile(
                              leading: const Icon(
                                AppIcons.fontDownload,
                                size: 20,
                              ),
                              title: Text(family),
                              trailing: widget.current == family
                                  ? Icon(
                                      AppIcons.check,
                                      size: 20,
                                      color: theme.colorScheme.primary,
                                    )
                                  : null,
                              onTap: () => Navigator.of(context).pop(family),
                            ),
                        ],
                        if (system.isNotEmpty) ...[
                          _SettingLabel(AppStrings.systemFontsLabel),
                          for (final family in system)
                            ListTile(
                              title: Text(family),
                              trailing: widget.current == family
                                  ? Icon(
                                      AppIcons.check,
                                      size: 20,
                                      color: theme.colorScheme.primary,
                                    )
                                  : null,
                              onTap: () => Navigator.of(context).pop(family),
                            ),
                        ],
                        if (system.isEmpty &&
                            imported.isEmpty &&
                            query.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(
                              child: Text(
                                AppStrings.noFontsFound,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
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
      width: 40,
      height: 40,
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
