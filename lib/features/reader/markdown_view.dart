import 'package:material_ui/material_ui.dart';

import '../text/plain_text.dart';
import 'reader_chrome_style.dart';

/// One rendered block of a Markdown document.
sealed class MarkdownBlock {
  const MarkdownBlock();
}

class MarkdownHeading extends MarkdownBlock {
  const MarkdownHeading(this.level, this.text);

  final int level;
  final String text;
}

class MarkdownParagraph extends MarkdownBlock {
  const MarkdownParagraph(this.text);

  final String text;
}

class MarkdownCodeBlock extends MarkdownBlock {
  const MarkdownCodeBlock(this.code, {this.language});

  final String code;
  final String? language;
}

class MarkdownQuote extends MarkdownBlock {
  const MarkdownQuote(this.text);

  final String text;
}

class MarkdownListItem extends MarkdownBlock {
  const MarkdownListItem({
    required this.marker,
    required this.text,
    required this.depth,
    required this.ordered,
  });

  final String marker;
  final String text;
  final int depth;
  final bool ordered;
}

class MarkdownRule extends MarkdownBlock {
  const MarkdownRule();
}

class MarkdownTable extends MarkdownBlock {
  const MarkdownTable(this.header, this.rows);

  final List<String> header;
  final List<List<String>> rows;
}

/// Parses the Markdown subset the preview supports into blocks.
///
/// Headings, paragraphs, fenced code, quotes, lists, rules, and pipe tables
/// are recognized; inline formatting is handled when the blocks are rendered.
List<MarkdownBlock> parseMarkdown(String source) {
  final lines = source
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  final blocks = <MarkdownBlock>[];
  var index = 0;

  while (index < lines.length) {
    final line = lines[index];
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      index++;
      continue;
    }

    final fence = RegExp(r'^\s{0,3}(`{3,}|~{3,})(.*)$').firstMatch(line);
    if (fence != null) {
      final marker = fence.group(1)!;
      final language = fence.group(2)!.trim();
      final code = <String>[];
      index++;
      final close = RegExp(
        '^\\s{0,3}${RegExp.escape(marker[0])}{${marker.length},}\\s*\$',
      );
      while (index < lines.length) {
        if (close.hasMatch(lines[index])) {
          index++;
          break;
        }
        code.add(lines[index]);
        index++;
      }
      blocks.add(
        MarkdownCodeBlock(
          code.join('\n'),
          language: language.isEmpty ? null : language,
        ),
      );
      continue;
    }

    final heading = RegExp(r'^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$')
        .firstMatch(line);
    if (heading != null) {
      blocks.add(MarkdownHeading(heading.group(1)!.length, heading.group(2)!));
      index++;
      continue;
    }

    if (index + 1 < lines.length) {
      final underline = RegExp(r'^\s{0,3}(=+|-+)\s*$')
          .firstMatch(lines[index + 1]);
      if (underline != null && trimmed.isNotEmpty) {
        blocks.add(
          MarkdownHeading(underline.group(1)!.startsWith('=') ? 1 : 2, trimmed),
        );
        index += 2;
        continue;
      }
    }

    if (RegExp(r'^\s{0,3}((\*\s*){3,}|(-\s*){3,}|(_\s*){3,})$')
        .hasMatch(line)) {
      blocks.add(const MarkdownRule());
      index++;
      continue;
    }

    if (line.contains('|') &&
        index + 1 < lines.length &&
        _isTableSeparator(lines[index + 1])) {
      final header = _splitTableRow(line);
      index += 2;
      final rows = <List<String>>[];
      while (index < lines.length &&
          lines[index].trim().isNotEmpty &&
          lines[index].contains('|')) {
        rows.add(_splitTableRow(lines[index]));
        index++;
      }
      blocks.add(MarkdownTable(header, rows));
      continue;
    }

    if (trimmed.startsWith('>')) {
      final quote = <String>[];
      while (index < lines.length && lines[index].trimLeft().startsWith('>')) {
        var content = lines[index].trimLeft().substring(1);
        if (content.startsWith(' ')) content = content.substring(1);
        quote.add(content);
        index++;
      }
      blocks.add(MarkdownQuote(quote.join('\n')));
      continue;
    }

    final list = RegExp(r'^(\s*)([-*+]|\d+[.)])\s+(.*)$').firstMatch(line);
    if (list != null) {
      final indent = list.group(1)!.replaceAll('\t', '    ').length;
      final marker = list.group(2)!;
      blocks.add(
        MarkdownListItem(
          marker: RegExp(r'^\d').hasMatch(marker) ? marker : '•',
          text: list.group(3)!,
          depth: indent ~/ 2,
          ordered: RegExp(r'^\d').hasMatch(marker),
        ),
      );
      index++;
      continue;
    }

    final paragraph = <String>[trimmed];
    index++;
    while (index < lines.length) {
      final next = lines[index].trim();
      if (next.isEmpty || _startsBlock(lines[index])) break;
      paragraph.add(next);
      index++;
    }
    blocks.add(MarkdownParagraph(paragraph.join(' ')));
  }

  return blocks;
}

