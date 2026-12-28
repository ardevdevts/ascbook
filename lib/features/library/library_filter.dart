import '../metadata/metadata_rules.dart';
import 'book_record.dart';

/// Sort orders for the library view (FR-LIB-02).
enum LibrarySort {
  recent,
  added,
  title,
  author,
  series,
  progress,
  published,
  size,
}

LibrarySort librarySortFromName(String name) => switch (name) {
  'recent' => LibrarySort.recent,
  'title' => LibrarySort.title,
  'author' => LibrarySort.author,
  'series' => LibrarySort.series,
  'progress' => LibrarySort.progress,
  'published' => LibrarySort.published,
  'size' => LibrarySort.size,
  _ => LibrarySort.added,
};

/// Search query and filters for the library view (FR-LIB-03, FR-LIB-04).
class LibraryFilter {
  const LibraryFilter({
    this.query = '',
    this.status,
    this.format,
    this.collectionId,
    this.tag,
    this.author,
    this.series,
  });

  final String query;
  final String? status;
  final BookFormat? format;
  final String? collectionId;
  final String? tag;
  final String? author;
  final String? series;

  bool get isActive => activeCount > 0;

  int get activeCount => [
    query.trim().isNotEmpty,
    status != null,
    format != null,
    collectionId != null,
    tag != null,
    author != null,
    series != null,
  ].where((value) => value).length;

  LibraryFilter copyWith({
    String? query,
    String? status,
    BookFormat? format,
    String? collectionId,
    String? tag,
    String? author,
    String? series,
    bool clearStatus = false,
    bool clearFormat = false,
    bool clearCollection = false,
    bool clearTag = false,
    bool clearAuthor = false,
    bool clearSeries = false,
  }) => LibraryFilter(
    query: query ?? this.query,
    status: clearStatus ? null : status ?? this.status,
    format: clearFormat ? null : format ?? this.format,
    collectionId: clearCollection ? null : collectionId ?? this.collectionId,
    tag: clearTag ? null : tag ?? this.tag,
    author: clearAuthor ? null : author ?? this.author,
    series: clearSeries ? null : series ?? this.series,
  );
}

/// Keeps books that match the query and every active filter.
///
/// Filters combine. Search matches title, subtitle, authors, series, tags,
/// and ISBN, ignoring case.
List<BookRecord> applyLibraryFilter(
  List<BookRecord> books,
  LibraryFilter filter, {
  Map<String, String>? bookHaystacks,
}) {
  final query = filter.query.trim().toLowerCase();
  return books.where((book) {
    if (filter.status != null && book.status != filter.status) return false;
    if (filter.format != null && book.format != filter.format) return false;
    if (filter.collectionId != null &&
        !book.collectionIds.contains(filter.collectionId)) {
      return false;
    }
    if (filter.tag != null &&
        !book.tags.any(
          (tag) => tag.toLowerCase() == filter.tag!.toLowerCase(),
        )) {
      return false;
    }
    if (filter.author != null &&
        !book.authors.any(
          (author) => author.toLowerCase() == filter.author!.toLowerCase(),
        )) {
      return false;
    }
    if (filter.series != null &&
        (book.seriesName?.toLowerCase() ?? '') !=
            filter.series!.toLowerCase()) {
      return false;
    }
    if (query.isNotEmpty) {
      final haystack = bookHaystacks?[book.id] ?? bookSearchHaystack(book);
      if (!haystack.contains(query)) return false;
    }
    return true;
  }).toList();
}

/// Lowercase searchable text for one book, precomputed once per book id.
String bookSearchHaystack(BookRecord book) => [
  book.title,
  book.subtitle ?? '',
  ...book.authors,
  book.seriesName ?? '',
  ...book.tags,
  book.isbn ?? '',
].join(' ').toLowerCase();

/// Returns a sorted copy of [books].
List<BookRecord> sortLibraryBooks(List<BookRecord> books, LibrarySort sort) {
  final list = List.of(books);
  String titleKey(BookRecord book) =>
      sortTitle(book.title, language: book.language ?? 'en').toLowerCase();

  int byTitle(BookRecord a, BookRecord b) => titleKey(a).compareTo(titleKey(b));

  list.sort((a, b) {
    switch (sort) {
      case LibrarySort.recent:
        final aDate = a.lastOpenedAt;
        final bDate = b.lastOpenedAt;
        if (aDate == null && bDate == null) return byTitle(a, b);
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        final result = bDate.compareTo(aDate);
        return result != 0 ? result : byTitle(a, b);
      case LibrarySort.added:
        final result = b.addedAt.compareTo(a.addedAt);
        return result != 0 ? result : byTitle(a, b);
      case LibrarySort.title:
        return byTitle(a, b);
      case LibrarySort.author:
        final aAuthor = a.authors.isEmpty
            ? '\u{10FFFF}'
            : a.authors.first.toLowerCase();
        final bAuthor = b.authors.isEmpty
            ? '\u{10FFFF}'
            : b.authors.first.toLowerCase();
        final result = aAuthor.compareTo(bAuthor);
        return result != 0 ? result : byTitle(a, b);
      case LibrarySort.series:
        final aSeries = a.seriesName?.toLowerCase();
        final bSeries = b.seriesName?.toLowerCase();
        if (aSeries == null && bSeries == null) return byTitle(a, b);
        if (aSeries == null) return 1;
        if (bSeries == null) return -1;
        final bySeries = aSeries.compareTo(bSeries);
        if (bySeries != 0) return bySeries;
        final byIndex = (a.seriesIndex ?? double.infinity).compareTo(
          b.seriesIndex ?? double.infinity,
        );
        return byIndex != 0 ? byIndex : byTitle(a, b);
      case LibrarySort.progress:
        final result = b.progress.compareTo(a.progress);
        return result != 0 ? result : byTitle(a, b);
      case LibrarySort.published:
        final aYear = a.publishedYear;
        final bYear = b.publishedYear;
        if (aYear == null && bYear == null) return byTitle(a, b);
        if (aYear == null) return 1;
        if (bYear == null) return -1;
        final result = bYear.compareTo(aYear);
        return result != 0 ? result : byTitle(a, b);
      case LibrarySort.size:
        final result = b.fileSizeBytes.compareTo(a.fileSizeBytes);
        return result != 0 ? result : byTitle(a, b);
    }
  });
  return list;
}
