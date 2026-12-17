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

  // Book detail and actions
  static const details = 'Details';
  static const editMetadata = 'Edit metadata';
  static const read = 'Read';
  static const addToCollection = 'Add to collection';
  static const deleteTitle = 'Delete book';
  static const deleteBody =
      'Choose what happens to the file and the reading history.';
  static const deleteFileOption = 'Delete the book file from the library folder';
  static const discardStatsOption = 'Discard reading history and stats';
  static const delete = 'Delete';
  static const undo = 'Undo';
  static const deleted = 'Book deleted.';
  static const restoreFailed = 'Could not restore the book.';
  static const metadataSection = 'Metadata';
  static const fileSection = 'File';
  static const readingSection = 'Reading';
  static const collectionsSection = 'Collections';
  static const noCollections = 'No collections yet.';
  static const newCollection = 'New collection';
  static const create = 'Create';
  static const progressLabel = 'Progress';
  static const statusLabel = 'Status';
  static const lastReadLabel = 'Last read';
  static const startedLabel = 'Started';
  static const finishedLabel = 'Finished';
  static const never = 'Never';
  static const statusUnread = 'Unread';
  static const statusReading = 'Reading';
  static const statusFinished = 'Finished';
  static const statusAbandoned = 'Abandoned';
  static const filePathLabel = 'File name';
  static const fileSizeLabel = 'Size';
  static const addedLabel = 'Added';
  static const pagesLabel = 'Pages';
  static const wordsLabel = 'Words';
  static const timeReadLabel = 'Time read';
  static const sessionsLabel = 'Sessions';
  static const identifiersLabel = 'Identifiers';
  static const subjectsLabel = 'Subjects';
  static const invalidIdentifier = 'Invalid check digit';
  static const notAvailable = '—';

  // Provenance
  static const sourceFile = 'From file';
  static const sourceDerived = 'Inferred';
  static const sourceReader = 'Set by you';
  static const sourceService = 'From service';
  static const lockField = 'Lock this field';
  static const unlockField = 'Unlock';
  static const unlockAll = 'Unlock all fields';
  static const locked = 'Locked';

  // Metadata editor
  static const titleLabel = 'Title';
  static const subtitleLabel = 'Subtitle';
  static const authorsLabel = 'Authors';
  static const addAuthor = 'Add author';
  static const roleLabel = 'Role';
  static const seriesLabel = 'Series';
  static const seriesIndexLabel = 'Series index';
  static const seriesTotalLabel = 'Series total';
  static const publisherLabel = 'Publisher';
  static const publishDateLabel = 'Publication date';
  static const publishDateHint = 'YYYY, YYYY-MM, or YYYY-MM-DD';
  static const languageLabel = 'Language';
  static const unspecifiedLanguage = 'Unspecified';
  static const formatLabel = 'Format';
  static const newTagLabel = 'New tag';
  static const languageHint = 'For example en, de, or en-US';
  static const descriptionLabel = 'Description';
  static const tagsLabel = 'Tags';
  static const tagHint = 'Type a tag and press Enter';
  static const addTag = 'Add';
  static const save = 'Save';
  static const savedMessage = 'Metadata saved.';
  static const saveFailed = 'Could not save the metadata.';
  static const titleRequired = 'Enter a title.';
  static const invalidSeriesIndex = 'Enter a number, such as 3 or 3.5.';
  static const invalidSeriesTotal = 'Enter a whole number.';
  static const invalidDate = 'Enter a date as YYYY, YYYY-MM, or YYYY-MM-DD.';
  static const bookNotFound = 'This book is no longer in the library.';
  static const authorNameLabel = 'Author name';

  // Manage authors and tags
  static const manageAuthors = 'Manage authors';
  static const manageTags = 'Manage tags';
  static const authorsDialogTitle = 'Authors';
  static const tagsDialogTitle = 'Tags';
  static const noAuthors = 'No authors yet.';
  static const noTags = 'No tags yet.';
  static const rename = 'Rename';
  static const merge = 'Merge';
  static const deleteTag = 'Delete tag';
  static const mergeInto = 'Merge into';
  static const renameAuthorTitle = 'Rename author';
  static const renameTagTitle = 'Rename tag';
  static const mergeAuthorTitle = 'Merge author';
  static const mergeTagTitle = 'Merge tag';
  static const mergeBody = 'All books from the selected entry move to the target.';
  static const deleteTagBody =
      'The tag is removed from every book. Books are not deleted.';
  static const nameLabel = 'Name';

  static String booksAdded(int count) =>
      'Added $count book${count == 1 ? '' : 's'}.';

  static String pdfPageOf(int page, int total) => 'Page $page of $total';

  static String bookCount(int count) => '$count book${count == 1 ? '' : 's'}';

  static String sourceLabel(String? source) => switch (source) {
    'file' => sourceFile,
    'derived' => sourceDerived,
    'reader' => sourceReader,
    'service' => sourceService,
    _ => '',
  };

  static String creatorRoleLabel(String role) => switch (role) {
    'author' => 'Author',
    'editor' => 'Editor',
    'translator' => 'Translator',
    'illustrator' => 'Illustrator',
    'contributor' => 'Contributor',
    _ => role,
  };

  static String statusLabelFor(String status) => switch (status) {
    'reading' => statusReading,
    'finished' => statusFinished,
    'abandoned' => statusAbandoned,
    _ => statusUnread,
  };
}
