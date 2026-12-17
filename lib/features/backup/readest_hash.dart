import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Byte ranges read by KOReader's and Readest's partial-MD5 book hash.
///
/// The hash reads the first 1 KiB and then 1 KiB blocks at exponentially
/// growing offsets (every 3 powers of two), matching `readest`'s
/// `partialMD5Ranges`. Pairs are `(start, end)` byte offsets into the file.
List<(int, int)> readestPartialMd5Ranges(int fileSize) {
  const step = 1024;
  const size = 1024;
  final ranges = <(int, int)>[];
  for (var i = -1; i <= 10; i++) {
    // JS `1024 << (2 * -1)` evaluates to 0, so the first block starts at 0.
    final start = math.min(fileSize, i < 0 ? 0 : step << (2 * i));
    final end = math.min(start + size, fileSize);
    if (start >= fileSize) break;
    ranges.add((start, end));
  }
  return ranges;
}

/// Computes Readest's partial-MD5 hash of a book file.
///
/// Readest uses this 32-character lowercase hex digest as the book identity
/// (`Book.hash` and the `bookMd5` field in statistics).
Future<String> readestPartialMd5(File file) async {
  final length = await file.length();
  final builder = BytesBuilder(copy: false);
  final handle = await file.open();
  try {
    for (final (start, end) in readestPartialMd5Ranges(length)) {
      await handle.setPosition(start);
      builder.add(await handle.read(end - start));
    }
  } finally {
    await handle.close();
  }
  return md5Hex(builder.takeBytes());
}

/// Lowercase hex MD5 of [bytes].
String md5Hex(List<int> bytes) => md5.convert(bytes).toString();

/// Deterministic fallback identity when a book file is not available.
///
/// An existing 32-character hex fingerprint is reused; anything else is
/// hashed so the result is always a valid Readest-style md5.
String readestFallbackMd5(String fingerprint) {
  final clean = fingerprint.trim().toLowerCase();
  if (RegExp(r'^[0-9a-f]{32}$').hasMatch(clean)) return clean;
  return md5Hex(utf8.encode(clean));
}

/// Readest's metadata hash for a book, used as `metaHash` in backups.
String readestMetaHash({
  required String title,
  required List<String> authors,
  List<String> identifiers = const [],
}) {
  final source = '$title|${authors.join(',')}|${identifiers.join(',')}';
  return md5Hex(utf8.encode(source));
}
