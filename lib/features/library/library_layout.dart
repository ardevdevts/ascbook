import 'package:material_ui/material_ui.dart';

/// Width below which the floating bottom navigation bar is shown.
const double compactNavigationBreakpoint = 600;

/// Bottom padding for tab content that clears the floating compact navigation
/// bar while preserving [clearance] above it.
double libraryTabBottomPadding(BuildContext context, double clearance) {
  final media = MediaQuery.of(context);
  if (media.size.width >= compactNavigationBreakpoint) {
    return clearance;
  }
  return clearance + media.padding.bottom;
}
