/// User-visible strings for Mestiora.
///
/// English only for now (see the localization item in docs/09-roadmap.md).
/// These constants are the single
/// place to swap for `gen_l10n` ARB-backed localizations later; do not scatter
/// literals through widgets.
abstract final class AppStrings {
  static const appTitle = 'Mestiora';
  static const libraryTitle = 'Library';
  static const searchTab = 'Search';
  static const booksTab = 'Books';
  static const tagsTab = 'Tags';
  static const collectionsTab = 'Collections';
  static const seriesTab = 'Series';
  static const authorsTab = 'Authors';
  static const noSeries = 'No series yet.';
  static const about = 'About';
  static const aboutDescription =
      'App information, project links, and licenses.';
  static const aboutTagline =
      'A local-first library and reader for EPUB and PDF books.';
  static const aboutOverviewSection = 'Overview';
  static const aboutOverviewDescription =
      'Mestiora brings your books, reading progress, notes, collections, and reading statistics together in one app. Your library and reading history stay on your device.';
  static const aboutSourceCode = 'Source code';
  static const aboutStackSection = 'Built with';
  static const aboutStackFlutter = 'Flutter and Dart';
  static const aboutStackEpub = 'Galley for EPUB reading';
  static const aboutStackPdf = 'pdfrx and PDFium for PDF reading';
  static const aboutStackStorage = 'SQLite for local library data';
  static const aboutLicenseSection = 'Licenses';
  static const aboutProjectLicense =
      'Original Mestiora code is licensed under GPL-3.0-or-later. Third-party dependencies and vendored components remain under their own licenses.';
  static const aboutLicenseLink = 'GNU GPL v3 or later license';
  static const aboutThirdPartyLicenses = 'Third-party package licenses';
  static const aboutThirdPartyLicensesDescription =
      'Review license notices for Flutter and the packages used by this app.';
  static const aboutOpenLinkFailed = 'Could not open this link.';
  static const addBooks = 'Add books';
  static const addBooksTooltip = 'Add books';
  static const import = 'Import';
  static const ok = 'OK';
  static const pdfPasswordTitle = 'Password required';
  static const usingBookSettings = 'Using book settings';
  static const resetToGlobal = 'Reset to global';
  static const pdfPagedMode = 'Paged';
  static const pdfContinuousMode = 'Scroll';
  static const pdfTogglePaging = 'Switch page layout';
  static const pdfPasswordBody =
      'This PDF is password-protected. Enter its password to continue. The password is not saved.';
  static const pdfPasswordHint = 'Password';
  static const pdfPasswordIncorrect = 'Incorrect password. Try again.';
  static const importFolder = 'Import folder';
  static const importFolderEmpty = 'No supported files found in that folder.';
  static const importFolderTitle = 'Import folder';
  static String importFolderConfirm(int count) => count == 1
      ? 'Found 1 supported file. Import it?'
      : 'Found $count supported files. Import them all?';
  static const dropToImportTitle = 'Drop to import';
  static const dropToImportBody =
      'EPUB, PDF, and text files will be added to your library.';
  static const emptyLibraryTitle = 'No books yet';
  static const emptyLibraryBody =
      'Add an EPUB, PDF, or text file and it will show up here.';
  static const removeBook = 'Remove book';
  static const removeBookBody = 'Remove this book from your library?';
  static const cancel = 'Cancel';
  static const remove = 'Remove';
  static const importFailed = 'Could not import';
  static const duplicateBook = 'That book is already in your library.';
  static const unsupportedFile =
      'Only EPUB, PDF, and text files can be imported.';
  static const drmProtected =
      'This book is DRM-protected and cannot be opened.';
  static const passwordProtectedPdf =
      'This PDF is password-protected and cannot be imported.';
  static const readerLoading = 'Opening book…';
  static const loadingLibrary = 'Preparing your library…';
  static const readerFailed = 'Could not open this book.';
  static const readerLinkOpenFailed = 'Could not open this link.';
  static const textReaderOpenFailed = 'Could not open this document.';
  static const textReaderShowPreview = 'Show preview';
  static const textReaderShowSource = 'Show source';
  static const textReaderEdit = 'Edit';
  static const textReaderSaved = 'Changes saved.';
  static const textReaderSaveFailed = 'Could not save the file.';
  static const textReaderUnsavedTitle = 'Unsaved changes';
  static const textReaderUnsavedBody = 'Save your changes before leaving?';
  static const textReaderDiscard = 'Discard';
  static const textReaderEmptyHint = 'Empty file';
  static const externalOpenUnsupported = 'That file type cannot be opened.';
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
  static const deleteFileOption =
      'Delete the book file from the library folder';
  static const discardStatsOption = 'Discard reading history and stats';
  static const delete = 'Delete';
  static const undo = 'Undo';
  static const deleted = 'Book deleted.';
  static const restoreFailed = 'Could not restore the book.';
  static const metadataSection = 'Metadata';
  static const fileSection = 'File';
  static const readingSection = 'Reading';
  static const notStarted = 'Not started';
  static const pagesReadLabel = 'Pages read';
  static String importProgress(int done, int total) =>
      'Importing $done of $total…';
  static const collectionsSection = 'Collections';
  static const noCollections = 'No collections yet.';
  static const newCollection = 'New collection';
  static const manageCollections = 'Manage collections';
  static const changeStatus = 'Change status';
  static const addAuthorAction = 'Add author';
  static const searchAuthorsHint = 'Search authors';
  static const newAuthor = 'New author';
  static const addTagAction = 'Add tag';
  static const renameCollectionTitle = 'Rename collection';
  static const mergeCollectionTitle = 'Merge collection';
  static const detectCollections = 'Detect from files';
  static const detectingCollections = 'Detecting collections…';
  static const deleteCollection = 'Delete collection';
  static const deleteCollectionBody = 'Books stay in the library.';
  static String detectCollectionsDone(int books, int links) =>
      'Updated $books book${books == 1 ? '' : 's'} with $links collection link${links == 1 ? '' : 's'}.';
  static const detectCollectionsNone = 'No new collections found.';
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

