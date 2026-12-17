import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'features/library/library_screen.dart';
import 'l10n/strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  runApp(const AscBookApp());
}

class AscBookApp extends StatelessWidget {
  const AscBookApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppStrings.appTitle,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5B4A8A)),
        useMaterial3: true,
      ),
      home: const LibraryScreen(),
    );
  }
}
