import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_back_button.dart';
import '../../core/app_icons.dart';
import '../../core/app_switch_tile.dart';
import '../../l10n/strings.dart';
import '../reader/reader_gestures.dart';
import 'app_settings.dart';
import 'settings_widgets.dart';

/// Reader gesture customization: tap zones, page swipes, and edge controls.
class ReaderGesturesSettingsScreen extends StatefulWidget {
  const ReaderGesturesSettingsScreen({super.key, required this.settings});

  final AppSettingsController settings;

  @override
  State<ReaderGesturesSettingsScreen> createState() =>
      _ReaderGesturesSettingsScreenState();
}

class _ReaderGesturesSettingsScreenState
    extends State<ReaderGesturesSettingsScreen> {
  AppSettingsController get settings => widget.settings;

  static String actionLabel(ReaderGestureAction action) => switch (action) {
    ReaderGestureAction.none => AppStrings.gestureActionNone,
    ReaderGestureAction.previousPage => AppStrings.gestureActionPreviousPage,
    ReaderGestureAction.nextPage => AppStrings.gestureActionNextPage,
    ReaderGestureAction.toggleChrome => AppStrings.gestureActionToggleChrome,
    ReaderGestureAction.brightness => AppStrings.gestureActionBrightness,
    ReaderGestureAction.volume => AppStrings.gestureActionVolume,
    ReaderGestureAction.bookmark => AppStrings.gestureActionBookmark,
    ReaderGestureAction.contents => AppStrings.gestureActionContents,
    ReaderGestureAction.search => AppStrings.gestureActionSearch,
    ReaderGestureAction.readAloud => AppStrings.gestureActionReadAloud,
    ReaderGestureAction.quickActions => AppStrings.gestureActionQuickActions,
  };

  static String gestureLabel(ReaderGesture gesture) => switch (gesture) {
    ReaderGesture.tapLeft => AppStrings.readerGesturesTapLeft,
    ReaderGesture.tapCenter => AppStrings.readerGesturesTapCenter,
    ReaderGesture.tapRight => AppStrings.readerGesturesTapRight,
    ReaderGesture.swipeLeft => AppStrings.readerGesturesSwipeLeft,
    ReaderGesture.swipeRight => AppStrings.readerGesturesSwipeRight,
    ReaderGesture.leftEdgeSwipe => AppStrings.readerGesturesLeftEdge,
    ReaderGesture.rightEdgeSwipe => AppStrings.readerGesturesRightEdge,
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final prefs = settings.readerGestures;
        return Scaffold(
          appBar: AppBar(
            leading: const AppBackButton(),
            title: const FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(AppStrings.readerGesturesSection),
            ),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  const SettingsSectionHeader(
                    title: AppStrings.readerGesturesSection,
                    description: AppStrings.readerGesturesDescription,
                  ),
                  SettingsPanel(
                    children: [
                      AppSwitchTile(
                        secondary: const AppIcon(AppIcons.gestures, size: 20),
                        title: const Text(AppStrings.readerGesturesEnableLabel),
                        subtitle: const Text(
                          AppStrings.readerGesturesEnableDescription,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        controlAffinity: ListTileControlAffinity.trailing,
                        value: prefs.enabled,
                        onChanged: settings.setReaderGesturesEnabled,
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4, right: 4),
                      child: TextButton.icon(
                        key: const ValueKey('reader-gestures-reset'),
                        onPressed: prefs.isDefault
                            ? null
                            : settings.resetReaderGestures,
                        icon: const AppIcon(AppIcons.restore, size: 18),
                        label: const Text(AppStrings.readerGesturesReset),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _GestureSection(
                    title: AppStrings.readerGesturesTapZones,
                    gestures: const [
                      ReaderGesture.tapLeft,
                      ReaderGesture.tapCenter,
                      ReaderGesture.tapRight,
                    ],
                    prefs: prefs,
                    onChanged: settings.setReaderGestureAction,
                  ),
                  const SizedBox(height: 20),
                  _GestureSection(
                    title: AppStrings.readerGesturesSwipes,
                    gestures: const [
                      ReaderGesture.swipeLeft,
                      ReaderGesture.swipeRight,
                    ],
                    prefs: prefs,
                    onChanged: settings.setReaderGestureAction,
                  ),
                  const SizedBox(height: 20),
                  _GestureSection(
                    title: AppStrings.readerGesturesEdges,
                    description: AppStrings.readerGesturesEdgesDescription,
                    gestures: const [
                      ReaderGesture.leftEdgeSwipe,
                      ReaderGesture.rightEdgeSwipe,
                    ],
                    prefs: prefs,
                    onChanged: settings.setReaderGestureAction,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GestureSection extends StatelessWidget {
  const _GestureSection({
    required this.title,
    required this.gestures,
    required this.prefs,
    required this.onChanged,
    this.description,
  });

  final String title;
  final String? description;
  final List<ReaderGesture> gestures;
  final ReaderGestureSettings prefs;
  final void Function(ReaderGesture gesture, ReaderGestureAction action)
  onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMediumEmphasized),
              if (description != null) ...[
                const SizedBox(height: 2),
                Text(
                  description!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        SettingsPanel(
          children: [
            for (var i = 0; i < gestures.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 0.6,
                  thickness: 0.6,
                  indent: 16,
                  color: scheme.outlineVariant,
                ),
              _GestureBindingRow(
                gesture: gestures[i],
                action: prefs.actionFor(gestures[i]),
                onChanged: (action) => onChanged(gestures[i], action),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _GestureBindingRow extends StatelessWidget {
  const _GestureBindingRow({
    required this.gesture,
    required this.action,
    required this.onChanged,
  });

  final ReaderGesture gesture;
  final ReaderGestureAction action;
  final ValueChanged<ReaderGestureAction> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final options = ReaderGestureSettings.allowedActionsFor(gesture);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              _ReaderGesturesSettingsScreenState.gestureLabel(gesture),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLargeEmphasized,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<ReaderGestureAction>(
                key: ValueKey('gesture-binding-${gesture.name}'),
                value: action,
                isExpanded: true,
                borderRadius: BorderRadius.circular(14),
                dropdownColor: scheme.surfaceContainerHigh,
                icon: AppIcon(
                  AppIcons.chevronDown,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurface,
                ),
                onChanged: (value) {
                  if (value != null) onChanged(value);
                },
                items: [
                  for (final option in options)
                    DropdownMenuItem<ReaderGestureAction>(
                      value: option,
                      child: Text(
                        _ReaderGesturesSettingsScreenState.actionLabel(option),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