  // Library view: search, filters, sort, grid and list
  static const searchLibraryHint = 'Search title, author, series, tag';
  static const clearSearch = 'Clear search';
  static const filters = 'Filters';
  static const filterAndSort = 'Filter & sort';
  static const filterTab = 'Filter';
  static const sortTab = 'Sort';
  static const displayTab = 'Display';
  static const clearFilters = 'Clear filters';
  static const allBooks = 'All books';
  static const tagsSection = 'Tags';
  static const authorsSection = 'Authors';
  static const clear = 'Clear';
  static const displaySection = 'Display';
  static const moreSection = 'More';
  static const filterSidebar = 'Filter sidebar';
  static const searchEmptyTitle = 'Search your library';
  static const searchEmptyBody = 'Find books by title, author, series, or tag.';
  static const searchNoResultsBody =
      'Try a different title, author, series, or tag.';
  static const sidebarNoResults = 'No matches';
  static const statusFilter = 'Status';
  static const formatFilter = 'Format';
  static const collectionFilter = 'Collection';
  static const tagFilter = 'Tag';
  static const authorFilter = 'Author';
  static const anyOption = 'Any';
  static const noneOption = 'None';
  static const gridView = 'Grid view';
  static const listView = 'List view';
  static const viewSize = 'Size';
  static const displayControls = 'Display';
  static const columnsLabel = 'Columns';
  static String gridColumnsLimit(int max) => max == 1
      ? 'Only 1 column fits this width.'
      : 'Up to $max columns fit this width.';
  static const coverOnlyLabel = 'Cover only';
  static const coverOnlyDescription = 'Show covers and reading progress only.';
  static const listSizeLabel = 'Row size';
  static const sortBy = 'Sort by';
  static const moreOptions = 'More options';
  static const statistics = 'Statistics';
  static const statsToday = 'Today';
  static const statsThisWeek = 'This week';
  static const statsThisMonth = 'This month';
  static const statsThisYear = 'This year';
  static const statsAllTime = 'All time';
  static const statsDay = 'Day';
  static const statsWeek = 'Week';
  static const statsMonth = 'Month';
  static const statsYear = 'Year';
  static const statsPreviousPeriod = 'Previous period';
  static const statsNextPeriod = 'Next period';
  static const statsBackToToday = 'Back to today';
  static const statsBackToThisWeek = 'Back to this week';
  static const statsBackToThisMonth = 'Back to this month';
  static const statsBackToThisYear = 'Back to this year';
  static const statsReadingTime = 'Reading time';
  static const statsSessions = 'Sessions';
  static const statsReadingDays = 'Reading days';
  static const statsBestDay = 'Best day';
  static const statsLastSevenDays = 'Last 7 days';
  static const statsMostReadBooks = 'Most-read books';
  static const statsEmptyTitle = 'No reading activity in this period';
  static const statsEmptyBody =
      'Choose another period or keep reading to build your history.';
  static const statsHoursShort = 'h';
  static const statsMinutesShort = 'm';
  static const deleteAllDataSection = 'Delete all data';
  static const deleteAllDataDescription =
      'Erase all books, files, reading data, and settings on this device.';
  static const deleteAllData = 'Delete all data';
  static const deleteAllDataTitle = 'Delete all data?';
  static const deleteAllDataIntro = 'This removes:';
  static String deleteAllBooksLine(int count) => count == 1
      ? '1 book and its copied file'
      : '$count books and their copied files';
  static String deleteAllSessionsLine(int count) => count == 1
      ? '1 reading session and its statistics'
      : '$count reading sessions and their statistics';
  static String deleteAllNotesLine(int count) =>
      count == 1 ? '1 note or bookmark' : '$count notes and bookmarks';
  static const deleteAllOtherLine =
      'Collections, tags, reading positions, dictionaries, and settings';
  static const deleteAllCannotUndo = 'This cannot be undone.';
  static const deleteAllDone = 'All app data was deleted.';
  static const deleteAllFailed = 'Could not delete all app data.';
  static const libraryStorageSection = 'Library storage';
  static const libraryStorageDescription =
      'Where your books and reading data are stored on this device.';
  static const libraryLocationLabel = 'Location';
  static const libraryUsedSpaceLabel = 'Used space';
  static const libraryMobileStorageNote = 'Managed by the app.';
  static const changeLocation = 'Change location';
  static const chooseFolder = 'Choose folder';
  static const keepDefault = 'Keep default';
  static const move = 'Move';
  static const useEmptyLibrary = 'Use empty';
  static const libraryLocationTitle = 'Library location';
  static const firstRunLocationBody =
      'Books and reading data will be stored in this folder. You can keep it or choose another folder.';
  static const moveLibraryTitle = 'Move library data?';
  static const moveLibraryBody =
      'Copy existing books and reading data to the new location, or start with an empty library there.';
  static const libraryLocationChanged = 'Library location changed.';
  static const libraryLocationFailed = 'Could not change the library location.';
  static const statsBreakdownTitle = 'Breakdown';
  static const statsByAuthor = 'Authors';
  static const statsBySeries = 'Series';
  static const statsByTag = 'Tags';
  static const statsByCollection = 'Collections';
  static const statsByFormat = 'Format';
  static const statsNoSeriesGroup = 'No series';
  static const statsUntaggedGroup = 'Untagged';
  static const statsNoCollectionGroup = 'No collection';
  static const statsUnknownAuthorGroup = 'Unknown author';
  static const statsBreakdownEmpty =
      'No reading activity to group for this period.';
  static String statsBooksFinishedShort(int count) =>
      count == 1 ? '1 book finished' : '$count books finished';
  static String statsPaceRefPages(int value) => '$value pages/hour';
  static const statsPace = 'Pace';
  static const statsTimeLeft = 'Time left';
  static String statsPaceWordsPerHour(int value) => '$value words/hour';
  static String statsPacePagesPerHour(int value) => '$value pages/hour';
  static const statsPaceFallback =
      'Using the default pace until there is enough data.';
  static const statsPaceMeasured = 'Based on your last 30 days of reading.';
  static const statsLessThanMinute = '<1 min';

  static const statsAverageSession = 'Average session';
  static const statsBooksFinished = 'Books finished';
  static const statsGoalDays = 'Goal days';
  static const statsCurrentStreak = 'Current streak';
  static const statsLongestStreak = 'Longest streak';
  static const statsStreakRule =
      'A day counts when you read for at least 1 minute.';
  static const statsDailyGoal = 'Today\'s goal';
  static const statsGoalMet = 'Goal met';
  static const statsGoalNotMet = 'Not met yet';
  static String statsGoalRemaining(String duration) => '$duration left';
  static String statsGoalMinutes(int minutes) => '$minutes min';
  static String statsStreakDays(int days) => days == 1 ? '1 day' : '$days days';
  static const statsCalendarTitle = 'Reading calendar';
  static const statsCalendarHint = 'Select a day to see its summary.';
  static const statsCalendarHintWeek = 'Select a week to see its summary.';
  static const statsCalendarHintMonth = 'Select a month to see its summary.';
  static const statsCalendarHintYear = 'Select a year to see its summary.';
  static const statsCalendarBefore = 'Before tracking';
  static const statsCalendarNone = 'No reading';
  static const statsCalendarLess = 'Less';
  static const statsCalendarMore = 'More';
  static const statsNoSessions = 'No sessions on this day.';
  static const statsEmptyDayTitle = 'No reading on this day';
  static const statsEmptyDayBody = 'Pick another day to see its summary.';
  static const statsDayGoalMet = 'Goal met that day';
  static const statsDayGoalNotMet = 'Goal not met that day';
  static String statsDaySummary(String duration, String status) =>
      '$duration · $status';
  static const statsTodayLabel = 'Today';

  static const dailyGoalSection = 'Daily goal';
  static const dailyGoalDescription =
      'Choose a daily reading target. Changing it applies from today; past days keep their goal.';
  static const dailyGoalLabel = 'Minutes per day';
  static String dailyGoalValue(int minutes) => '$minutes min';

  static String statsDayActivity(String day, String duration) =>
      '$day: $duration';
  static const sortRecent = 'Recently read';
  static const sortAdded = 'Recently added';
  static const sortTitle = 'Title';
  static const sortAuthor = 'Author';
  static const sortSeries = 'Series';
  static const sortProgress = 'Progress';
  static const sortPublished = 'Publication date';
  static const sortSize = 'File size';
  static const noResultsTitle = 'No books match';
  static const noResultsBody = 'Try another search or clear the filters.';
  static const apply = 'Apply';
  static const clearAll = 'Clear all';

  static String showingBooks(int shown, int total) =>
      'Showing $shown of $total books.';

