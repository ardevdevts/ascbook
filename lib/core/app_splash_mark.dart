import 'package:flutter/widgets.dart';

/// Brand mark shared by the native launch screens and the startup loader.
///
/// The asset is generated from `assets/icon/app_icon.png` by
/// `tool/generate_app_icons.py`.
class AppSplashMark extends StatelessWidget {
  const AppSplashMark({super.key, this.size = defaultSize});

  static const String asset = 'assets/icon/splash_mark.png';
  static const double defaultSize = 96;

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      asset,
      width: size,
      height: size,
      excludeFromSemantics: true,
      filterQuality: FilterQuality.medium,
    );
  }
}
