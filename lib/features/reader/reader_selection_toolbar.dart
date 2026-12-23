import 'package:galley/galley.dart' show ReaderSelection;
import 'package:material_ui/material_ui.dart';

import '../../core/app_icons.dart';
import '../../core/app_surfaces.dart';
import '../../core/glass_surface.dart';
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
    final hasGlass = Theme.of(context).extension<AppSurfaces>() != null;
    return TextSelectionToolbar(
      anchorAbove: selection.anchorRect.topCenter,
      anchorBelow: selection.anchorRect.bottomCenter,
      toolbarBuilder: (context, child) {
        if (!hasGlass) {
          return Material(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: child,
          );
        }
        return GlassSurface(
          compact: true,
          borderRadius: BorderRadius.circular(22),
          child: child,
        );
      },
      children: [
        IconButton(
          tooltip: AppStrings.highlightAction,
          onPressed: () => onHighlight(selection),
          icon: const Icon(AppIcons.highlight, size: 20),
        ),
        IconButton(
          tooltip: AppStrings.noteAction,
          onPressed: () => onNote(selection),
          icon: const Icon(AppIcons.note, size: 20),
        ),
        IconButton(
          tooltip: AppStrings.dictionaryAction,
          onPressed: () => onDictionary(selection),
          icon: const Icon(AppIcons.dictionary, size: 20),
        ),
        IconButton(
          tooltip: AppStrings.copyAction,
          onPressed: () => onCopy(selection.text),
          icon: const Icon(AppIcons.copy, size: 20),
        ),
      ],
    );
  }
}
