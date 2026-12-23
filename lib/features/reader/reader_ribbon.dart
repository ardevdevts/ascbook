import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:battery_plus/battery_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../core/app_surfaces.dart';
import '../../core/glass_surface.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';

/// Horizontal inset of floating reader chrome from the screen edges.
const double readerChromeInset = 12;

/// Corner radius of floating reader chrome surfaces.
const double readerChromeRadius = 14;

/// Gap between floating reader chrome surfaces and the safe area.
const double readerChromeGap = 8;

/// Height of the floating reader top bar, not counting the safe area.
const double readerTopBarHeight = 48;

/// Height of the slim status strip at the bottom of a reader, not counting
/// the device bottom safe area.
const double readerStatusBarHeight = 28;

/// Total height reserved for the status bar including its bottom gap.
const double readerStatusBarTotalHeight =
    readerStatusBarHeight + readerChromeGap;

/// Floating rounded surface shared by the reader chrome.
///
/// Uses the reader theme colors instead of the app theme colors so the chrome
/// stays separate from the app palette.
class ReaderChromeSurface extends StatelessWidget {
  const ReaderChromeSurface({
    super.key,
    required this.colors,
    required this.child,
    this.padding,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(readerChromeRadius),
    ),
  });

  final ReaderColors colors;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.backgroundColor.withValues(alpha: 0.92),
        borderRadius: borderRadius,
        border: Border.all(
          color: colors.foregroundColor.withValues(alpha: 0.12),
          width: 0.6,
        ),
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.22),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Floating bottom bar with page navigation and quick drawers for contents,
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
            minimumSize: const Size.fromHeight(44),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            overlayColor: fg.withValues(alpha: 0.08),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: enabled ? fg : fg.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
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
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        style: IconButton.styleFrom(
          shape: const CircleBorder(),
          foregroundColor: fg,
          disabledForegroundColor: fg.withValues(alpha: 0.3),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(
          icon,
          size: 20,
          color: onTap == null ? fg.withValues(alpha: 0.3) : fg,
        ),
      );
    }

    Widget miniButton(IconData icon, String tooltip, VoidCallback? onTap) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        style: IconButton.styleFrom(
          shape: const CircleBorder(),
          foregroundColor: fg,
          disabledForegroundColor: fg.withValues(alpha: 0.3),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(
          icon,
          size: 18,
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
    Widget? pageLabelWidget;
    if (pageLabel != null) {
      final label = Text(
        pageLabel!,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: muted, fontSize: 12),
      );
      pageLabelWidget = onPageJump == null
          ? label
          : InkWell(
              onTap: onPageJump,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: label),
                    const SizedBox(width: 2),
                    Icon(AppIcons.chevronDown, size: 14, color: muted),
                  ],
                ),
              ),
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
          onSelected: (index) => items[index].onTap(),
          itemBuilder: (context) => [
            for (var i = 0; i < items.length; i++)
              PopupMenuItem<int>(
                value: i,
                child: Row(
                  children: [
                    Icon(items[i].icon, size: 18),
                    const SizedBox(width: 12),
                    Text(items[i].label),
                  ],
                ),
              ),
          ],
          child: SizedBox(
            height: 44,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(AppIcons.more, size: 20, color: fg),
                const SizedBox(height: 2),
                Text(
                  AppStrings.moreSection,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: fg,
                  ),
                ),
              ],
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
      if (i > 0) actionRow.add(const SizedBox(width: 4));
      actionRow.add(actions[i]);
    }
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: readerChromeGap),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: readerChromeInset),
        child: ReaderChromeSurface(
          colors: colors,
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showPosition) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
                  child: Row(
                    children: [
                      navButton(
                        AppIcons.chevronLeft,
                        AppStrings.previousPage,
                        onPrevious,
                      ),
                      const SizedBox(width: 4),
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
                            if (pageLabelWidget != null ||
                                value != null ||
                                onFitWidth != null ||
                                onFitPage != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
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
                                        child:
                                            pageLabelWidget ??
                                            const SizedBox.shrink(),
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
                                        padding: const EdgeInsets.only(left: 4),
                                        child: Text(
                                          '${(value * 100).round()}%',
                                          style: TextStyle(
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
                      const SizedBox(width: 4),
                      navButton(
                        AppIcons.chevronRight,
                        AppStrings.nextPage,
                        onNext,
                      ),
                    ],
                  ),
                ),
                Divider(height: 0.6, thickness: 0.6, color: hairline),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: actionRow),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating top bar with a back button, the centered book title, and an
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
    final hasRightSide = trailing != null || onBookmark != null;
    Widget iconButton(IconData icon, String tooltip, VoidCallback? onTap) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        style: IconButton.styleFrom(
          shape: const CircleBorder(),
          foregroundColor: fg,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(icon, size: 20, color: fg),
      );
    }

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          readerChromeInset,
          readerChromeGap,
          readerChromeInset,
          0,
        ),
        child: ReaderChromeSurface(
          colors: colors,
          child: SizedBox(
            height: readerTopBarHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: hasRightSide ? 96 : 56,
                  ),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: fg,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: iconButton(
                      AppIcons.back,
                      AppStrings.back,
                      () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                if (hasRightSide)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (trailing != null)
                            Padding(
                              padding: EdgeInsets.only(
                                right: onBookmark == null ? 12 : 4,
                              ),
                              child: DefaultTextStyle(
                                style: TextStyle(
                                  color: fg.withValues(alpha: 0.65),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                                child: trailing!,
                              ),
                            ),
                          if (onBookmark != null)
                            iconButton(
                              AppIcons.bookmarkAdd,
                              AppStrings.bookmarkAction,
                              onBookmark,
                            ),
                        ],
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
class _BookOverrideBar extends StatelessWidget {
  const _BookOverrideBar({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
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
          TextButton(
            onPressed: onReset,
            child: const Text(AppStrings.resetToGlobal),
          ),
        ],
      ),
    );
  }
}

