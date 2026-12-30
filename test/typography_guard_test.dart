import 'dart:io';
import 'dart:math' as math;

import 'package:ascbook/features/library/library_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:ascbook/features/reader/reader_chrome_style.dart';
import 'package:ascbook/features/settings/app_settings.dart';
import 'package:ascbook/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart'
    hide CornerRounding, RoundedPolygon;

const _readerContentFiles = {
  'lib/features/reader/markdown_view.dart',
  'lib/features/reader/text_reader_screen.dart',
};

const _fontSizeExemptFiles = {
  'lib/features/reader/markdown_view.dart',
  'lib/features/reader/text_reader_screen.dart',
  'lib/features/reader/epub_reader_screen.dart',
  'lib/features/settings/app_settings.dart',
};

final _m3FontSizes = <double>{11, 12, 14, 16, 22, 24, 28, 32, 36, 45, 57};

void main() {
  group('M3 typography guards', () {
    test(
      'theme role styles never override size, weight, height, or tracking',
      () {
        final offenders = <String>[];
        final roleCopy = RegExp(r'textTheme\.([a-zA-Z]+)(\?)?\.copyWith\(');
        final geometry = RegExp(
          r'\b(fontSize|fontWeight|height|letterSpacing):',
        );
        for (final file in _dartFiles('lib')) {
          final source = file.readAsStringSync();
          for (final match in roleCopy.allMatches(source)) {
            final args = _balancedArgs(source, match.end - 1);
            if (geometry.hasMatch(args)) {
              offenders.add('${_relative(file)}: ${match.group(0)}$args)');
            }
          }
        }
        expect(
          offenders,
          isEmpty,
          reason: 'Use M3 baseline or *Emphasized role tokens instead of geometry overrides.',
        );
      },
    );

    test('raw TextStyle geometry stays inside reader content files', () {
      final offenders = <String>[];
      final textStyle = RegExp(r'(?<![A-Za-z])TextStyle\(');
      final geometry = RegExp(r'\b(fontSize|fontWeight|height|letterSpacing):');
      for (final file in _dartFiles('lib')) {
        final rel = _relative(file);
        if (_readerContentFiles.contains(rel)) continue;
        final source = file.readAsStringSync();
        for (final match in textStyle.allMatches(source)) {
          final args = _balancedArgs(source, match.end - 1);
          if (geometry.hasMatch(args)) {
            offenders.add('$rel: TextStyle($args)');
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason: 'Use theme text roles plus color in UI chrome.',
      );
    });

    test('font sizes stay on the M3 scale outside reader content', () {
      final offenders = <String>[];
      final fontSize = RegExp(r'fontSize:\s*([0-9]+(?:\.[0-9]+)?)');
      for (final file in _dartFiles('lib')) {
        final rel = _relative(file);
        if (_fontSizeExemptFiles.contains(rel)) continue;
        final source = file.readAsStringSync();
        for (final match in fontSize.allMatches(source)) {
          final value = double.parse(match.group(1)!);
          if (!_m3FontSizes.contains(value)) {
            offenders.add('$rel: fontSize: ${match.group(1)}');
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason: 'Only M3 scale sizes are allowed outside reader content.',
      );
    });

    test('changing numbers use tabular figures', () {
      for (final path in [
        'lib/features/stats/reading_stats_screen.dart',
        'lib/features/reader/reader_ribbon.dart',
        'lib/features/settings/debug_screen.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(
          source.contains('FontFeature.tabularFigures()'),
          isTrue,
          reason: '$path should use tabular figures for changing numbers.',
        );
      }
    });

    test('M3ETheme is only constructed through AppM3ETheme', () {
      final offenders = <String>[];
      final direct = RegExp(r'(?<![A-Za-z])M3ETheme\(');
      for (final file in _dartFiles('lib')) {
        final rel = _relative(file);
        if (rel == 'lib/core/app_m3e_theme.dart') continue;
        if (direct.hasMatch(file.readAsStringSync())) offenders.add(rel);
      }
      expect(
        offenders,
        isEmpty,
        reason: 'Use AppM3ETheme; nested M3ETheme projections drop emphasized font families.',
      );
    });

    test('text reader caps the reading measure instead of a fixed 760px', () {
      final source = File('lib/features/reader/text_reader_screen.dart')
          .readAsStringSync();
      expect(source.contains('maxWidth: 760'), isFalse);
      expect(source.contains('* 34'), isTrue);
    });
  });

  group('M3 typography theme', () {
    testWidgets(
      'exposes baseline and emphasized 2025 tokens with M3 component roles',
      (tester) async {
        final settings = AppSettingsController();
        await tester.pumpWidget(AscBookApp(settings: settings));
        await tester.pump();

        final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
        for (final theme in [app.theme!, app.darkTheme!]) {
          final text = theme.textTheme;
          expect(text.titleLarge?.fontSize, 22);
          expect(text.titleLarge?.fontWeight, FontWeight.w400);
          expect(text.titleLargeEmphasized?.fontSize, 22);
          expect(text.titleLargeEmphasized?.fontWeight, FontWeight.w500);
          expect(text.headlineSmallEmphasized?.fontSize, 24);
          expect(text.headlineSmallEmphasized?.fontWeight, FontWeight.w500);
          expect(text.titleMediumEmphasized?.fontSize, 16);
          expect(text.titleMediumEmphasized?.fontWeight, FontWeight.w700);
          expect(text.titleSmallEmphasized?.fontWeight, FontWeight.w700);
          expect(text.bodySmallEmphasized?.fontWeight, FontWeight.w500);
          expect(text.labelLargeEmphasized?.fontWeight, FontWeight.w700);
          expect(text.labelMediumEmphasized?.fontWeight, FontWeight.w700);
          expect(text.labelSmallEmphasized?.fontWeight, FontWeight.w700);
          expect(text.bodyMedium?.fontSize, 14);
          expect(text.bodyMedium?.height, closeTo(1.43, 0.02));
          expect(text.bodySmall?.fontSize, 12);
          expect(text.bodySmall?.height, closeTo(1.33, 0.02));

          expect(theme.dialogTheme.titleTextStyle?.fontSize, 24);
          expect(theme.dialogTheme.titleTextStyle?.fontWeight, FontWeight.w500);
          expect(theme.tabBarTheme.labelStyle?.fontSize, 14);
          expect(theme.tabBarTheme.labelStyle?.fontWeight, FontWeight.w700);
          expect(
            theme.tabBarTheme.unselectedLabelStyle?.fontWeight,
            FontWeight.w500,
          );
          expect(theme.popupMenuTheme.textStyle?.fontSize, 14);
          expect(theme.popupMenuTheme.textStyle?.fontWeight, FontWeight.w500);
          expect(
            theme.dropdownMenuTheme.textStyle?.fontWeight,
            FontWeight.w500,
          );
          expect(theme.inputDecorationTheme.labelStyle?.fontSize, 16);
          expect(theme.inputDecorationTheme.floatingLabelStyle?.fontSize, 12);
          expect(theme.inputDecorationTheme.hintStyle?.fontSize, 16);
          expect(theme.tooltipTheme.textStyle?.fontSize, 12);
          expect(theme.tooltipTheme.textStyle?.fontWeight, FontWeight.w400);
          expect(theme.appBarTheme.titleTextStyle?.fontSize, 22);
          expect(theme.appBarTheme.titleTextStyle?.fontWeight, FontWeight.w400);
          expect(text.bodyMedium?.fontFamilyFallback, contains('Roboto'));
        }

        final m3e = tester.widget<M3ETheme>(find.byType(M3ETheme).first);
        expect(
          m3e.data.typography.baseline.titleLarge.fontFamily,
          'Google Sans',
        );
        expect(
          m3e.data.typography.baseline.titleLarge.fontFamilyFallback,
          contains('Roboto'),
        );

        final live = Theme.of(tester.element(find.byType(LibraryScreen)))
            .textTheme;
        for (final style in [
          live.headlineLargeEmphasized,
          live.headlineSmallEmphasized,
          live.titleLargeEmphasized,
          live.titleMediumEmphasized,
          live.titleSmallEmphasized,
          live.bodyLargeEmphasized,
          live.bodyMediumEmphasized,
          live.bodySmallEmphasized,
          live.labelLargeEmphasized,
          live.labelMediumEmphasized,
          live.labelSmallEmphasized,
        ]) {
          expect(style?.fontFamily, 'Google Sans');
          expect(style?.fontFamilyFallback, contains('Roboto'));
        }

        final wrongFamilies = <String>[];
        final richTexts = find.descendant(
          of: find.byType(LibraryScreen),
          matching: find.byType(RichText),
        );
        for (final element in richTexts.evaluate()) {
          final paragraph = element.renderObject as RenderParagraph;
          paragraph.text.visitChildren((span) {
            if (span is TextSpan && (span.text ?? '').trim().isNotEmpty) {
              final family = span.style?.fontFamily;
              if (family == 'Google Sans') return true;
              if (family != null && family.contains('Material')) return true;
              wrongFamilies.add('${span.text} (family: $family)');
            }
            return true;
          });
        }
        expect(
          wrongFamilies,
          isEmpty,
          reason: 'Library text must resolve to Google Sans, including inside nested theme wrappers.',
        );
      },
    );
  });

  group('reader chrome contrast', () {
    test('muted reader text meets 4.5:1 in every default reader theme', () {
      for (final preset in defaultReaderThemes()) {
        for (final colors in [preset.light, preset.dark]) {
          final muted = readerMutedTextColor(colors);
          final ratio = _contrastRatio(muted, colors.backgroundColor);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '${preset.name} (${colors.background}/${colors.foreground}) muted text ratio $ratio',
          );
        }
      }
    });
  });
}

List<File> _dartFiles(String root) =>
    Directory(root)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

String _relative(File file) => file.path.replaceAll('\\', '/');

String _balancedArgs(String source, int openParen) {
  var depth = 0;
  for (var i = openParen; i < source.length; i++) {
    final c = source[i];
    if (c == '(') depth++;
    if (c == ')') {
      depth--;
      if (depth == 0) return source.substring(openParen + 1, i);
    }
  }
  return source.substring(openParen + 1);
}

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}