/// Parses [source] and splits text blocks too large to lay out at once.
List<MarkdownBlock> parseMarkdownDocument(
  String source, {
  int maxBlockLength = 4000,
}) {
  final result = <MarkdownBlock>[];
  void split(String text, MarkdownBlock Function(String chunk) build) {
    final ends = textChunkEnds(text, maxLength: maxBlockLength);
    if (ends.length <= 1) {
      result.add(build(text));
      return;
    }
    var start = 0;
    for (final end in ends) {
      result.add(build(text.substring(start, end)));
      start = end;
    }
  }

  for (final block in parseMarkdown(source)) {
    switch (block) {
      case MarkdownParagraph(:final text):
        split(text, MarkdownParagraph.new);
      case MarkdownQuote(:final text):
        split(text, MarkdownQuote.new);
      case MarkdownCodeBlock(:final code, :final language):
        final ends = textChunkEnds(code, maxLength: maxBlockLength);
        if (ends.length <= 1) {
          result.add(block);
        } else {
          var start = 0;
          var first = true;
          for (final end in ends) {
            result.add(
              MarkdownCodeBlock(
                code.substring(start, end),
                language: first ? language : null,
              ),
            );
            first = false;
            start = end;
          }
        }
      case MarkdownListItem(
        :final marker,
        :final text,
        :final depth,
        :final ordered,
      ):
        final ends = textChunkEnds(text, maxLength: maxBlockLength);
        if (ends.length <= 1) {
          result.add(block);
        } else {
          var start = 0;
          var first = true;
          for (final end in ends) {
            result.add(
              MarkdownListItem(
                marker: first ? marker : '',
                text: text.substring(start, end),
                depth: depth,
                ordered: ordered,
              ),
            );
            first = false;
            start = end;
          }
        }
      default:
        result.add(block);
    }
  }
  return result;
}

bool _startsBlock(String line) {
  final text = line.trimLeft();
  if (text.isEmpty) return true;
  if (RegExp(r'^#{1,6}\s').hasMatch(text)) return true;
  if (RegExp(r'^(`{3,}|~{3,})').hasMatch(text)) return true;
  if (text.startsWith('>')) return true;
  if (RegExp(r'^([-*+]|\d+[.)])\s+').hasMatch(text)) return true;
  if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(text)) return true;
  return false;
}

bool _isTableSeparator(String line) {
  if (!line.contains('-') || !line.contains('|')) return false;
  for (final cell in _splitTableRow(line)) {
    if (!RegExp(r'^:?-{1,}:?$').hasMatch(cell)) return false;
  }
  return true;
}

List<String> _splitTableRow(String line) {
  var value = line.trim();
  if (value.startsWith('|')) value = value.substring(1);
  if (value.endsWith('|') && !value.endsWith(r'\|')) {
    value = value.substring(0, value.length - 1);
  }
  final cells = <String>[];
  final buffer = StringBuffer();
  var escaped = false;
  for (final rune in value.runes) {
    final char = String.fromCharCode(rune);
    if (escaped) {
      buffer.write(char);
      escaped = false;
    } else if (char == '\\') {
      escaped = true;
    } else if (char == '|') {
      cells.add(buffer.toString().trim());
      buffer.clear();
    } else {
      buffer.write(char);
    }
  }
  cells.add(buffer.toString().trim());
  return cells;
}

