import 'dart:math' as math;

import 'package:galley/galley.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

import '../../core/app_icons.dart';
import '../../l10n/strings.dart';
import '../settings/app_settings.dart';
import 'reader_chrome_style.dart';
import 'reader_ribbon.dart' show readerStatusBarTotalHeight;

/// Popup that shows the note for a tapped footnote call.
///
/// The note fragment is rendered with [GalleyNoteView] in the book's own
/// formatting on the reader background. Tapping outside or Close dismisses
/// it; Go to footnote calls [onGoTo] so the reader can jump to the note's
/// location in the book.
class ReaderFootnotePopup extends StatelessWidget {
  const ReaderFootnotePopup({
    super.key,
    required this.controller,
    required this.note,
    required this.colors,
    required this.onClose,
    required this.onGoTo,
  });

  /// Key of the full-screen barrier that dismisses the popup.
  static const barrierKey = Key('reader-footnote-barrier');

  /// Controller of the book in which the note was tapped.
  final GalleyController controller;

  /// The note to show.
  final ReaderNote note;

  /// Reader theme colors used by the popup and its controls.
  final ReaderColors colors;

  /// Called when the popup is dismissed.
  final VoidCallback onClose;

  /// Called when the reader should jump to the note's location.
  final VoidCallback onGoTo;

  @override
  Widget build(BuildContext context) {
    final foreground = colors.foregroundColor;
    final muted = readerMutedTextColor(colors);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = math.max(0.0, constraints.maxWidth - 32);
        final maxWidth = math.min(440.0, availableWidth);
        final availableHeight = math.max(
          0.0,
          constraints.maxHeight - readerStatusBarTotalHeight - bottomInset - 24,
        );
        final maxHeight = math.min(
          availableHeight,
          constraints.maxHeight * 0.56,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                key: barrierKey,
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: onClose,
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.18)),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: readerStatusBarTotalHeight + bottomInset + 12,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: maxWidth,
                    maxHeight: maxHeight,
                  ),
                  child: Material(
                    color: colors.backgroundColor,
                    elevation: 6,
                    shadowColor: Colors.black54,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: foreground.withValues(alpha: 0.14),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                            child: GalleyNoteView(
                              controller: controller,
                              note: note,
                              placeholder: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Center(
                                  child: SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: foreground.withValues(alpha: 0.12),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              TextButton(
                                onPressed: onClose,
                                style: TextButton.styleFrom(
                                  foregroundColor: muted,
                                ),
                                child: const Text(AppStrings.close),
                              ),
                              TextButton.icon(
                                onPressed: onGoTo,
                                style: TextButton.styleFrom(
                                  foregroundColor: foreground,
                                ),
                                icon: const AppIcon(
                                  AppIcons.chevronRight,
                                  size: 18,
                                ),
                                label: const Text(AppStrings.footnoteGoTo),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