  // Settings and themes
  static const settings = 'Settings';
  static const settingsDescription =
      'Configure the app, reader, library, and backup options.';
  static const searchSettingsHint = 'Search settings';
  static const settingsNoResults = 'No settings match your search.';
  static const settingsAppearanceSection = 'Appearance';
  static const settingsReadingSection = 'Reader';
  static const settingsLibrarySection = 'Library';
  static const settingsBackupSyncSection = 'Backup & sync';
  static const settingsSystemSection = 'System';
  static const appThemeSection = 'App theme';
  static const appThemeDescription =
      'Choose light, dark, or match the system for the app. The reader has its own mode.';
  static const themeLight = 'Light';
  static const themeDark = 'Dark';
  static const themeSystem = 'System';
  static const readingSettingsSection = 'Reading';
  static const readingSettingsDescription =
      'Control orientation, screen wake, dimming, and reader chrome.';
  static const readingOrientationLabel = 'Orientation';
  static const readingOrientationSystem = 'Auto';
  static const readingOrientationPortrait = 'Portrait';
  static const readingOrientationLandscape = 'Landscape';
  static const readingKeepAwakeLabel = 'Keep screen awake';
  static const readingKeepAwakeDescription =
      'Prevents sleep while a book is open.';
  static const readingAutoHideLabel = 'Auto-hide controls';
  static const readingAutoHideDescription =
      'Hide reader controls after a short delay.';
  static const readingAutoHideNever = 'Never';
  static const readingDimLabel = 'Dim page';
  static const readingDimDescription =
      'Lowers page brightness while reading without changing book colors.';
  static String readingAutoHideSeconds(int seconds) => '${seconds}s';
  static String readingDimPercent(int percent) => '$percent%';
  static const readerGesturesSection = 'Reader gestures';
  static const readerGesturesDescription =
      'Customize tap zones, page swipes, and edge controls for every reader.';
  static const readerGesturesEnableLabel = 'Enable gestures';
  static const readerGesturesEnableDescription =
      'Use the standard reader controls when off.';
  static const readerGesturesTapZones = 'Tap zones';
  static const readerGesturesSwipes = 'Page swipes';
  static const readerGesturesEdges = 'Edge swipes';
  static const readerGesturesEdgesDescription =
      'Slide up or down along the left or right edge of the page. Slide up to increase and down to decrease.';
  static const readerGesturesTapLeft = 'Tap left zone';
  static const readerGesturesTapCenter = 'Tap center';
  static const readerGesturesTapRight = 'Tap right zone';
  static const readerGesturesSwipeLeft = 'Swipe left';
  static const readerGesturesSwipeRight = 'Swipe right';
  static const readerGesturesLeftEdge = 'Left edge';
  static const readerGesturesRightEdge = 'Right edge';
  static const readerGesturesReset = 'Reset gestures';
  static const gestureActionNone = 'Nothing';
  static const gestureActionPreviousPage = 'Previous page';
  static const gestureActionNextPage = 'Next page';
  static const gestureActionToggleChrome = 'Show or hide controls';
  static const gestureActionBrightness = 'Brightness';
  static const gestureActionVolume = 'Volume';
  static const gestureActionBookmark = 'Bookmark this page';
  static const gestureActionContents = 'Contents';
  static const gestureActionSearch = 'Search in book';
  static const gestureActionReadAloud = 'Read aloud';
  static const gestureActionQuickActions = 'Quick actions';
  static const readerBrightnessLabel = 'Brightness';
  static const readerVolumeLabel = 'Volume';
  static const readerQuickActionsTitle = 'Quick actions';
  static const readerQuickActionsDescription =
      'Adjust the page and take common actions without leaving the book.';
  static const readerQuickActionsActions = 'Actions';
  static const readerActionUnavailable = 'Not available for this book.';
  static const readerThemesSection = 'Reader themes';
  static const readerThemesDescription =
      'Choose light, dark, or system for reading, then pick a theme. Each theme has a light and a dark variant.';
  static const readerModeLabel = 'Reader mode';
  static const readerModeDescription =
      'Controls light and dark while reading, separately from the app theme.';
  static const newReaderTheme = 'New reader theme';
  static const readerThemeName = 'Theme name';
  static const lightVariant = 'Light variant';
  static const darkVariant = 'Dark variant';
  static const backgroundLabel = 'Background';
  static const textColorLabel = 'Text color';
  static const hexColorLabel = 'Hex color';
  static const previewLabel = 'Preview';
  static const sampleText = 'The quick brown fox jumps over the lazy dog.';
  static const lowContrastWarning =
      'Low contrast. The text may be hard to read.';
  static const invalidColor = 'Use a hex color like #1A1A1A.';
  static const deleteTheme = 'Delete theme';
  static const themeNameRequired = 'Enter a name.';
  static const editReaderTheme = 'Edit reader theme';
  static const themeSelected = 'Selected';
  static const dynamicThemeNote = 'Uses the reader mode colors.';
  static const lastThemeError = 'Keep at least one reader theme.';

  static const debugSection = 'Debug';
  static const debugSectionDescription =
      'Inspect live resource usage and performance counters.';
  static const debugScreenTitle = 'Debug and performance';
  static const debugDescription =
      'Resource usage and performance counters for the running app, updated every second.';
  static const debugMemoryLabel = 'Memory';
  static String debugPeakMemory(String value) => 'Peak: $value';
  static const debugCpuLabel = 'CPU';
  static const debugCpuDescription =
      'Share of total processor time used by the app.';
  static const debugUptimeLabel = 'Uptime';
  static const debugUptimeDescription = 'How long the app has been running.';
  static const debugFrameRateLabel = 'Frame rate';
  static const debugFrameRateWaiting = 'Waiting for rendered frames.';
  static String debugFrameTimes(String average, String slowest) =>
      'Average $average ms per frame, slowest $slowest ms.';
  static const debugJankLabel = 'Slow frames';
  static const debugJankDescription =
      'Frames slower than one frame at 60 fps (~16.7 ms).';
  static const debugResetButton = 'Reset counters';