/// Renders one parsed Markdown block with the app's typography.
///
/// Wrap it in a [SelectionArea] to make the text selectable.
class MarkdownBlockView extends StatelessWidget {
  const MarkdownBlockView({
    super.key,
    required this.block,
    this.baseStyle,
    this.accentColor,
    this.backgroundColor,
  });

  final MarkdownBlock block;

  /// Body text style. Defaults to the theme's body text.
  final TextStyle? baseStyle;

  /// Color for links. Defaults to the theme's primary color.
  final Color? accentColor;

  /// Background the markdown is drawn on, used for muted text contrast.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = baseStyle ?? theme.textTheme.bodyMedium ?? const TextStyle();
    final accent = accentColor ?? theme.colorScheme.primary;
    final baseSize = base.fontSize ?? 15;
    final textColor = base.color ?? theme.colorScheme.onSurface;
    final background = backgroundColor ?? theme.colorScheme.surface;
    final codeBackground = textColor.withValues(alpha: 0.07);
    final outline = textColor.withValues(alpha: 0.2);

    final children = <Widget>[];
    switch (block) {
      case MarkdownHeading(:final level, :final text):
        children.add(
          Padding(
            padding: EdgeInsets.only(top: level <= 2 ? 14 : 8, bottom: 8),
            child: Text.rich(
              TextSpan(
                children: _inlineSpans(
                  text,
                  base.copyWith(
                    fontSize: baseSize * _headingScale(level),
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                  accent: accent,
                  codeBackground: codeBackground,
                ),
              ),
            ),
          ),
        );
      case MarkdownParagraph(:final text):
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text.rich(
              TextSpan(
                children: _inlineSpans(
                  text,
                  base.copyWith(height: base.height ?? 1.5),
                  accent: accent,
                  codeBackground: codeBackground,
                ),
              ),
            ),
          ),
        );
      case MarkdownCodeBlock(:final code, :final language):
        children.add(
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: codeBackground,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (language != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      language.toUpperCase(),
                      style: base.copyWith(
                        fontSize: baseSize * 0.72,
                        letterSpacing: 0.6,
                        fontWeight: FontWeight.w600,
                        color: readerMutedColorFor(textColor, background),
                      ),
                    ),
                  ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    code,
                    style: _monospace(
                      base.copyWith(fontSize: baseSize * 0.9, height: 1.45),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case MarkdownQuote(:final text):
        children.add(
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.fromLTRB(12, 2, 0, 2),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: accent.withValues(alpha: 0.5),
                  width: 3,
                ),
              ),
            ),
            child: Text.rich(
              TextSpan(
                children: _inlineSpans(
                  text,
                  base.copyWith(
                    color: readerMutedColorFor(textColor, background),
                    fontStyle: FontStyle.italic,
                    height: base.height ?? 1.5,
                  ),
                  accent: accent,
                  codeBackground: codeBackground,
                ),
              ),
            ),
          ),
        );
      case MarkdownListItem(
        :final marker,
        :final text,
        :final depth,
        :final ordered,
      ):
        children.add(
          Padding(
            padding: EdgeInsets.only(left: depth * 16.0, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: ordered ? 30 : 18,
                  child: Text(
                    marker,
                    style: base.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: _inlineSpans(
                        text,
                        base.copyWith(height: base.height ?? 1.5),
                        accent: accent,
                        codeBackground: codeBackground,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case MarkdownRule():
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Container(height: 0.6, color: outline),
          ),
        );
      case MarkdownTable(:final header, :final rows):
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _TableView(
              header: header,
              rows: rows,
              base: base,
              accent: accent,
              codeBackground: codeBackground,
              outline: outline,
            ),
          ),
        );
    }

    return children.single;
  }
}

double _headingScale(int level) => switch (level) {
  1 => 1.7,
  2 => 1.45,
  3 => 1.25,
  4 => 1.12,
  5 => 1.0,
  _ => 0.92,
};

TextStyle _monospace(TextStyle style) => style.copyWith(
  fontFamily: monospaceFontFamily,
  fontFamilyFallback: const ['Consolas', 'Menlo', 'DejaVu Sans Mono'],
);

