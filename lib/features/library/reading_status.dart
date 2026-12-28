/// Reading statuses stored in `reading_state.status`.
const Set<String> readingStatuses = {
  'unread',
  'reading',
  'finished',
  'abandoned',
};

/// A `reading` book becomes `abandoned` after this long without reading.
const Duration abandonedAfter = Duration(days: 7);

/// Status implied by [progress], preserving [currentStatus] at zero progress.
String automaticStatusForProgress(double progress, String currentStatus) {
  final value = progress.clamp(0.0, 1.0);
  if (value >= 1.0) return 'finished';
  if (value > 0) return 'reading';
  return currentStatus;
}