  static const dictionarySettingsSection = 'Dictionaries';
  static const dictionarySettingsDescription =
      'Import a StarDict ZIP or download an open dictionary from the catalog. Installed dictionaries are not included in library backups.';
  static const dictionaryManage = 'Manage dictionaries';
  static const dictionaryManageTitle = 'Dictionaries';
  static const dictionaryAdd = 'Import dictionary ZIP';
  static const dictionaryNoInstalled = 'No dictionaries installed.';
  static const dictionaryImportInProgress = 'Importing dictionary…';
  static const dictionarySelected = 'Default dictionary';
  static const dictionaryRemove = 'Remove dictionary';
  static String dictionaryRemoveConfirm(String name) =>
      'Remove $name from this device?';
  static String dictionaryWordCount(int count) => '$count entries';
  static String dictionaryLanguage(String language) => 'Language: $language';
  static String dictionaryCatalogAttribution(
    String provider,
    String id,
    String version,
  ) => '$provider · $id · $version';
  static String dictionaryImportFailed(String reason) =>
      'Could not import dictionary: $reason';
  static const dictionaryPackageInvalid =
      'This file is not a valid, supported dictionary package.';
  static const dictionaryPackageIncomplete =
      'The ZIP must contain exactly one complete StarDict dictionary.';
  static const dictionaryPackageTooLarge =
      'The expanded dictionary package exceeds the 1 GiB limit.';
  static const dictionaryCatalogInvalid =
      'The installed dictionary list could not be read.';
  static const dictionaryLookupTitle = 'Dictionary';
  static const dictionaryQueryHint = 'Search a word or phrase';
  static const dictionarySearchAction = 'Look up';
  static const dictionaryNoMatches = 'No matching entries.';
  static const dictionaryChoose = 'Choose a dictionary';
  static const dictionaryLookupFailed = 'Could not read this dictionary.';
  static const dictionaryBrowseCatalog = 'Browse dictionary catalog';
  static const dictionaryCatalogTitle = 'Dictionary catalog';
  static const dictionaryCatalogDescription =
      'Search and download open StarDict dictionaries for offline use.';
  static const dictionaryCatalogFreeDict = 'FreeDict';
  static const dictionaryCatalogReaderDict = 'reader.dict';
  static const dictionaryCatalogSearchHint =
      'Search languages or language codes';
  static const dictionaryCatalogSearchPrompt =
      'Search a language or code, such as English, en-en, or eng-deu.';
  static const dictionaryCatalogNoResults = 'No matching dictionaries.';
  static const dictionaryCatalogLoading = 'Loading dictionary catalogs…';
  static const dictionaryDownload = 'Download';
  static const dictionaryInstallInProgress = 'Installing dictionary…';
  static const dictionaryDownloadCancelled = 'Download cancelled.';
  static const dictionaryReviewLicense = 'Review dictionary license';
  static String dictionaryLicenseNotice(String provider, String name) =>
      '$name is provided by $provider.';
  static String dictionaryLicenseName(String license) => 'License: $license';
  static const dictionaryLicenseSource = 'Dictionary source:';
  static const dictionaryFreeDictLicenseGuidance =
      'FreeDict dictionaries have separate license terms. Review its guidance and the source information before use:';
  static const dictionaryReaderDictLicenseGuidance =
      'Review the license and attribution details included with this dictionary before reuse:';
  static const dictionaryLicenseVaries = 'Varies by dictionary';
  static const dictionaryLicenseCcBySa4 = 'CC BY-SA 4.0';
  static const dictionaryEnglishDescription =
      'English definitions; includes inflected word forms.';
  static const dictionaryEnglishAttribution =
      'Credits Princeton WordNet and English Wiktionary. The download includes LICENSE and ATTRIBUTION files.';
  static const dictionaryCatalogVersionLabel = 'Version';
  static String dictionaryCatalogVersion(String version) =>
      '$dictionaryCatalogVersionLabel $version';
  static String dictionaryDownloadSize(String size) => '$size download';
  static String dictionaryCatalogSource(String source) => 'Source: $source';
  static String dictionaryCatalogReleaseDate(String date) => 'Updated $date';
  static String dictionarySizeKilobytes(int size) => '$size KB';
  static String dictionarySizeMegabytes(String size) => '$size MB';
  static String dictionaryDownloaded(String name) => '$name installed.';
  static String dictionaryCatalogLoadFailed(String reason) =>
      'Could not load dictionary catalogs: $reason';
  static String dictionaryCatalogPartialWarning(String reason) =>
      'Some catalogs are unavailable: $reason';
  static String dictionaryDownloadFailed(String reason) =>
      'Could not install dictionary: $reason';
  static String dictionaryDownloadProgress(int percent) =>
      'Downloading dictionary: $percent%';
  static String dictionaryCatalogHttpError(String source, int status) =>
      '$source catalog returned HTTP $status.';
  static const dictionaryCatalogTooLarge =
      'FreeDict catalog is larger than expected.';
  static const dictionaryCatalogBadFormat =
      'FreeDict catalog has an unsupported format.';
  static const dictionaryCatalogNoDownloads =
      'FreeDict catalog has no supported StarDict downloads.';
  static String dictionaryDownloadHttpError(String provider, int status) =>
      '$provider download returned HTTP $status.';
  static const dictionaryDownloadRedirectLimit =
      'Dictionary download redirected too many times.';
  static const dictionaryDownloadSizeMismatch =
      'Dictionary download size does not match the catalog.';
  static const dictionaryDownloadExceededSize =
      'Dictionary download exceeded its advertised size.';
  static const dictionaryDownloadIncomplete =
      'Dictionary download was incomplete.';
  static const dictionaryDownloadChecksumFailed =
      'Dictionary download failed its checksum check.';
  static const dictionaryCatalogEntryInvalid =
      'Dictionary catalog entry failed validation.';
  static const retry = 'Retry';
  static String? dictionaryLanguageName(String code) => const {
    'afr': 'Afrikaans',
    'ara': 'Arabic',
    'bul': 'Bulgarian',
    'cat': 'Catalan',
    'ces': 'Czech',
    'chi': 'Chinese',
    'cmn': 'Mandarin Chinese',
    'deu': 'German',
    'dan': 'Danish',
    'ell': 'Greek',
    'eng': 'English',
    'en': 'English',
    'epo': 'Esperanto',
    'est': 'Estonian',
    'eus': 'Basque',
    'fin': 'Finnish',
    'fra': 'French',
    'gle': 'Irish',
    'glg': 'Galician',
    'gla': 'Scottish Gaelic',
    'heb': 'Hebrew',
    'hin': 'Hindi',
    'hrv': 'Croatian',
    'hun': 'Hungarian',
    'ind': 'Indonesian',
    'isl': 'Icelandic',
    'ita': 'Italian',
    'jpn': 'Japanese',
    'kaz': 'Kazakh',
    'kor': 'Korean',
    'kur': 'Kurdish',
    'lat': 'Latin',
    'lit': 'Lithuanian',
    'mkd': 'Macedonian',
    'mlg': 'Malagasy',
    'nld': 'Dutch',
    'nor': 'Norwegian',
    'nno': 'Norwegian Nynorsk',
    'nob': 'Norwegian Bokmål',
    'oci': 'Occitan',
    'pol': 'Polish',
    'por': 'Portuguese',
    'ron': 'Romanian',
    'rom': 'Romany',
    'rus': 'Russian',
    'san': 'Sanskrit',
    'slk': 'Slovak',
    'slv': 'Slovenian',
    'spa': 'Spanish',
    'sqi': 'Albanian',
    'srp': 'Serbian',
    'swe': 'Swedish',
    'swh': 'Swahili',
    'tur': 'Turkish',
    'ukr': 'Ukrainian',
    'wel': 'Welsh',
    'cym': 'Welsh',
    'zho': 'Chinese',
  }[code];

  // Backup and restore (FR-DAT-02)
  static const backupSection = 'Backup and restore';
  static const backupDescription =
      'Save books, reading positions, statistics, and settings in one archive, or restore an archive.';
  static const createBackup = 'Back up library';
  static const backupOptionsBody =
      'The archive holds metadata, reading positions, bookmarks, statistics, and settings. It uses the same layout as a Readest backup.';
  static const includeBookFiles = 'Include book files';
  static const restoreBackup = 'Restore backup';
  static const restoreModeLabel = 'Restore mode';
  static const restoreModeMerge = 'Merge';
  static const restoreModeReplace = 'Replace';
  static const restoreMergeHint =
      'Keep the books on this device and add or update from the archive.';
  static const restoreReplaceHint =
      'Erase this library first, then restore the archive.';
  static const restoreIncludesSettings = 'Settings';
  static const restoreIncludesFiles = 'Book files';
  static const backupPreparing = 'Preparing backup…';
  static const restorePreparing = 'Preparing restore…';
  static String backupProgress(int completed, int total) =>
      'Writing archive files: $completed of $total';
  static String restoreProgress(int completed, int total) =>
      'Restoring books: $completed of $total';
  static String progressCurrentItem(String item) => 'Current: $item';
  static const readestBackupNote = 'Readest backup';
  static const mestioraBackupNote = 'Mestiora backup';

  static String backupCreated(int books, String path) =>
      'Backed up $books book${books == 1 ? '' : 's'} to $path';

  static String backupFailed(String reason) =>
      'Could not create the backup: $reason';

  static String restorePreview(int books, int events) =>
      'The archive has $books book${books == 1 ? '' : 's'} and '
      '$events reading event${events == 1 ? '' : 's'}.';

  static String restoreDone(int added, int updated, int events) =>
      'Restore finished: $added added, $updated updated, '
      '$events reading events.';

  static String restoreError(String reason) =>
      'Could not restore the backup: $reason';