class _TableView extends StatelessWidget {
  const _TableView({
    required this.header,
    required this.rows,
    required this.base,
    required this.accent,
    required this.codeBackground,
    required this.outline,
  });

  final List<String> header;
  final List<List<String>> rows;
  final TextStyle base;
  final Color accent;
  final Color codeBackground;
  final Color outline;

  @override
  Widget build(BuildContext context) {
    final columns = header.length;
    Widget cell(String text, {required bool isHeader}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text.rich(
          TextSpan(
            children: _inlineSpans(
              text,
              base.copyWith(
                fontWeight: isHeader ? FontWeight.w600 : FontWeight.w400,
              ),
              accent: accent,
              codeBackground: codeBackground,
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Table(
        border: TableBorder.all(color: outline, width: 0.6),
        defaultVerticalAlignment: TableCellVerticalAlignment.top,
        children: [
          TableRow(
            decoration: BoxDecoration(color: codeBackground),
            children: [for (final value in header) cell(value, isHeader: true)],
          ),
          for (final row in rows)
            TableRow(
              children: [
                for (var i = 0; i < columns; i++)
                  cell(i < row.length ? row[i] : '', isHeader: false),
              ],
            ),
        ],
      ),
    );
  }
}

final RegExp _inlinePattern = RegExp(
  r'\\.'
  r'|`([^`]+)`'
  r'|\[([^\]]+)\]\(([^)\s]+)(?:\s+"[^"]*")?\)'
  r'|\*\*(.+?)\*\*'
  r'|__(.+?)__'
  r'|~~(.+?)~~'
  r'|\*([^*\n]+)\*',
);

List<InlineSpan> _inlineSpans(
  String text,
  TextStyle style, {
  required Color accent,
  required Color codeBackground,
  int depth = 0,
}) {
  final spans = <InlineSpan>[];
  var index = 0;
  for (final match in _inlinePattern.allMatches(text)) {
    if (match.start > index) {
      spans.add(
        TextSpan(text: text.substring(index, match.start), style: style),
      );
    }
    final raw = match.group(0)!;
    if (raw.startsWith('\\') && raw.length == 2) {
      spans.add(TextSpan(text: raw[1], style: style));
    } else if (match.group(1) != null) {
      spans.add(
        TextSpan(
          text: match.group(1),
          style: _monospace(style.copyWith(backgroundColor: codeBackground)),
        ),
      );
    } else if (match.group(2) != null) {
      spans.add(
        TextSpan(
          text: match.group(2),
          style: style.copyWith(
            color: accent,
            decoration: TextDecoration.underline,
            decorationColor: accent,
          ),
        ),
      );
    } else if (match.group(4) != null) {
      spans.addAll(
        _nested(
          match.group(4)!,
          style,
          accent,
          codeBackground,
          depth,
          bold: true,
        ),
      );
    } else if (match.group(5) != null) {
      spans.addAll(
        _nested(
          match.group(5)!,
          style,
          accent,
          codeBackground,
          depth,
          bold: true,
        ),
      );
    } else if (match.group(6) != null) {
      spans.addAll(
        _nested(
          match.group(6)!,
          style,
          accent,
          codeBackground,
          depth,
          strike: true,
        ),
      );
    } else if (match.group(7) != null) {
      spans.addAll(
        _nested(
          match.group(7)!,
          style,
          accent,
          codeBackground,
          depth,
          italic: true,
        ),
      );
    }
    index = match.end;
  }
  if (index < text.length) {
    spans.add(TextSpan(text: text.substring(index), style: style));
  }
  return spans;
}

List<InlineSpan> _nested(
  String text,
  TextStyle style,
  Color accent,
  Color codeBackground,
  int depth, {
  bool bold = false,
  bool italic = false,
  bool strike = false,
}) {
  if (depth >= 4) return [TextSpan(text: text, style: style)];
  return _inlineSpans(
    text,
    style.copyWith(
      fontWeight: bold ? FontWeight.w700 : style.fontWeight,
      fontStyle: italic ? FontStyle.italic : style.fontStyle,
      decoration: strike ? TextDecoration.lineThrough : style.decoration,
    ),
    accent: accent,
    codeBackground: codeBackground,
    depth: depth + 1,
  );
}
