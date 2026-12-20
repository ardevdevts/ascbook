/// Pure metadata normalization rules from docs/03-library-and-metadata.md.
library;

/// Removes control characters, collapses whitespace, and trims.
String? cleanText(String? value) {
  if (value == null) return null;
  final cleaned = value
      .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return cleaned.isEmpty ? null : cleaned;
}

/// Fallback title from a file name: no extension, `_` and `-` become spaces.
String fallbackTitle(String fileName) {
  var name = fileName;
  final slash = name.lastIndexOf(RegExp(r'[/\\]'));
  if (slash >= 0) name = name.substring(slash + 1);
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  final cleaned = name
      .replaceAll(RegExp(r'[_-]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  return cleaned.trim().isEmpty ? 'Untitled' : cleaned.trim();
}

const Map<String, List<String>> _articles = {
  'en': ['the', 'a', 'an'],
  'es': ['el', 'la', 'los', 'las', 'un', 'una', 'unos', 'unas'],
  'pt': ['o', 'a', 'os', 'as', 'um', 'uma'],
  'fr': ['le', 'la', 'les', 'un', 'une', 'des'],
  'de': ['der', 'die', 'das', 'ein', 'eine'],
};

/// Sort key for a title: strips a leading article in the book's language.
String sortTitle(String title, {String language = 'en'}) {
  final cleaned = cleanText(title) ?? '';
  final lang = language.split('-').first.toLowerCase();
  final articles = _articles[lang];
  if (articles == null) return cleaned;
  final match = RegExp(
    '^(${articles.join('|')})\\s+',
    caseSensitive: false,
  ).firstMatch(cleaned);
  if (match == null) return cleaned;
  final rest = cleaned.substring(match.end).trim();
  return rest.isEmpty ? cleaned : rest;
}

/// Generates `Last, First` from a display name; keeps an existing comma form.
String authorSortName(String name) {
  final cleaned = cleanText(name) ?? name;
  if (cleaned.contains(',')) return cleaned;
  final parts = cleaned.split(' ');
  if (parts.length < 2) return cleaned;
  final last = parts.removeLast();
  return '$last, ${parts.join(' ')}';
}

/// Splits a single author string into names. Never splits on `&` or commas.
List<String> splitAuthors(String? raw) {
  final value = cleanText(raw);
  if (value == null) return const [];
  return [
    for (final part in value.split(
      RegExp(r';|\n|\band\b', caseSensitive: false),
    ))
      if (cleanText(part) != null) cleanText(part)!,
  ];
}

/// Normalizes a BCP-47 tag. Unknown becomes `und`.
String normalizeLanguage(String? raw) {
  final value = raw?.trim().replaceAll('_', '-');
  if (value == null || value.isEmpty) return 'und';
  final parts = value.split('-').where((e) => e.isNotEmpty).toList();
  if (parts.isEmpty) return 'und';
  final out = <String>[parts.first.toLowerCase()];
  for (final part in parts.skip(1)) {
    out.add(
      part.length == 2 || part.length == 4
          ? part.toUpperCase()
          : part.toLowerCase(),
    );
  }
  return out.join('-');
}

/// Removes hyphens and spaces from an identifier and uppercases it.
String normalizeIdentifier(String value) =>
    value.replaceAll(RegExp(r'[\s-]+'), '').toUpperCase();

bool isValidIsbn13(String isbn) {
  final n = normalizeIdentifier(isbn);
  if (!RegExp(r'^\d{13}$').hasMatch(n)) return false;
  var sum = 0;
  for (var i = 0; i < 12; i++) {
    final d = int.parse(n[i]);
    sum += i.isEven ? d : d * 3;
  }
  final check = (10 - (sum % 10)) % 10;
  return check == int.parse(n[12]);
}

bool isValidIsbn10(String isbn) {
  final n = normalizeIdentifier(isbn);
  if (!RegExp(r'^\d{9}[\dX]$').hasMatch(n)) return false;
  var sum = 0;
  for (var i = 0; i < 10; i++) {
    final d = n[i] == 'X' ? 10 : int.parse(n[i]);
    sum += d * (10 - i);
  }
  return sum % 11 == 0;
}

/// Detects `isbn10`, `isbn13`, `doi`, or `uri` for an identifier.
String identifierScheme(String? rawScheme, String value) {
  final scheme = (rawScheme ?? '').toLowerCase();
  if (scheme.contains('isbn')) {
    return normalizeIdentifier(value).length == 13 ? 'isbn13' : 'isbn10';
  }
  if (scheme.contains('doi')) return 'doi';
  if (value.trim().toLowerCase().startsWith('urn:isbn:')) {
    return normalizeIdentifier(value).length == 13 ? 'isbn13' : 'isbn10';
  }
  if (value.contains('://')) return 'uri';
  final n = normalizeIdentifier(value);
  if (n.length == 13 && RegExp(r'^\d{13}$').hasMatch(n)) return 'isbn13';
  if (n.length == 10 && RegExp(r'^\d{9}[\dX]$').hasMatch(n)) return 'isbn10';
  return scheme.isEmpty ? 'other' : scheme;
}

class ParsedDate {
  const ParsedDate(this.text, this.precision);

  final String text;
  final String precision;
}

/// Parses a partial ISO date. Invalid or impossible dates return null.
ParsedDate? parseDateText(String? raw) {
  final value = raw?.trim();
  if (value == null || value.isEmpty) return null;
  final match = RegExp(r'^(\d{4})(?:-(\d{2})(?:-(\d{2}))?)?').firstMatch(value);
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  if (year < 1 || year > 9999) return null;
  final monthText = match.group(2);
  if (monthText == null) return ParsedDate('${match.group(1)}', 'year');
  final month = int.parse(monthText);
  if (month < 1 || month > 12) return null;
  final dayText = match.group(3);
  if (dayText == null) {
    return ParsedDate('${match.group(1)}-$monthText', 'month');
  }
  final day = int.parse(dayText);
  if (day < 1) return null;
  final probe = DateTime.utc(year, month, day);
  if (probe.year != year || probe.month != month || probe.day != day) {
    return null;
  }
  return ParsedDate('${match.group(1)}-$monthText-$dayText', 'day');
}