  // Google Drive sync
  static const googleDriveSection = 'Google Drive sync';
  static const googleDriveDescription =
      'Sync only the books you choose through a folder in your own Google Drive. No AscBook server is needed.';
  static const googleDriveSetupHelp =
      'Google Drive sync uses the Desktop app OAuth client set when this app was built. The app only touches files it creates.';
  static const googleDriveBuildMissingClientId =
      'This build has no Google Drive client ID. Build the app with GOOGLE_DRIVE_CLIENT_ID to turn on sync.';
  static const googleDriveConnect = 'Connect Google Drive';
  static const googleDriveDisconnect = 'Disconnect';
  static const googleDriveConnected = 'Google Drive connected';
  static String googleDriveConnectedAs(String account) =>
      'Connected as $account';
  static const googleDriveOpeningBrowser =
      'Opening Google sign-in in your browser…';
  static const googleDriveConnecting = 'Connecting…';
  static String googleDriveConnectDone(String account) =>
      'Google Drive connected as $account.';
  static String googleDriveConnectFailed(String reason) =>
      'Could not connect Google Drive: $reason';
  static const googleDriveDisconnected = 'Google Drive disconnected.';
  static const googleDriveSyncNow = 'Sync now';
  static const googleDriveSyncing = 'Syncing…';
  static const googleDriveManage = 'Manage sync';
  static const googleDriveNotConnected = 'Not connected';
  static const googleDriveSyncBook = 'Google Drive sync';
  static const googleDriveSyncBookOn = 'Synced';
  static const googleDriveSyncBookOff = 'Not synced';
  static const googleDriveSyncBookActionOn = 'Sync with Google Drive';
  static const googleDriveSyncBookActionOff = 'Stop syncing this book';
  static const googleDriveSyncBookSyncing = 'Syncing…';
  static const googleDriveSyncBookWaiting = 'Waiting to sync';
  static const googleDriveSyncBookFailed = 'Sync failed';
  static const googleDriveSyncBookNotConnected = 'Connect Google Drive to sync';
  static const googleDriveSyncBookAdded =
      'This book now syncs with Google Drive.';
  static const googleDriveSyncBookAddedNotConnected =
      'This book is selected. Connect Google Drive to sync it.';
  static const googleDriveSyncBookRemoved =
      'This book no longer syncs with Google Drive.';
  static const googleDriveSyncBookPrepareFailed =
      'Could not prepare this book for sync.';
  static String googleDriveBookLastSync(String time) =>
      'Book last synced $time';
  static String googleDriveSyncSelectedCount(int count) =>
      '$count book${count == 1 ? '' : 's'} selected for sync';
  static const googleDriveNoBooksSelected =
      'Select books to sync from the book menu or book details.';
  static const googleDriveSelectBooksHint =
      'Use the book menu or book details to choose which books sync. Selected books sync automatically when they change. Reading progress and statistics are checked every minute and sync only when they changed.';
  static const googleDriveNeverSynced = 'Not synced yet';
  static String googleDriveLastSync(String time) => 'Last synced $time';
  static String googleDriveSyncDone(int books, int files) =>
      'Sync finished: $books book${books == 1 ? '' : 's'} received, '
      '$files file${files == 1 ? '' : 's'} uploaded.';
  static String googleDriveSkippedFiles(int count) =>
      '$count book file${count == 1 ? '' : 's'} kept in Google Drive.';
  static String googleDriveSyncFailed(String reason) =>
      'Google Drive sync failed: $reason';
  static const googleDriveAutoDownload = 'Download books automatically';
  static const googleDriveAutoDownloadHint =
      'When off, books from Google Drive appear in your library without downloading their files. Open a book to download it.';
  static const googleDriveCloudOnly = 'In Google Drive — not downloaded';
  static const googleDriveDownload = 'Download';
  static const googleDriveDownloading = 'Downloading…';
  static const googleDriveUploading = 'Uploading…';
  static const googleDriveUploadAction = 'Uploading';
  static const googleDriveDownloadAction = 'Downloading';
  static String googleDriveUploadProgress(int completed, int total) =>
      'Uploading $completed of $total file${total == 1 ? '' : 's'}';
  static String googleDriveDownloadProgress(int completed, int total) =>
      'Downloading $completed of $total file${total == 1 ? '' : 's'}';
  static String googleDriveTransferProgress(int percent, String speed) =>
      speed.isEmpty ? '$percent%' : '$percent% · $speed';
  static String googleDriveTransferBookProgress(
    String action,
    int percent,
    String speed,
  ) => '$action ${googleDriveTransferProgress(percent, speed)}';
  static String googleDriveMoreTransfers(int count) => '+$count more';
  static const googleDriveMaxUploads = 'Simultaneous uploads';
  static const googleDriveMaxUploadsDescription =
      'How many book files upload to Google Drive at the same time.';
  static const googleDriveMaxDownloads = 'Simultaneous downloads';
  static const googleDriveMaxDownloadsDescription =
      'How many book files download from Google Drive at the same time.';
  static const googleDriveDownloadAndRead = 'Download & read';
  static const googleDriveDownloadDone = 'Downloaded from Google Drive.';
  static const googleDriveDownloadNeedsConnection =
      'Connect Google Drive to download this book.';
  static const googleDriveNotInDrive = 'This book file is not in Google Drive.';
  static String googleDriveDownloadFailed(String reason) =>
      'Could not download the book: $reason';
  static const googleDriveOffline =
      "You're offline. Sync will resume when you're back online.";
  static const googleDriveOfflineShort = 'Offline';
  static const googleDriveWaitingForWifi =
      'Waiting for Wi-Fi. Mobile data sync is off.';
  static const googleDriveWaitingForWifiShort = 'Waiting for Wi-Fi';
  static const googleDrivePaused = 'Sync paused';
  static const googleDrivePausedDescription =
      'Automatic and background sync stay off until you resume.';
  static const googleDrivePause = 'Pause sync';
  static const googleDriveResume = 'Resume sync';
  static const googleDriveBackgroundSync = 'Sync in the background';
  static const googleDriveBackgroundSyncMobile =
      'Sync even when Mestiora is closed. The system runs it periodically.';
  static const googleDriveBackgroundSyncDesktop =
      'Background sync runs while Mestiora is open on this platform.';
  static const googleDriveWifiOnly = 'Sync on Wi-Fi only';
  static const googleDriveWifiOnlyDescription = 'Skip syncing on mobile data.';
  static const googleDriveStorageTitle = 'Google Drive storage';
  static String googleDriveStorageUsed(String used, String limit) =>
      '$used of $limit used';
  static String googleDriveStorageUnlimited(String used) => '$used used';
  static const googleDriveStorageRefresh = 'Refresh storage';
  static const googleDriveStorageUnavailable =
      'Storage information is not available yet.';
  static const googleDriveStorageDriveOnly =
      'The bar shows space used across all of Google, not just Mestiora.';

  // Reader ribbon and quick drawers
  static const readerDrawerContents = 'Contents';
  static const readerDrawerTheme = 'Theme';
  static const readerDrawerLayout = 'Layout';
  static const readerDrawerFont = 'Font';
  static const contentsTitle = 'Contents';
  static const contentsEmptyEpub = 'This book has no chapters.';
  static const contentsEmptyPdf = 'This PDF has no table of contents.';
  static const readerTabContents = 'Contents';
  static const readerTabNotes = 'Notes';
  static const readerTabHighlights = 'Highlights';
  static const readerTabBookmarks = 'Bookmarks';
  static const readerNotesEmpty = 'No notes in this book.';
  static const readerHighlightsEmpty = 'No highlights in this book.';
  static const readerBookmarksEmpty = 'No bookmarks in this book.';
  static const readerNoteUntitled = 'Untitled note';
  static const highlightAction = 'Highlight';
  static const dictionaryAction = 'Dictionary';
  static const copyAction = 'Copy';
  static const clearSelection = 'Clear selection';
  static String selectedBooksCount(int count) =>
      '$count book${count == 1 ? '' : 's'} selected';
  static const chooseHighlightColor = 'Highlight color';
  static const bookmarkAction = 'Bookmark';
  static const bookmarked = 'Bookmark saved.';
  static const alreadyBookmarked = 'Already bookmarked here.';
  static const readerBookmarkUntitled = 'Untitled bookmark';
  static const renameBookmarkTitle = 'Rename bookmark';
  static const deleteBookmarkTitle = 'Delete bookmark';
  static const deleteBookmarkBody = 'Remove this bookmark?';
  static const bookSearchHint = 'Search in book';
  static const bookSearchPrompt = 'Type to find a word or phrase.';
  static const bookSearchNoResults = 'No results in this book.';
  static const bookSearchFailed = 'Search failed.';
  static const bookSearching = 'Searching…';
  static String bookSearchProgress(int done, int total) =>
      'Searching $done of $total chapters…';
  static String bookSearchResults(int count) =>
      '$count result${count == 1 ? '' : 's'}';
  static String bookSearchTruncated(int count) =>
      'Showing the first $count results.';
  static const goToPageTitle = 'Go to page';
  static const footnoteGoTo = 'Go to footnote';
  static const pageNumberHint = 'Page number';
  static String pageJumpRange(int total) => 'Enter a page from 1 to $total.';
  static const go = 'Go';
  static const statusBarConfigure = 'Status bar items';
  static const statusBarConfigureHint =
      'Choose what the reader status bar shows.';
  static const statusBarSettingsTooltip = 'Status bar settings';
  static const statusBarTimeLeft = 'Time left';
  static const statusBarRemainingPages = 'Pages left';
  static const statusBarProgress = 'Progress';
  static const statusBarBattery = 'Battery';
  static String statusBarBatteryLevel(int level) => 'Battery $level%';
  static String statusBarPagesLeft(int count) =>
      count == 1 ? '1 page left' : '$count pages left';
  static String statusBarProgressPercent(int percent) => '$percent%';
  static const zoomIn = 'Zoom in';
  static const zoomOut = 'Zoom out';
  static const fitWidth = 'Fit width';
  static const fitPage = 'Fit page';
  static const noteAction = 'Note';
  static const addNote = 'Add note';
  static const noteHint = 'Write a note';
  static const highlighted = 'Highlighted.';
  static const alreadyHighlighted = 'This passage is already highlighted.';
  static const highlightRed = 'Red';
  static const highlightYellow = 'Yellow';
  static const highlightGreen = 'Green';
  static const highlightBlue = 'Blue';
  static const highlightViolet = 'Violet';
  static const noteSaved = 'Note saved.';

