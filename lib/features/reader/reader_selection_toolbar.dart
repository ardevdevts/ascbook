import 'package:galley/galley.dart' show ReaderSelection;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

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
    return AdaptiveTextSelectionToolbar(
      anchors: TextSelectionToolbarAnchors(
        primaryAnchor: selection.anchorRect.topCenter,
        secondaryAnchor: selection.anchorRect.bottomCenter,
      ),
      children: [
        IconButton(
          tooltip: AppStrings.highlightAction,
          onPressed: () => onHighlight(selection),
          icon: const Icon(LucideIcons.highlighter),
        ),
        IconButton(
          tooltip: AppStrings.noteAction,
          onPressed: () => onNote(selection),
          icon: const Icon(LucideIcons.notebookPen),
        ),
        IconButton(
          tooltip: AppStrings.dictionaryAction,
          onPressed: () => onDictionary(selection),
          icon: const Icon(LucideIcons.bookOpenText),
        ),
        IconButton(
          tooltip: AppStrings.copyAction,
          onPressed: () => onCopy(selection.text),
          icon: const Icon(LucideIcons.copy),
        ),
      ],
    );
  }
}
