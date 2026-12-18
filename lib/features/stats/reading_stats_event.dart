class ReadingStatsEvent {
  const ReadingStatsEvent({
    required this.bookId,
    required this.bookTitle,
    required this.startTime,
    required this.duration,
    required this.sessionId,
  });

  final String bookId;
  final String bookTitle;
  final int startTime;
  final int duration;
  final String? sessionId;
}
