/// User-visible strings for AscBook.
///
/// English only for now (see OQ-10 in docs/08). These constants are the single
/// place to swap for `gen_l10n` ARB-backed localizations later; do not scatter
/// literals through widgets.
abstract final class AppStrings {
  static const appTitle = 'AscBook';
  static const libraryTitle = 'Library';
  static const addBooks = 'Add books';
  static const addBooksTooltip = 'Add books';
  static const emptyLibraryTitle = 'No books yet';
  static const emptyLibraryBody =
      'Add an EPUB or PDF and it will show up here.';
  static const removeBook = 'Remove book';
  static const removeBookBody = 'Remove this book from your library?';
  static const cancel = 'Cancel';
  static const remove = 'Remove';
  static const importFailed = 'Could not import';
  static const duplicateBook = 'That book is already in your library.';
  static const unsupportedFile = 'Only EPUB and PDF files can be imported.';
  static const drmProtected =
      'This book is DRM-protected and cannot be opened.';
  static const passwordProtectedPdf =
      'This PDF is password-protected and cannot be imported.';
  static const readerLoading = 'Opening book…';
  static const readerFailed = 'Could not open this book.';
  static const close = 'Close';
  static const decreaseFont = 'Decrease text size';
  static const increaseFont = 'Increase text size';
  static const unknownAuthor = 'Unknown author';
  static const bookMenuTooltip = 'Book actions';

  static String booksAdded(int count) =>
      'Added $count book${count == 1 ? '' : 's'}.';

  static String pdfPageOf(int page, int total) => 'Page $page of $total';
}