  static String highlightColorName(String color) => switch (color) {
    'red' => highlightRed,
    'green' => highlightGreen,
    'blue' => highlightBlue,
    'violet' => highlightViolet,
    _ => highlightYellow,
  };
  static const textCopied = 'Text copied.';
  static const untitledChapter = 'Untitled';
  static const previousPage = 'Previous page';
  static const nextPage = 'Next page';
  static const readingModeLabel = 'Reading mode';
  static const modeSinglePage = 'Single page';
  static const modeSpread = 'Two pages';
  static const modeScroll = 'Scroll';
  static const marginsLabel = 'Margins';
  static const marginTopLabel = 'Top';
  static const marginRightLabel = 'Right';
  static const marginBottomLabel = 'Bottom';
  static const marginLeftLabel = 'Left';
  static const marginCompact = 'Compact';
  static const marginNormal = 'Normal';
  static const marginWide = 'Wide';
  static const layoutPdfNote = 'Layout settings apply to EPUB books.';
  static const fontPdfNote = 'Font settings apply to EPUB books.';
  static const fontSizeLabel = 'Text size';
  static const lineSpacingLabel = 'Line spacing';
  static const hyphenationLabel = 'Hyphenation';
  static const spacingTight = 'Tight';
  static const spacingNormal = 'Normal';
  static const spacingRelaxed = 'Relaxed';
  static const resetDefaults = 'Reset';
  static const back = 'Back';
  static const fontFamilyLabel = 'Font family';
  static const publisherDefault = 'Publisher default';
  static const preserveHeadingFontsLabel = 'Keep heading fonts';
  static const fontWeightLabel = 'Font weight';
  static const weightDefault = 'Default';
  static const weightLight = 'Light';
  static const weightRegular = 'Regular';
  static const weightMedium = 'Medium';
  static const weightSemiBold = 'Semi-bold';
  static const weightBold = 'Bold';
  static const weightExtraBold = 'Extra-bold';
  static const weightBlack = 'Black';
  static const alignmentLabel = 'Alignment';
  static const alignStart = 'Start';
  static const alignLeft = 'Left';
  static const alignCenter = 'Center';
  static const alignRight = 'Right';
  static const alignJustify = 'Justify';
  static const defaultOption = 'Default';
  static const onOption = 'On';
  static const offOption = 'Off';
  static const paragraphSpacingLabel = 'Paragraph spacing';
  static const letterSpacingLabel = 'Letter spacing';
  static const wordSpacingLabel = 'Word spacing';
  static const textIndentLabel = 'Text indent';
  static const optionNone = 'None';
  static const optionSmall = 'Small';
  static const optionLarge = 'Large';
  static const optionTight = 'Tight';
  static const optionWide = 'Wide';
  static const optionWider = 'Wider';
  static const optionNarrow = 'Narrow';
  static const importFont = 'Import font';
  static const importedFontsLabel = 'Imported fonts';
  static const systemFontsLabel = 'System fonts';
  static const searchFontsHint = 'Search fonts';
  static const noFontsFound = 'No fonts found.';
  static const unitPixels = 'px';
  static const unitEm = 'em';
  static const invalidNumber = 'Enter a valid number.';

  // Manage authors and tags
  static const manageAuthors = 'Manage authors';
  static const manageTags = 'Manage tags';
  static const manageAuthorsDescription =
      'Rename authors or merge duplicate entries.';
  static const manageTagsDescription = 'Create, rename, merge, or delete tags.';
  static const manageCollectionsDescription =
      'Create, rename, merge, or delete collections.';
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
  static const mergeBody =
      'All books from the selected entry move to the target.';
  static const deleteTagBody =
      'The tag is removed from every book. Books are not deleted.';
  static const nameLabel = 'Name';

  static String booksAdded(int count) =>
      'Added $count book${count == 1 ? '' : 's'}.';

  static String pdfPageOf(int page, int total) => 'Page $page of $total';

  static String pageOf(int page, int total) => 'Page $page of $total';

  static String pageNumberLabel(int page) => 'Page $page';

  static String pageShort(int page) => 'p. $page';

  static const currentlyReadingLabel = 'Currently reading';
  static const currentBadge = 'Current';

  static String chapterNumber(int number) => 'Chapter $number';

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

  // Read aloud (TTS)
  static const listenAction = 'Listen';
  static const listenUnavailablePlatform =
      'Read aloud is not available on this platform.';
  static const listenUnavailableNoEngine =
      'No speech engine is available on this device.';
  static const listenUnavailableNoVoices =
      'No speech voices are installed. Add voices in your device settings.';
  static const listenNoText = 'No text to read aloud here.';
  static const listenNoTextLayer = 'This PDF has no text layer to read aloud.';
  static const speechSection = 'Speech';
  static const speechSectionDescription =
      'Read books aloud with the voices installed on your device. Everything runs offline.';
  static const speechSettingsAction = 'Speech settings';
  static const speechTitle = 'Speech';
  static const speechVoiceLabel = 'Voice';
  static const speechDeviceDefault = 'Device default';
  static const speechPreview = 'Preview';
  static const speechPreviewSample =
      'The quick brown fox jumps over the lazy dog.';
  static const speechSpeedLabel = 'Speed';
  static const speechPitchLabel = 'Pitch';
  static const speechVolumeLabel = 'Volume';
  static const speechContentLabel = 'Spoken content';
  static const speechSkipNotesLabel = 'Skip footnotes and endnotes';
  static const speechSkipRubyLabel = 'Skip ruby annotations';
  static const speechReadImageAltLabel = 'Read image alternative text';
  static const speechHighlightLabel = 'Sentence highlight';
  static const speechFollowLabel = 'Follow spoken text';
  static const speechSleepTimerLabel = 'Sleep timer';
  static const speechSleepOff = 'Off';
  static const speechSleepChapterEnd = 'End of chapter';
  static const speechReset = 'Reset speech settings';
  static const speechVoicesNote =
      'Voices come from your device settings. Install more there.';
  static const speechShowAllVoices = 'Show all voices';
  static const speechNoVoices = 'No voices installed.';
  static const speechVoiceLoadFailed = 'Could not load the voices.';
  static const speechVoiceUnavailable =
      'The saved voice is not installed; using another voice.';
  static const speechLanguageNoVoice =
      'No voice for this book’s language; using the device default.';
  static const speechEnded = 'Finished reading aloud.';
  static const speechFailed = 'Speech stopped because of an error.';
  static const speechRetry = 'Retry';
  static const speechPlaying = 'Reading aloud';
  static const speechPaused = 'Paused';
  static const speechPrevious = 'Previous sentence';
  static const speechNext = 'Next sentence';
  static const speechPlay = 'Play';
  static const speechPause = 'Pause';
  static const speechStop = 'Stop';
  static const speechSettings = 'Speech settings';
  static const speechVoiceQuality = 'Quality';
  static String speechSpeed(double rate) {
    final text = rate.toStringAsFixed(2);
    final trimmed = text.endsWith('0')
        ? text.substring(0, text.length - 1)
        : text;
    return '$trimmed×';
  }

