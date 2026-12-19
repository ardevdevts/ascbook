import 'book_metadata.dart';

/// Extracts metadata and a cover from one book file.
///
/// Each supported format has one implementation. The importer picks the probe
/// by format and never reads format-specific data itself.
abstract interface class MetadataProbe {
  Future<ProbedBook> probe(String filePath, {String? password});
}
