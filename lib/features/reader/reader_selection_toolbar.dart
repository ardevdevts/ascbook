import 'package:galley/galley.dart' show ReaderSelection;
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../core/m3_motion.dart';
import '../../core/m3_surface.dart';
import '../../l10n/strings.dart';

/// Floating highlight/note/copy toolbar anchored to an EPUB text selection.
///
/// Galley draws the selection and its handles and publishes the result on
/// `GalleyController.selection`; presenting the actions is the app's job.
/// The toolbar hides while handles are being dragged, when the selection has
/// no text, and while none of it is on screen ([ReaderSelection.anchorRect]
/// is zero then). It must be laid out over the full reader area: the anchor
/// rectangle is in `GalleyReader` coordinates, which coincide with the stack
/// when the reader fills it.
class ReaderSelectionToolbar extends StatelessWidget {
  const ReaderSelectionToolbar({
    super.key,
    required this.selection,
    required this.onHighlight,
    required this.onNote,
    required this.onDictionary,
    required this.onCopy,
  });

  /// The current selection, or `null` when there is none.
  final ReaderSelection? selection;

  /// Called with the selection when the user taps Highlight.
  final ValueChanged<ReaderSelection> onHighlight;

  /// Called with the selection when the user taps Note.
  final ValueChanged<ReaderSelection> onNote;

  /// Called with the selection when the user taps Dictionary.
  final ValueChanged<ReaderSelection> onDictionary;

  /// Called with the selected text when the user taps Copy.
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    final selection = this.selection;
    if (selection == null ||
        selection.text.isEmpty ||
        selection.isAdjusting ||
        selection.anchorRect == Rect.zero) {
      return const SizedBox.shrink();
    }
    Widget actionButton(
      AppIconData icon,
      String tooltip,
      VoidCallback onPressed,
    ) {
      return M3EIconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        variant: M3EIconButtonVariant.standard,
        size: M3EIconButtonSize.sm,
        icon: AppIcon(icon, size: 20),
      );
    }

    final actions = <Widget>[
      actionButton(
        AppIcons.highlight,
        AppStrings.highlightAction,
        () => onHighlight(selection),
      ),
      actionButton(
        AppIcons.note,
        AppStrings.noteAction,
        () => onNote(selection),
      ),
      actionButton(
        AppIcons.dictionary,
        AppStrings.dictionaryAction,
        () => onDictionary(selection),
      ),
      actionButton(
        AppIcons.copy,
        AppStrings.copyAction,
        () => onCopy(selection.text),
      ),
    ];
    return TextSelectionToolbar(
      anchorAbove: selection.anchorRect.topCenter,
      anchorBelow: selection.anchorRect.bottomCenter,
      toolbarBuilder: (context, child) {
        final animate = !MediaQuery.disableAnimationsOf(context);
        return SpringFade(
          opacity: 1,
          initialOpacity: 0,
          spring: M3Motion.effectsFast,
          animate: animate,
          child: SpringScale(
            scale: 1,
            initialScale: 0.9,
            spring: M3Motion.spatialFast,
            animate: animate,
            child: M3Surface(
              compact: true,
              borderRadius: BorderRadius.circular(16),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: child,
            ),
          ),
        );
      },
      children: [
        for (var i = 0; i < actions.length; i++)
          Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : 4),
            child: actions[i],
          ),
      ],
    );
  }
}