  static String speechPageSkipped(int page) =>
      'Page $page has no text; skipping.';

  // Reading soundtrack
  static const soundtrackSection = 'Soundtrack';
  static const soundtrackDescription =
      'Optional AI-cued music for atmospheric reading moments.';
  static const soundtrackSettingsDescription =
      'A decision model reads the chapter you are on and the next one, then picks a few passages for sparse instrumental music from your installed catalog or imported tracks. Everywhere else stays silent. The free Jev test option needs no API key. Only EPUB books are supported.';
  static const soundtrackEnableLabel = 'Reading soundtrack';
  static const soundtrackEnableDescription =
      'Plan sparse music cues while reading EPUB books.';
  static const soundtrackBackgroundLabel = 'Continuous background music';
  static const soundtrackBackgroundDescription =
      'While the reading soundtrack is on, play a mood-matched random track from your music library the whole time you read. Planned cues fade in over it, then fade back out to the background when they end.';
  static const soundtrackNeedsConnection =
      'Complete the connection details to start planning.';
  static const soundtrackProviderSection = 'Decision API';
  static const soundtrackProviderDescription =
      'Jev uses TypeSafe’s System One decision model through OpenCode Zen. The jev-1.13-free test model works without a key. OpenAI-compatible calls Chat Completions with your key.';
  static const soundtrackProviderJev = 'Jev (free test)';
  static const soundtrackProviderOpenAi = 'OpenAI-compatible';
  static const soundtrackJevConnectionDescription =
      'Jev judges one scene at a time from typed choices. Chapter text goes to this endpoint only while the soundtrack is on. The free OpenCode Zen model works without an API key.';
  static const soundtrackOpenAiConnectionDescription =
      'The model reads the chapter and returns a JSON cue plan. Chapter text goes to this endpoint only while the soundtrack is on.';
  static const soundtrackConnectionSection = 'Connection';
  static const soundtrackEndpointLabel = 'Endpoint URL';
  static const soundtrackJevEndpointHint =
      'https://opencode.ai/inference/systemone/v1/systemone';
  static const soundtrackOpenAiEndpointHint = 'https://api.openai.com/v1';
  static const soundtrackEndpointInvalid = 'Enter a valid http(s) URL.';
  static const soundtrackModelLabel = 'Model';
  static const soundtrackJevModelHint = 'jev-1.13-free';
  static const soundtrackOpenAiModelHint = 'gpt-4o-mini';
  static const soundtrackModelRequired = 'Enter a model name.';
  static const soundtrackApiKeyLabel = 'API key';
  static const soundtrackApiKeyOptionalLabel = 'API key (optional)';
  static const soundtrackShowApiKey = 'Show API key';
  static const soundtrackHideApiKey = 'Hide API key';
  static const soundtrackApiKeyNote =
      'Stored only on this device, sent only to this endpoint, and left out of backups.';
  static const soundtrackJevApiKeyNote =
      'Optional for the free jev-1.13-free test model. Add an OpenCode key for paid Jev models, or use a TypeSafe endpoint with your own key. Left out of backups.';
  static const soundtrackVolumeSection = 'Music volume';
  static const soundtrackVolumeDescription =
      'Background level for every planned cue.';
  static const soundtrackBundledSection = 'Bundled music';
  static const soundtrackBundledDescription =
      'Tracks packaged with this build. Tap one to preview it.';
  static const soundtrackSourceLabel = 'Source & license';
  static const soundtrackSourceOpenFailed = 'Could not open the track source.';
  static const soundtrackPreviewTrack = 'Preview track';
  static const soundtrackStopPreview = 'Stop preview';
  static const soundtrackPreviewFailed =
      'Could not play this track on this device.';
  static const soundtrackAction = 'Soundtrack';
  static const soundtrackSheetDescription =
      'Music plays only at a few planned moments in a chapter. Everywhere else stays quiet.';
  static const soundtrackSheetBackgroundDescription =
      'Background music plays between planned cues and crossfades into each cue.';
  static const soundtrackBackgroundNowPlayingLabel = 'Background music';
  static const soundtrackNoTracksAvailable =
      'No tracks are installed yet. Open the music library to download catalog tracks or import your own.';
  static String soundtrackNowPlaying(String title) => 'Now playing · $title';
  static const soundtrackStop = 'Stop music';
  static const soundtrackOffTitle = 'Soundtrack is off';
  static const soundtrackOffBody =
      'Turn it on to plan sparse music cues for the chapter you are reading and the next one.';
  static const soundtrackSetupTitle = 'Soundtrack needs setup';
  static const soundtrackSetupBody =
      'Check the endpoint, model, and API key (if required) in Soundtrack settings.';
  static const soundtrackOpenSettings = 'Open soundtrack settings';
  static const soundtrackCurrentChapter = 'This chapter';
  static const soundtrackNextChapter = 'Next chapter';
  static const soundtrackPlanning = 'Planning sparse cues…';
  static String soundtrackPlanFailed(String error) =>
      'Could not plan this chapter: $error';
  static const soundtrackNoCues =
      'No music planned. This chapter stays silent.';
  static String soundtrackCuesPlanned(int count) => count == 1
      ? '1 musical moment planned'
      : '$count musical moments planned';
  static const soundtrackNextNoCues =
      'No music queued. The next chapter stays silent.';
  static String soundtrackNextReady(int count) => count == 1
      ? '1 moment queued and ready.'
      : '$count moments queued and ready.';
  static const soundtrackEndOfBook = 'This is the last chapter.';
  static const soundtrackRefreshPlans = 'Refresh plans';
  static String soundtrackPlaybackFailed(String error) =>
      'Soundtrack could not play: $error';
  static String soundtrackPassageRange(int start, int end) =>
      start == end ? 'Passage $start' : 'Passages $start–$end';
  static String soundtrackPlannedWith(String model) =>
      'Current planner: $model.';
  static const soundtrackActiveCueLabel = 'Playing now';
  static const soundtrackIndexSection = 'Full book index';
  static const soundtrackIndexDescription =
      'Plan every chapter now and save the cues with this book, so reading later needs no planner requests.';
  static const soundtrackIndexAction = 'Index full book';
  static const soundtrackIndexProgressTitle = 'Indexing full book';
  static String soundtrackIndexProgressLabel(int current, int total) =>
      'Chapter $current of $total';
  static const soundtrackIndexContinues =
      'Indexing continues while this book stays open. You can close this sheet.';
  static const soundtrackIndexDoneTitle = 'Full book indexed';
  static String soundtrackIndexDoneBody(int planned, int reused) {
    if (planned == 0) {
      return reused == 1
          ? 'The one readable chapter was already indexed.'
          : 'All $reused chapters were already indexed.';
    }
    if (reused == 0) {
      return planned == 1
          ? 'Planned and stored 1 chapter.'
          : 'Planned and stored $planned chapters.';
    }
    return 'Planned and stored $planned chapters; reused $reused existing plans.';
  }

