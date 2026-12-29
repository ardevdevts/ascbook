import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../core/m3_surface.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import '../../core/m3_switch_tile.dart';

/// Height of the docked reader top bar, not counting the top safe area.
const double readerTopBarHeight = 64;

/// Height of the slim status strip at the bottom of a reader, not counting
/// the device bottom safe area.
const double readerStatusBarHeight = 28;

/// Total height reserved for the status bar.
const double readerStatusBarTotalHeight = readerStatusBarHeight;

/// Docked full-width reader chrome bar.
///
/// Uses the reader theme colors instead of the app theme colors so the chrome
/// stays separate from the app palette. The bar is flush with the screen edges
/// and has no corner radius, border, or shadow.
class ReaderChromeBar extends StatelessWidget {
  const ReaderChromeBar({
    super.key,
    required this.colors,
    required this.child,
    this.dividerTop = false,
  });

  final ReaderColors colors;
  final Widget child;
  final bool dividerTop;

  @override
  Widget build(BuildContext context) {
    final hairline = colors.foregroundColor.withValues(alpha: 0.12);
    return Material(
      color: colors.backgroundColor,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dividerTop) Divider(height: 1, thickness: 1, color: hairline),
          child,
        ],
      ),
    );
  }
}

/// Docked bottom bar with page navigation and quick drawers for contents,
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
    this.onLayout,
    this.onFont,
    this.onListen,
    this.onSearch,
    this.onZoomOut,
    this.onZoomIn,
    this.onFitWidth,
    this.onFitPage,
    this.onPageJump,
    this.onTogglePaging,
    this.pagedMode = false,
    this.onPrevious,
    this.onNext,
    this.progress,
    this.pageLabel,
  });

  final ReaderColors colors;
  final VoidCallback onContents;
  final VoidCallback onTheme;
  final VoidCallback? onLayout;
  final VoidCallback? onFont;
  final VoidCallback? onListen;
  final VoidCallback? onSearch;
  final VoidCallback? onZoomOut;
  final VoidCallback? onZoomIn;
  final VoidCallback? onFitWidth;
  final VoidCallback? onFitPage;
  final VoidCallback? onPageJump;
  final VoidCallback? onTogglePaging;
  final bool pagedMode;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final double? progress;
  final String? pageLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelMedium;
    final fg = colors.foregroundColor;
    final muted = fg.withValues(alpha: 0.65);
    const quickActionHeight = 56.0;
    const quickActionRadius = 16.0;

    Widget quickActionContent(IconData icon, String label, Color color) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 24, color: color),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style:
                labelStyle?.copyWith(color: color) ??
                TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
          ),
        ],
      );
    }

    Widget button(IconData icon, String label, VoidCallback? onTap) {
      return Expanded(
        child: M3EButton.text(
          onPressed: onTap,
          size: M3EButtonSize.md,
          shape: M3EButtonShape.square,
          decoration: M3EButtonDecoration(
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? fg.withValues(alpha: 0.38)
                  : fg,
            ),
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => fg.withValues(
                alpha: states.contains(WidgetState.disabled) ? 0.04 : 0.08,
              ),
            ),
            minimumSize: const Size.fromHeight(quickActionHeight),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          ),
          child: quickActionContent(
            icon,
            label,
            onTap == null ? fg.withValues(alpha: 0.38) : fg,
          ),
        ),
      );
    }

    Widget navButton(IconData icon, String tooltip, VoidCallback? onTap) {
      return M3EIconButton(
        tooltip: tooltip,
        onPressed: onTap,
        variant: M3EIconButtonVariant.standard,
        size: M3EIconButtonSize.sm,
        decoration: M3EIconButtonDecoration(
          foregroundColor: WidgetStatePropertyAll(
            onTap == null ? fg.withValues(alpha: 0.38) : fg,
          ),
        ),
        icon: Icon(icon, size: 24),
      );
    }

    Widget miniButton(IconData icon, String tooltip, VoidCallback? onTap) {
      return M3EIconButton(
        tooltip: tooltip,
        onPressed: onTap,
        variant: M3EIconButtonVariant.standard,
        size: M3EIconButtonSize.xs,
        decoration: M3EIconButtonDecoration(
          foregroundColor: WidgetStatePropertyAll(
            onTap == null ? fg.withValues(alpha: 0.38) : fg,
          ),
        ),
        icon: Icon(icon, size: 20),
      );
    }

    final value = progress?.clamp(0.0, 1.0);
    final showPosition =
        value != null ||
        pageLabel != null ||
        onPrevious != null ||
        onNext != null;
    Widget? pageLabelWidget;
    if (pageLabel != null) {
      final label = Text(
        pageLabel!,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style:
            labelStyle?.copyWith(color: muted) ??
            TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w500),
      );
      pageLabelWidget = onPageJump == null
          ? label
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: label),
                const SizedBox(width: 4),
                Icon(AppIcons.chevronDown, size: 16, color: muted),
              ],
            );
    }
    final overflow = <({IconData icon, String label, VoidCallback onTap})>[
      (
        icon: AppIcons.theme,
        label: AppStrings.readerDrawerTheme,
        onTap: onTheme,
      ),
      if (onLayout != null)
        (
          icon: AppIcons.layout,
          label: AppStrings.readerDrawerLayout,
          onTap: onLayout!,
        ),
      if (onListen != null)
        (
          icon: AppIcons.headphones,
          label: AppStrings.listenAction,
          onTap: onListen!,
        ),
      if (onZoomOut != null)
        (icon: AppIcons.zoomOut, label: AppStrings.zoomOut, onTap: onZoomOut!),
      if (onZoomIn != null)
        (icon: AppIcons.zoomIn, label: AppStrings.zoomIn, onTap: onZoomIn!),
      if (onTogglePaging != null)
        (
          icon: pagedMode ? AppIcons.formatPdf : AppIcons.viewGrid,
          label: pagedMode
              ? AppStrings.pdfPagedMode
              : AppStrings.pdfContinuousMode,
          onTap: onTogglePaging!,
        ),
    ];

    // The fourth slot is a menu for everything that is not one of the three
    // primary actions, keeping the bar from growing with every feature.
    Widget moreButton(
      List<({IconData icon, String label, VoidCallback onTap})> items,
    ) {
      return Expanded(
        child: PopupMenuButton<int>(
          tooltip: AppStrings.moreOptions,
          position: PopupMenuPosition.over,
          padding: EdgeInsets.zero,
          borderRadius: BorderRadius.circular(quickActionRadius),
          onSelected: (index) => items[index].onTap(),
          itemBuilder: (context) => [
            for (var i = 0; i < items.length; i++)
              PopupMenuItem<int>(
                value: i,
                child: Row(
                  children: [
                    Icon(items[i].icon, size: 20),
                    const SizedBox(width: 12),
                    Text(items[i].label),
                  ],
                ),
              ),
          ],
          child: Ink(
            decoration: BoxDecoration(
              color: fg.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(quickActionRadius),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: quickActionHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: quickActionContent(
                  AppIcons.more,
                  AppStrings.moreSection,
                  fg,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final actions = <Widget>[
      button(AppIcons.contents, AppStrings.readerDrawerContents, onContents),
      if (onSearch != null)
        button(AppIcons.search, AppStrings.searchTab, onSearch),
      if (onFont != null)
        button(AppIcons.font, AppStrings.readerDrawerFont, onFont),
      moreButton(overflow),
    ];
    final actionRow = <Widget>[];
    for (var i = 0; i < actions.length; i++) {
      if (i > 0) actionRow.add(const SizedBox(width: 8));
      actionRow.add(actions[i]);
    }
    return ReaderChromeBar(
      colors: colors,
      dividerTop: true,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showPosition) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        navButton(
                          AppIcons.chevronLeft,
                          AppStrings.previousPage,
                          onPrevious,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (value != null)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: M3EProgressIndicator.linear(
                                    value: value,
                                    strokeWidth: 4,
                                    trackColor: fg.withValues(alpha: 0.12),
                                    color: fg,
                                  ),
                                ),
                              if (pageLabelWidget != null ||
                                  value != null ||
                                  onFitWidth != null ||
                                  onFitPage != null)
                                Padding(
                                  padding: EdgeInsets.only(
                                    top: value != null ? 4 : 0,
                                  ),
                                  child: Row(
                                    children: [
                                      if (onFitWidth != null)
                                        miniButton(
                                          AppIcons.fitWidth,
                                          AppStrings.fitWidth,
                                          onFitWidth,
                                        ),
                                      Expanded(
                                        child: Center(
                                          child: pageLabelWidget == null
                                              ? const SizedBox.shrink()
                                              : onPageJump == null
                                              ? pageLabelWidget
                                              : InkWell(
                                                  onTap: onPageJump,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  child: SizedBox(
                                                    height: 48,
                                                    child: Padding(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                          ),
                                                      child: Center(
                                                        child: pageLabelWidget,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                        ),
                                      ),
                                      if (onFitPage != null)
                                        miniButton(
                                          AppIcons.fitPage,
                                          AppStrings.fitPage,
                                          onFitPage,
                                        ),
                                      if (value != null)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 4,
                                          ),
                                          child: Text(
                                            '${(value * 100).round()}%',
                                            style:
                                                labelStyle?.copyWith(
                                                  color: muted,
                                                  fontWeight: FontWeight.w600,
                                                ) ??
                                                TextStyle(
                                                  color: muted,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        navButton(
                          AppIcons.chevronRight,
                          AppStrings.nextPage,
                          onNext,
                        ),
                      ],
                    ),
                  ),
                ],
                Row(children: actionRow),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Docked top bar with a back button, the centered book title, and an
/// optional bookmark action on the right.
/// Uses the reader theme colors, not the app theme colors.
class ReaderTopBar extends StatelessWidget {
  const ReaderTopBar({
    super.key,
    required this.colors,
    required this.title,
    this.trailing,
    this.onBookmark,
  });

  final ReaderColors colors;
  final String title;
  final Widget? trailing;
  final VoidCallback? onBookmark;

  @override
  Widget build(BuildContext context) {
    final fg = colors.foregroundColor;
    final theme = Theme.of(context);
    Widget iconButton(IconData icon, String tooltip, VoidCallback? onTap) {
      return M3EIconButton(
        tooltip: tooltip,
        onPressed: onTap,
        variant: M3EIconButtonVariant.tonal,
        size: M3EIconButtonSize.sm,
        decoration: M3EIconButtonDecoration(
          backgroundColor: WidgetStatePropertyAll(fg.withValues(alpha: 0.08)),
          foregroundColor: WidgetStatePropertyAll(fg),
        ),
        icon: Icon(icon, size: 20),
      );
    }

    final titleStyle = theme.textTheme.titleLarge?.copyWith(
      color: fg,
      fontWeight: FontWeight.w600,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        M3EAppBar.top(
          backgroundColor: colors.backgroundColor,
          foregroundColor: fg,
          elevation: 0,
          centerTitle: true,
          toolbarHeight: readerTopBarHeight,
          leading: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: iconButton(
              AppIcons.back,
              AppStrings.back,
              () => Navigator.of(context).maybePop(),
            ),
          ),
          title: SizedBox(
            width: double.infinity,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.only(
                    left: 12,
                    right: trailing != null ? 72 : 12,
                  ),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: titleStyle,
                  ),
                ),
                if (trailing != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: DefaultTextStyle(
                      style:
                          theme.textTheme.labelMedium?.copyWith(
                            color: fg.withValues(alpha: 0.65),
                            fontWeight: FontWeight.w500,
                          ) ??
                          TextStyle(
                            color: fg.withValues(alpha: 0.65),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                      child: trailing!,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            if (onBookmark != null)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: iconButton(
                  AppIcons.bookmarkAdd,
                  AppStrings.bookmarkAction,
                  onBookmark,
                ),
              ),
          ],
        ),
        Divider(height: 1, thickness: 1, color: fg.withValues(alpha: 0.12)),
      ],
    );
  }
}

/// Lets the reader pick a saved reader theme.
class _BookOverrideBar extends StatelessWidget {
  const _BookOverrideBar({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: M3ECard(
        variant: M3ECardVariant.filled,
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(
          children: [
            Icon(AppIcons.book, size: 18, color: scheme.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppStrings.usingBookSettings,
                style: TextStyle(
                  color: scheme.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            M3EButton.text(
              onPressed: onReset,
              child: const Text(AppStrings.resetToGlobal),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showReaderThemeDrawer(
  BuildContext context, {
  required AppSettingsController settings,
  String? bookId,
}) {
  return showM3Sheet<void>(
    context: context,
    builder: (sheetContext) => ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final readingPrefs = bookId == null
            ? settings.readingPrefs
            : settings.readingPrefsFor(bookId);
        final selectedThemeId = bookId == null
            ? settings.selectedReaderThemeId
            : settings.selectedReaderThemeIdFor(bookId);
        final hasOverride = bookId != null && settings.hasBookOverrides(bookId);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetHeader(title: AppStrings.readerThemesSection),
                if (hasOverride)
                  _BookOverrideBar(
                    onReset: () => settings.resetBookOverrides(bookId),
                  ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _DimSlider(
                          initialValue: readingPrefs.dimLevel,
                          onChanged: (value) {
                            if (bookId == null) {
                              settings.setReaderDim(value);
                            } else {
                              settings.setBookReaderDim(bookId, value);
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        M3SwitchTile(
                          secondary: const Icon(AppIcons.keepAwake, size: 20),
                          title: const Text(AppStrings.readingKeepAwakeLabel),
                          value: readingPrefs.keepAwake,
                          onChanged: bookId == null
                              ? settings.setKeepAwake
                              : (value) =>
                                    settings.setBookKeepAwake(bookId, value),
                        ),
                        const _SettingLabel(AppStrings.readerDrawerTheme),
                        for (final preset in settings.readerThemes) ...[
                          if (preset != settings.readerThemes.first)
                            const SizedBox(height: 8),
                          _SheetCard(
                            selected: selectedThemeId == preset.id,
                            onTap: () {
                              if (bookId == null) {
                                settings.selectReaderTheme(preset.id);
                              } else {
                                settings.selectBookReaderTheme(
                                  bookId,
                                  preset.id,
                                );
                              }
                              Navigator.of(sheetContext).pop();
                            },
                            child: Row(
                              children: [
                                _ThemeSwatch(preset: preset),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    preset.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          color: selectedThemeId == preset.id
                                              ? scheme.onPrimaryContainer
                                              : scheme.onSurface,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                                if (selectedThemeId == preset.id)
                                  Icon(
                                    AppIcons.check,
                                    size: 20,
                                    color: scheme.onPrimaryContainer,
                                  ),
                              ],
                            ),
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

/// Slider for the reader dim level that debounces writes to settings.
///
/// Dragging updates a local value immediately so the thumb follows the
/// finger; the persisted setting is written only once dragging pauses.
class _DimSlider extends StatefulWidget {
  const _DimSlider({required this.initialValue, required this.onChanged});

  final double initialValue;
  final ValueChanged<double> onChanged;

  @override
  State<_DimSlider> createState() => _DimSliderState();
}

class _DimSliderState extends State<_DimSlider> {
  static const _debounceDelay = Duration(milliseconds: 300);

  late double _value;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _value = widget.initialValue.clamp(0, 0.7);
  }

  @override
  void didUpdateWidget(_DimSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue) {
      _value = widget.initialValue.clamp(0, 0.7);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _schedule(double value) {
    _value = value;
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(_debounceDelay, () {
      _debounce = null;
      widget.onChanged(_value.clamp(0, 0.7));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SettingLabel(AppStrings.readingDimLabel),
        _Panel(
          padded: true,
          children: [
            Row(
              children: [
                const Icon(AppIcons.brightness, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: M3ESlider(
                    value: _value,
                    min: 0,
                    max: 0.7,
                    divisions: 14,
                    size: M3ESliderSize.s,
                    onChanged: _schedule,
                  ),
                ),
                SizedBox(
                  width: 40,
                  child: Text(
                    AppStrings.readingDimPercent((_value * 100).round()),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// Page margins per side used by the reader layout drawer.
typedef ReaderMargins = ({
  double top,
  double right,
  double bottom,
  double left,
});

/// Layout quick drawer. EPUB has reading mode and margins; PDF shows a note.
Future<void> showReaderLayoutDrawer(
  BuildContext context, {
  required bool isEpub,
  required String mode,
  required ReaderMargins margins,
  required ValueChanged<String> onModeChanged,
  required ValueChanged<ReaderMargins> onMarginsChanged,
}) {
  var selectedMode = mode;
  var selectedMargins = margins;
  return showM3Sheet<void>(
    context: context,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheetState) {
        final theme = Theme.of(context);
        void setMargins({
          double? top,
          double? right,
          double? bottom,
          double? left,
        }) {
          final next = (
            top: top ?? selectedMargins.top,
            right: right ?? selectedMargins.right,
            bottom: bottom ?? selectedMargins.bottom,
            left: left ?? selectedMargins.left,
          );
          setSheetState(() => selectedMargins = next);
          onMarginsChanged(next);
        }

        Widget marginRow(
          String label,
          double value,
          ValueChanged<double> onChanged,
        ) => SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(child: Text(label)),
                SizedBox(
                  width: 112,
                  child: _NumberField(
                    value: value,
                    suffix: AppStrings.unitPixels,
                    min: 0,
                    max: 1000,
                    onChanged: (next) {
                      if (next != null) onChanged(next);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
                  const _SettingLabel(AppStrings.marginsLabel),
                  _Panel(
                    children: [
                      marginRow(
                        AppStrings.marginTopLabel,
                        selectedMargins.top,
                        (value) => setMargins(top: value),
                      ),
                      marginRow(
                        AppStrings.marginRightLabel,
                        selectedMargins.right,
                        (value) => setMargins(right: value),
                      ),
                      marginRow(
                        AppStrings.marginBottomLabel,
                        selectedMargins.bottom,
                        (value) => setMargins(bottom: value),
                      ),
                      marginRow(
                        AppStrings.marginLeftLabel,
                        selectedMargins.left,
                        (value) => setMargins(left: value),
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
  String? bookId,
}) {
  return showM3Sheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final theme = Theme.of(context);
        final t = bookId == null
            ? settings.typography
            : settings.typographyFor(bookId);
        final hasOverride =
            bookId != null && settings.hasBookTypographyOverride(bookId);
        void update(ReaderTypography next) {
          if (bookId == null) {
            settings.updateTypography(next);
          } else {
            settings.updateBookTypography(bookId, next);
          }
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
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      if (isEpub)
                        M3EButton.text(
                          onPressed: () {
                            if (bookId == null) {
                              settings.resetTypography();
                            } else {
                              settings.resetBookTypography(bookId);
                            }
                            onChanged();
                          },
                          child: Text(
                            bookId == null
                                ? AppStrings.resetDefaults
                                : AppStrings.resetToGlobal,
                          ),
                        ),
                      M3EIconButton(
                        tooltip: AppStrings.close,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        variant: M3EIconButtonVariant.standard,
                        size: M3EIconButtonSize.sm,
                        icon: const Icon(AppIcons.close, size: 20),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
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
                              if (hasOverride)
                                _BookOverrideBar(
                                  onReset: () {
                                    settings.resetBookTypography(bookId);
                                    onChanged();
                                  },
                                ),
                              const _SettingLabel(AppStrings.fontFamilyLabel),
                              _SheetCard(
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
                                    t.copyWith(
                                      fontFamily: family.isEmpty
                                          ? null
                                          : family,
                                    ),
                                  );
                                },
                                child: Row(
                                  children: [
                                    Icon(
                                      AppIcons.font,
                                      size: 20,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        t.fontFamily ??
                                            AppStrings.publisherDefault,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    Icon(
                                      AppIcons.chevronDown,
                                      size: 18,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                              if (t.fontFamily != null) ...[
                                const SizedBox(height: 8),
                                M3SwitchTile(
                                  title: const Text(
                                    AppStrings.preserveHeadingFontsLabel,
                                  ),
                                  value: t.preserveHeadingFonts,
                                  onChanged: (value) => update(
                                    t.copyWith(preserveHeadingFonts: value),
                                  ),
                                ),
                              ],
                              const _SettingLabel(AppStrings.fontWeightLabel),
                              _Panel(
                                padded: true,
                                children: [
                                  _NumberField(
                                    value: t.fontWeight?.toDouble(),
                                    hint: AppStrings.defaultOption,
                                    min: 100,
                                    max: 900,
                                    allowEmpty: true,
                                    onChanged: (value) => update(
                                      t.copyWith(fontWeight: value?.round()),
                                    ),
                                  ),
                                ],
                              ),
                              const _SettingLabel(AppStrings.fontSizeLabel),
                              _Panel(
                                padded: true,
                                children: [
                                  _NumberField(
                                    value: t.fontScale * 100,
                                    suffix: AppStrings.unitPercent,
                                    min: 70,
                                    max: 200,
                                    onChanged: (value) {
                                      if (value == null) return;
                                      update(
                                        t.copyWith(fontScale: value / 100),
                                      );
                                    },
                                  ),
                                ],
                              ),
                              const _SettingLabel(AppStrings.lineSpacingLabel),
                              _Panel(
                                padded: true,
                                children: [
                                  _NumberField(
                                    value: t.lineHeight,
                                    hint: AppStrings.defaultOption,
                                    min: 0.1,
                                    max: 10,
                                    allowEmpty: true,
                                    onChanged: (value) =>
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
                                  _NumberField(
                                    value: t.paragraphSpacing,
                                    hint: AppStrings.defaultOption,
                                    suffix: AppStrings.unitEm,
                                    min: 0,
                                    max: 100,
                                    allowEmpty: true,
                                    onChanged: (value) => update(
                                      t.copyWith(paragraphSpacing: value),
                                    ),
                                  ),
                                ],
                              ),
                              const _SettingLabel(AppStrings.textIndentLabel),
                              _Panel(
                                padded: true,
                                children: [
                                  _NumberField(
                                    value: t.textIndent,
                                    hint: AppStrings.defaultOption,
                                    suffix: AppStrings.unitEm,
                                    min: 0,
                                    max: 100,
                                    allowEmpty: true,
                                    onChanged: (value) =>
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
                                  _NumberField(
                                    value: t.letterSpacing,
                                    hint: AppStrings.defaultOption,
                                    suffix: AppStrings.unitEm,
                                    min: -10,
                                    max: 10,
                                    allowEmpty: true,
                                    onChanged: (value) => update(
                                      t.copyWith(letterSpacing: value),
                                    ),
                                  ),
                                ],
                              ),
                              const _SettingLabel(AppStrings.wordSpacingLabel),
                              _Panel(
                                padded: true,
                                children: [
                                  _NumberField(
                                    value: t.wordSpacing,
                                    hint: AppStrings.defaultOption,
                                    suffix: AppStrings.unitEm,
                                    min: -10,
                                    max: 10,
                                    allowEmpty: true,
                                    onChanged: (value) =>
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
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: theme.textTheme.headlineSmall?.copyWith(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
    );
  }
}

/// 56px sheet card matching the More sheet layout.
class _SheetCard extends StatelessWidget {
  const _SheetCard({
    required this.child,
    required this.onTap,
    this.selected = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return M3ECard(
      variant: M3ECardVariant.filled,
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: child,
        ),
      ),
    );
  }
}

/// Grouped panel inside a sheet: filled card, 16px radius, no shadow.
class _Panel extends StatelessWidget {
  const _Panel({required this.children, this.padded = false});

  final List<Widget> children;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return M3ECard(
      variant: M3ECardVariant.filled,
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      padding: padded
          ? const EdgeInsets.all(12)
          : const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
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
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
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
      child: M3ESegmentedButton<T>(
        segments: [
          for (final option in options)
            M3ESegment<T>(value: option.$1, label: option.$2),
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
    final groupCount = (options.length / 5).ceil();
    final baseSize = options.length ~/ groupCount;
    final extra = options.length % groupCount;
    final groups = <List<(T, String)>>[];
    var start = 0;
    for (var i = 0; i < groupCount; i++) {
      final size = baseSize + (i < extra ? 1 : 0);
      groups.add(options.sublist(start, start + size));
      start += size;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < groups.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _SegmentedRow<T>(
            options: groups[i],
            selected: selected,
            onSelected: onSelected,
          ),
        ],
      ],
    );
  }
}

String _formatNumber(double? value) {
  if (value == null) return '';
  if (value == value.roundToDouble()) return value.round().toString();
  var text = value.toStringAsFixed(3);
  while (text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  if (text.endsWith('.')) text = text.substring(0, text.length - 1);
  return text;
}

/// Free numeric input for a reader setting. Empty text means the book default
/// when [allowEmpty] is true.
class _NumberField extends StatefulWidget {
  const _NumberField({
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    this.suffix,
    this.hint,
    this.allowEmpty = false,
  });

  final double? value;
  final ValueChanged<double?> onChanged;
  final double min;
  final double max;
  final String? suffix;
  final String? hint;
  final bool allowEmpty;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final TextEditingController _controller;
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formatNumber(widget.value));
  }

  @override
  void didUpdateWidget(covariant _NumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) return;
    final parsed = double.tryParse(_controller.text.trim());
    if (parsed != widget.value) {
      _controller.text = _formatNumber(widget.value);
      _invalid = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      setState(() => _invalid = !widget.allowEmpty);
      if (widget.allowEmpty) widget.onChanged(null);
      return;
    }
    final parsed = double.tryParse(trimmed);
    final valid =
        parsed != null &&
        parsed.isFinite &&
        parsed >= widget.min &&
        parsed <= widget.max;
    setState(() => _invalid = !valid);
    if (valid) widget.onChanged(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return M3ETextField(
      controller: _controller,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      textInputAction: TextInputAction.done,
      onChanged: _onChanged,
      placeholder: widget.hint,
      suffixText: widget.suffix,
      errorText: _invalid ? AppStrings.invalidNumber : null,
      trailing: widget.allowEmpty && widget.value != null
          ? M3EIconButton(
              tooltip: AppStrings.resetDefaults,
              icon: const Icon(AppIcons.close, size: 18),
              variant: M3EIconButtonVariant.standard,
              size: M3EIconButtonSize.xs,
              onPressed: () {
                setState(() {
                  _invalid = false;
                  _controller.text = '';
                });
                widget.onChanged(null);
              },
            )
          : null,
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
    final rows = <({int kind, String? text})>[
      (kind: 0, text: null),
      if (imported.isNotEmpty) (kind: 1, text: AppStrings.importedFontsLabel),
      for (final family in imported) (kind: 2, text: family),
      if (system.isNotEmpty) (kind: 3, text: AppStrings.systemFontsLabel),
      for (final family in system) (kind: 4, text: family),
      if (system.isEmpty && imported.isEmpty && query.isNotEmpty)
        (kind: 5, text: AppStrings.noFontsFound),
    ];
    return M3Dialog(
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
                          (theme.dialogTheme.titleTextStyle ??
                                  theme.textTheme.titleLarge)
                              ?.copyWith(
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                              ),
                    ),
                  ),
                  M3EButton.icon(
                    style: M3EButtonStyle.text,
                    onPressed: _import,
                    icon: const Icon(AppIcons.upload, size: 18),
                    label: const Text(AppStrings.importFont),
                  ),
                  M3EIconButton(
                    tooltip: AppStrings.close,
                    icon: const Icon(AppIcons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                    variant: M3EIconButtonVariant.standard,
                    size: M3EIconButtonSize.sm,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: M3ESearchBar(
                controller: _search,
                leading: const Icon(AppIcons.search, size: 18),
                hintText: AppStrings.searchFontsHint,
                expandOnFocus: false,
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: M3EProgressIndicator.circular())
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        final family = row.text;
                        return switch (row.kind) {
                          0 => ListTile(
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
                          1 => _SettingLabel(family!),
                          2 => ListTile(
                            leading: const Icon(
                              AppIcons.fontDownload,
                              size: 20,
                            ),
                            title: Text(family!),
                            trailing: widget.current == family
                                ? Icon(
                                    AppIcons.check,
                                    size: 20,
                                    color: theme.colorScheme.primary,
                                  )
                                : null,
                            onTap: () => Navigator.of(context).pop(family),
                          ),
                          3 => _SettingLabel(family!),
                          4 => ListTile(
                            title: Text(family!),
                            trailing: widget.current == family
                                ? Icon(
                                    AppIcons.check,
                                    size: 20,
                                    color: theme.colorScheme.primary,
                                  )
                                : null,
                            onTap: () => Navigator.of(context).pop(family),
                          ),
                          _ => Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(
                              child: Text(
                                family!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        };
                      },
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

/// Always-visible slim pill at the bottom of a reader.
///
/// Shows the items selected in [AppSettingsController.statusBarItems]. Tap it
/// to choose which items are visible.
class ReaderStatusBar extends StatefulWidget {
  const ReaderStatusBar({
    super.key,
    required this.colors,
    required this.settings,
    this.timeLeft,
    this.pagesLeft,
    this.progress,
  });

  final ReaderColors colors;
  final AppSettingsController settings;
  final String? timeLeft;
  final int? pagesLeft;
  final double? progress;

  @override
  State<ReaderStatusBar> createState() => _ReaderStatusBarState();
}

class _ReaderStatusBarState extends State<ReaderStatusBar> {
  int? _batteryLevel;
  Timer? _batteryTimer;

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onSettings);
    _syncBattery();
  }

  @override
  void didUpdateWidget(ReaderStatusBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.settings, widget.settings)) {
      oldWidget.settings.removeListener(_onSettings);
      widget.settings.addListener(_onSettings);
    }
    _syncBattery();
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettings);
    _batteryTimer?.cancel();
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
    _syncBattery();
  }

  bool get _needsBattery =>
      widget.settings.statusBarItems.contains(ReaderStatusItem.battery);

  void _syncBattery() {
    if (!_needsBattery) {
      _batteryTimer?.cancel();
      _batteryTimer = null;
      return;
    }
    if (_batteryTimer != null) return;
    unawaited(_refreshBattery());
    _batteryTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      unawaited(_refreshBattery());
    });
  }

  Future<void> _refreshBattery() async {
    try {
      final level = await Battery().batteryLevel;
      if (mounted) setState(() => _batteryLevel = level);
    } on Object {
      if (mounted) setState(() => _batteryLevel = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.settings.statusBarItems;
    final labels = <String>[
      if (items.contains(ReaderStatusItem.timeLeft) && widget.timeLeft != null)
        widget.timeLeft!,
      if (items.contains(ReaderStatusItem.remainingPages) &&
          widget.pagesLeft != null)
        AppStrings.statusBarPagesLeft(widget.pagesLeft!),
      if (items.contains(ReaderStatusItem.progress) && widget.progress != null)
        AppStrings.statusBarProgressPercent(
          (widget.progress!.clamp(0.0, 1.0) * 100).round(),
        ),
      if (items.contains(ReaderStatusItem.battery) && _batteryLevel != null)
        AppStrings.statusBarBatteryLevel(_batteryLevel!),
    ];
    final fg = widget.colors.foregroundColor;
    final muted = fg.withValues(alpha: 0.65);
    return Material(
      color: widget.colors.backgroundColor,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      child: SafeArea(
        top: false,
        child: M3ETooltip(
          message: AppStrings.statusBarSettingsTooltip,
          child: InkWell(
            onTap: () => unawaited(
              showReaderStatusBarSheet(context, settings: widget.settings),
            ),
            child: SizedBox(
              height: readerStatusBarHeight,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            labels.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          AppIcons.tune,
                          size: 13,
                          color: muted.withValues(alpha: 0.8),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showReaderStatusBarSheet(
  BuildContext context, {
  required AppSettingsController settings,
}) {
  return showM3Sheet<void>(
    context: context,
    builder: (sheetContext) => ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final selected = settings.statusBarItems.toSet();
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetHeader(title: AppStrings.statusBarConfigure),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    AppStrings.statusBarConfigureHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ),
                for (final item in ReaderStatusItem.values) ...[
                  if (item != ReaderStatusItem.values.first)
                    const SizedBox(height: 8),
                  M3SwitchTile(
                    secondary: Icon(_statusBarIcon(item), size: 20),
                    title: Text(_statusBarLabel(item)),
                    value: selected.contains(item),
                    onChanged: (value) {
                      final next = selected.toSet();
                      if (value) {
                        next.add(item);
                      } else {
                        next.remove(item);
                      }
                      settings.setStatusBarItems(next);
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

String _statusBarLabel(ReaderStatusItem item) => switch (item) {
  ReaderStatusItem.timeLeft => AppStrings.statusBarTimeLeft,
  ReaderStatusItem.remainingPages => AppStrings.statusBarRemainingPages,
  ReaderStatusItem.progress => AppStrings.statusBarProgress,
  ReaderStatusItem.battery => AppStrings.statusBarBattery,
};

IconData _statusBarIcon(ReaderStatusItem item) => switch (item) {
  ReaderStatusItem.timeLeft => AppIcons.timer,
  ReaderStatusItem.remainingPages => AppIcons.book,
  ReaderStatusItem.progress => AppIcons.trending,
  ReaderStatusItem.battery => AppIcons.battery,
};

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
