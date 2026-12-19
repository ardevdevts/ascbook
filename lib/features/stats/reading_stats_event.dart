class ReadingStatsEvent {
  const ReadingStatsEvent({
    required this.bookId,
    required this.bookTitle,
    required this.startTime,
    required this.duration,
    required this.sessionId,
    this.page = 1,
    this.totalPages = 0,
    this.format = 'epub',
  });

  final String bookId;
  final String bookTitle;
  final int startTime;
  final int duration;
  final String? sessionId;
  final int page;
  final int totalPages;
  final String format;
}
