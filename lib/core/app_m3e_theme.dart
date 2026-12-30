import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

/// [M3ETheme] wrapper that preserves the Material 2025 text theme, including
/// the emphasized styles that [M3EResolvedTheme] drops when it projects the
/// M3 Expressive theme onto Material [Theme].
class AppM3ETheme extends StatelessWidget {
  const AppM3ETheme({super.key, required this.data, required this.child});

  final M3EThemeData data;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final materialTextTheme = Theme.of(context).textTheme;
    return M3ETheme(
      data: data,
      child: Builder(
        builder: (m3eContext) {
          final projected = Theme.of(m3eContext);
          return Theme(
            data: projected.copyWith(textTheme: materialTextTheme),
            child: child,
          );
        },
      ),
    );
  }
}