Future<void> showReaderThemeDrawer(
  BuildContext context, {
  required AppSettingsController settings,
  String? bookId,
}) {
  return showGlassSheet<void>(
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
                        const SizedBox(height: 10),
                        _Panel(
                          children: [
                            SwitchListTile(
                              secondary: const Icon(
                                AppIcons.keepAwake,
                                size: 20,
                              ),
                              title: const Text(
                                AppStrings.readingKeepAwakeLabel,
                              ),
                              value: readingPrefs.keepAwake,
                              onChanged: bookId == null
                                  ? settings.setKeepAwake
                                  : (value) => settings.setBookKeepAwake(
                                      bookId,
                                      value,
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _Panel(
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
                                selected: selectedThemeId == preset.id,
                                trailing: selectedThemeId == preset.id
                                    ? Icon(
                                        AppIcons.check,
                                        size: 20,
                                        color: scheme.primary,
                                      )
                                    : null,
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
                              ),
                            ],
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
                  child: Slider(
                    value: _value,
                    min: 0,
                    max: 0.7,
                    divisions: 14,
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
  return showGlassSheet<void>(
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
        ) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
                  const SizedBox(height: 16),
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
  return showGlassSheet<void>(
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
                      IconButton(
                        tooltip: AppStrings.close,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        style: IconButton.styleFrom(
                          shape: const CircleBorder(),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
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
                                        t.copyWith(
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
      padding: const EdgeInsets.fromLTRB(4, 0, 0, 12),
      child: Text(
        title,
        style: (theme.dialogTheme.titleTextStyle ?? theme.textTheme.titleLarge)
            ?.copyWith(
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
    final surfaces = AppSurfaces.of(context);
    return Material(
      color: surfaces.surface2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: surfaces.hairline, width: 0.6),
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
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontSize: 12,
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
        style: const ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, 36)),
        ),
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
        style: const ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, 36)),
        ),
        onSelectionChanged: (values) => onSelected(values.first),
      ),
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
    return TextField(
      controller: _controller,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      textInputAction: TextInputAction.done,
      onChanged: _onChanged,
      decoration: InputDecoration(
        hintText: widget.hint,
        suffixText: widget.suffix,
        errorText: _invalid ? AppStrings.invalidNumber : null,
        suffixIcon: widget.allowEmpty && widget.value != null
            ? IconButton(
                tooltip: AppStrings.resetDefaults,
                icon: const Icon(AppIcons.close, size: 18),
                onPressed: () {
                  setState(() {
                    _invalid = false;
                    _controller.text = '';
                  });
                  widget.onChanged(null);
                },
              )
            : null,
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
    final rows = <({int kind, String? text})>[
      (kind: 0, text: null),
      if (imported.isNotEmpty) (kind: 1, text: AppStrings.importedFontsLabel),
      for (final family in imported) (kind: 2, text: family),
      if (system.isNotEmpty) (kind: 3, text: AppStrings.systemFontsLabel),
      for (final family in system) (kind: 4, text: family),
      if (system.isEmpty && imported.isEmpty && query.isNotEmpty)
        (kind: 5, text: AppStrings.noFontsFound),
    ];
    return GlassDialog(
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
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                              ),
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
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    style: IconButton.styleFrom(
                      shape: const CircleBorder(),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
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
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: readerChromeGap),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: readerChromeInset),
        child: ReaderChromeSurface(
          colors: widget.colors,
          child: Tooltip(
            message: AppStrings.statusBarSettingsTooltip,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(readerChromeRadius),
                onTap: () => unawaited(
                  showReaderStatusBarSheet(context, settings: widget.settings),
                ),
                child: SizedBox(
                  height: readerStatusBarHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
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
  return showGlassSheet<void>(
    context: context,
    builder: (sheetContext) => ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final selected = settings.statusBarItems.toSet();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetHeader(title: AppStrings.statusBarConfigure),
                const _SettingLabel(AppStrings.statusBarConfigureHint),
                _Panel(
                  children: [
                    for (final item in ReaderStatusItem.values)
                      SwitchListTile(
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
                ),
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
