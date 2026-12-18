import 'package:galley/galley.dart' show ReaderSelection;
import 'package:material_ui/material_ui.dart';

import '../../l10n/strings.dart';

/// Floating copy/clear toolbar anchored to an EPUB text selection.
///
/// Galley draws the selection and its handles and publishes the result on
/// `GalleyController.selection`; presenting the copy action is the app's job.
/// The toolbar hides while handles are being dragged, when the selection has
/// no text, and while none of it is on screen ([ReaderSelection.anchorRect]
/// is zero then). It must be laid out over the full reader area: the anchor
/// rectangle is in `GalleyReader` coordinates, which coincide with the stack
/// when the reader fills it.
class ReaderSelectionToolbar extends StatelessWidget {
  const ReaderSelectionToolbar({
    super.key,
    required this.selection,
    required this.onDictionary,
    required this.onCopy,
    required this.onClear,
  });

  /// The current selection, or `null` when there is none.
  final ReaderSelection? selection;

  /// Called with the selection when the user taps Dictionary.
  final ValueChanged<ReaderSelection> onDictionary;

  /// Called with the selected text when the user taps Copy.
  final ValueChanged<String> onCopy;

  /// Called when the user dismisses the selection without copying.
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final selection = this.selection;
    if (selection == null ||
        selection.text.isEmpty ||
        selection.isAdjusting ||
        selection.anchorRect == Rect.zero) {
      return const SizedBox.shrink();
    }
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: TextSelectionToolbarAnchors(
        primaryAnchor: selection.anchorRect.topCenter,
        secondaryAnchor: selection.anchorRect.bottomCenter,
      ),
      buttonItems: [
        ContextMenuButtonItem(
          onPressed: () => onCopy(selection.text),
          type: ContextMenuButtonType.copy,
        ),
        ContextMenuButtonItem(
          onPressed: onClear,
          type: ContextMenuButtonType.custom,
          label: AppStrings.clearSelection,
        ),
        ContextMenuButtonItem(
          onPressed: () => onDictionary(selection),
          type: ContextMenuButtonType.custom,
          label: AppStrings.dictionaryAction,
        ),
      ],
    );
  }
}