  static const soundtrackIndexFailedTitle = 'Indexing stopped';
  static String soundtrackIndexFailedBody(String error) =>
      'Indexing stopped: $error';
  static const soundtrackIndexDialogTitle = 'Index full book?';
  static const soundtrackIndexDialogDescription =
      'This plans every chapter that is not already indexed. Plans are stored with the book and reused when you reopen it.';
  static const soundtrackIndexReanalyze =
      'Re-analyze chapters that are already indexed';
  static const soundtrackIndexEstimating = 'Estimating cost…';
  static String soundtrackIndexAlreadyIndexed(int count) => count == 1
      ? '1 chapter is already indexed and will be reused.'
      : '$count chapters are already indexed and will be reused.';
  static String soundtrackIndexRequests(int count) =>
      count == 1 ? '1 API request' : '$count API requests';
  static String soundtrackIndexTokens(String tokens) =>
      'about $tokens input tokens';
  static const soundtrackIndexCostFree =
      'Estimated cost: \$0 — free Jev test model';
  static String soundtrackIndexCostPaid(String usd) =>
      'Estimated cost: about $usd at Jev’s current list price';
  static const soundtrackIndexCostUnknown =
      'Cost depends on your OpenAI-compatible provider and model; the app does not know their pricing.';
  static const soundtrackIndexCostNote =
      'Approximate, using about 4 characters per token. Actual usage varies with the text, tokenizer, and any re-analysis.';
  static const soundtrackIndexNothingToDo =
      'Everything is already indexed. Turn on re-analysis below to plan it again.';
  static const soundtrackIndexStart = 'Start indexing';
  static const soundtrackIndexEstimateFailed = 'Could not estimate the cost.';
  static const soundtrackIndexRerun = 'Index again';

  // Music library
  static const soundtrackLibrarySection = 'Music library';
  static const soundtrackLibraryDescription =
      'Downloadable catalog tracks and your own local music.';
  static const soundtrackLibraryTitle = 'Music library';
  static const soundtrackLibrarySubtitle =
      'Browse and download catalog tracks, and import your own music.';
  static const soundtrackTabBundled = 'Bundled';
  static const soundtrackTabDownloads = 'Downloads';
  static const soundtrackTabMyMusic = 'My music';
  static const soundtrackCatalogLoading = 'Loading the music catalog…';
  static const soundtrackCatalogEmpty =
      'No downloadable tracks are available right now.';
  static const soundtrackCatalogTrackCount = 'tracks';
  static String soundtrackStorageUsage(String size) => '$size stored on this device';
  static String soundtrackTrackSize(String size, double seconds) =>
      '$size · ${seconds.toStringAsFixed(0)}s loop';
  static String soundtrackDownloadAllCount(int count) =>
      count == 1 ? 'Download 1 track' : 'Download all $count tracks';
  static const soundtrackDownloadAll = 'Download all';
  static const soundtrackDownloadPack = 'Download pack';
  static const soundtrackDownload = 'Download';
  static const soundtrackDownloading = 'Downloading…';
  static const soundtrackInstalled = 'Installed';
  static const soundtrackPreview = 'Preview';
  static const soundtrackDeleteDownloadedTitle = 'Delete downloaded track?';
  static String soundtrackDeleteDownloadedBody(String title) =>
      'This removes the downloaded audio from this device and clears plans that use it so they can be planned again.';
  static const soundtrackDeleteCustomTitle = 'Remove from My music?';
  static String soundtrackDeleteCustomBody(String title) =>
      'This deletes the copied audio from this device and clears plans that use it so they can be planned again.';
  static const soundtrackDeleteFailed = 'Could not remove the track.';
  static const soundtrackDownloadFailed = 'Download failed.';
  static const soundtrackDownloadRetry = 'Retry download';
  static String soundtrackDownloadDone(String title) => '$title downloaded.';
  static String soundtrackDownloadAllDone(int count) =>
      count == 1 ? 'Downloaded 1 track.' : 'Downloaded $count tracks.';
  static String soundtrackDownloadAllFailed(int count) => count == 1
      ? '1 track could not be downloaded.'
      : '$count tracks could not be downloaded.';
  static String soundtrackPackDone(int count) => count == 1
      ? 'Downloaded 1 track from this mood.'
      : 'Downloaded $count tracks from this mood.';
  static String soundtrackPackProgress(int done, int total) =>
      'Downloading $done of $total…';
  static String soundtrackDownloadingTrack(String title) =>
      'Downloading $title…';
  static const soundtrackAttributionLabel = 'Attribution';
  static const soundtrackLicenseLabel = 'License';
  static const soundtrackSourceLink = 'Source';
  static const soundtrackLicenseLink = 'License details';
  static const soundtrackLinkOpenFailed = 'Could not open this link.';
  static const soundtrackMoodPackAllInstalled = 'All tracks in this mood are installed.';
  static const soundtrackMyMusicNote =
      'Your music stays on this device. Imported files are copied into app storage, never uploaded, never bundled in the app, and never included in backups. AI plans receive only the metadata you fill in below, never the audio.';
  static const soundtrackImportFiles = 'Import audio files';
  static const soundtrackImporting = 'Importing…';
  static const soundtrackImportHint = 'MP3, M4A, AAC, WAV, OGG, Opus, or FLAC';
  static String soundtrackImportDone(int imported, int duplicates, int failed) {
    final parts = <String>[];
    if (imported > 0) {
      parts.add(imported == 1 ? 'Imported 1 track' : 'Imported $imported tracks');
    }
    if (duplicates > 0) {
      parts.add(duplicates == 1
          ? 'skipped 1 duplicate'
          : 'skipped $duplicates duplicates');
    }
    if (failed > 0) {
      parts.add(failed == 1 ? '1 failed' : '$failed failed');
    }
    return parts.isEmpty ? 'No files selected.' : '${parts.join(', ')}.';
  }
  static const soundtrackNoCustomTracks =
      'No music imported yet. Import audio files from this device to use them as soundtrack beds.';
  static const soundtrackCustomMissingFile =
      'The audio file is missing from this device.';
  static const soundtrackEditMetadata = 'Edit metadata';
  static const soundtrackIncludeInPlans = 'Include in AI plans';
  static const soundtrackIncludeInPlansDescription =
      'Only this metadata is sent to the planner; the audio never leaves the device.';
  static const soundtrackMetadataIncomplete =
      'Add a mood group and at least one trait before including this track in AI plans.';
  static const soundtrackMetadataEditorTitle = 'Track metadata';
  static const soundtrackTitleLabel = 'Title';
  static const soundtrackArtistLabel = 'Artist / composer';
  static const soundtrackMoodGroupLabel = 'Mood group';
  static const soundtrackMoodLabel = 'Mood label';
  static const soundtrackTraitsLabel = 'Traits';
  static const soundtrackTraitsHint = 'comma-separated, e.g. eerie, slow, piano';
  static const soundtrackDescriptionLabel = 'Description';
  static const soundtrackEnergyLabel = 'Energy';
  static const soundtrackWarmthLabel = 'Warmth';
  static const soundtrackUseForLabel = 'Use for';
  static const soundtrackAvoidForLabel = 'Avoid for';
  static const soundtrackDefaultVolumeLabel = 'Default volume';
  static const soundtrackMetadataSaved = 'Metadata saved.';
  static const soundtrackMetadataTitleRequired = 'Enter a title.';
  static const soundtrackMetadataMoodRequired = 'Choose a mood group.';
  static const soundtrackMetadataTraitsRequired = 'Add at least one trait.';
  static const soundtrackTraitListEmpty = 'No traits';
  static const soundtrackIncludedInPlans = 'In AI plans';
  static const soundtrackExcludedFromPlans = 'Not in AI plans';
  static const soundtrackPlannerCatalogSize = 'planner sees';
}
