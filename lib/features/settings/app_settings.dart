import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:uuid/uuid.dart';

import '../../core/device_controls.dart';
import '../library/library_repository.dart';
import '../reader/reader_gestures.dart';
import '../soundtrack/soundtrack_models.dart';
import 'font_service.dart';

/// Parses `#RRGGBB` into an opaque color; returns [fallback] when invalid.
Color parseHexColor(String hex, {Color fallback = const Color(0xFF000000)}) {
  final clean = hex.trim().replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) return fallback;
  return Color(0xFF000000 | int.parse(clean, radix: 16));
}

/// Formats a color as `#RRGGBB`.
String colorToHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

bool isValidHexColor(String value) =>
    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value.trim());

/// Background and text color of one reader variant.
class ReaderColors {
  const ReaderColors({required this.background, required this.foreground});

  /// `#RRGGBB`.
  final String background;

  /// `#RRGGBB`.
  final String foreground;

  Color get backgroundColor => parseHexColor(background);
  Color get foregroundColor =>
      parseHexColor(foreground, fallback: const Color(0xFFFFFFFF));

  /// WCAG contrast ratio between text and background.
  double get contrastRatio {
    final a = _luminance(backgroundColor);
    final b = _luminance(foregroundColor);
    final lighter = math.max(a, b);
    final darker = math.min(a, b);
    return (lighter + 0.05) / (darker + 0.05);
  }

  static double _luminance(Color color) {
    double channel(double value) => value <= 0.03928
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(color.r) +
        0.7152 * channel(color.g) +
        0.0722 * channel(color.b);
  }

  Map<String, Object?> toJson() => {
    'background': background,
    'foreground': foreground,
  };

  static ReaderColors fromJson(Map<String, dynamic> json) => ReaderColors(
    background: json['background'] as String? ?? '#FFFFFF',
    foreground: json['foreground'] as String? ?? '#000000',
  );
}

/// A saved reader theme with a light and a dark variant (FR-TYP-08, FR-SET-05).
class ReaderThemePreset {
  const ReaderThemePreset({
    required this.id,
    required this.name,
    required this.light,
    required this.dark,
  });

  final String id;
  final String name;
  final ReaderColors light;
  final ReaderColors dark;

  ReaderColors forDarkMode(bool isDark) => isDark ? dark : light;

  ReaderThemePreset copyWith({
    String? name,
    ReaderColors? light,
    ReaderColors? dark,
  }) => ReaderThemePreset(
    id: id,
    name: name ?? this.name,
    light: light ?? this.light,
    dark: dark ?? this.dark,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'light': light.toJson(),
    'dark': dark.toJson(),
  };

  static ReaderThemePreset fromJson(Map<String, dynamic> json) =>
      ReaderThemePreset(
        id: json['id'] as String? ?? 'default',
        name: json['name'] as String? ?? 'Theme',
        light: ReaderColors.fromJson(
          (json['light'] as Map<String, dynamic>?) ?? const {},
        ),
        dark: ReaderColors.fromJson(
          (json['dark'] as Map<String, dynamic>?) ?? const {},
        ),
      );
}

const Object _unset = Object();

/// Default reader text size, in logical pixels.
const double readerFontSizeDefault = 17;

/// Smallest reader text size, in logical pixels.
const double readerFontSizeMin = 12;

/// Largest reader text size, in logical pixels.
const double readerFontSizeMax = 34;

/// Reader typography settings (FR-TYP-01..09).
///
/// `null` values mean the book's own style applies for that field.
class ReaderTypography {
  const ReaderTypography({
    this.fontFamily,
    this.preserveHeadingFonts = false,
    this.fontSize = readerFontSizeDefault,
    this.lineHeight,
    this.paragraphSpacing,
    this.textIndent,
    this.textAlign,
    this.hyphenation,
    this.wordSpacing,
    this.letterSpacing,
    this.fontWeight,
  });

  final String? fontFamily;
  final bool preserveHeadingFonts;

  /// Running-text size, in logical pixels.
  final double fontSize;

  /// Unitless line height, forced on the text.
  final double? lineHeight;

  /// Space after a paragraph, in em.
  final double? paragraphSpacing;

  /// First-line indent, in em.
  final double? textIndent;

  /// `start`, `left`, `center`, `right`, or `justify`.
  final String? textAlign;
  final bool? hyphenation;

  /// Extra word space, in em.
  final double? wordSpacing;

  /// Extra letter space, in em.
  final double? letterSpacing;

  /// 100 to 900.
  final int? fontWeight;

  ReaderTypography copyWith({
    Object? fontFamily = _unset,
    bool? preserveHeadingFonts,
    double? fontSize,
    Object? lineHeight = _unset,
    Object? paragraphSpacing = _unset,
    Object? textIndent = _unset,
    Object? textAlign = _unset,
    Object? hyphenation = _unset,
    Object? wordSpacing = _unset,
    Object? letterSpacing = _unset,
    Object? fontWeight = _unset,
  }) => ReaderTypography(
    fontFamily: fontFamily == _unset ? this.fontFamily : fontFamily as String?,
    preserveHeadingFonts: preserveHeadingFonts ?? this.preserveHeadingFonts,
    fontSize: fontSize ?? this.fontSize,
    lineHeight: lineHeight == _unset ? this.lineHeight : lineHeight as double?,
    paragraphSpacing: paragraphSpacing == _unset
        ? this.paragraphSpacing
        : paragraphSpacing as double?,
    textIndent: textIndent == _unset ? this.textIndent : textIndent as double?,
    textAlign: textAlign == _unset ? this.textAlign : textAlign as String?,
    hyphenation: hyphenation == _unset
        ? this.hyphenation
        : hyphenation as bool?,
    wordSpacing: wordSpacing == _unset
        ? this.wordSpacing
        : wordSpacing as double?,
    letterSpacing: letterSpacing == _unset
        ? this.letterSpacing
        : letterSpacing as double?,
    fontWeight: fontWeight == _unset ? this.fontWeight : fontWeight as int?,
  );

  Map<String, Object?> toJson() => {
    'fontFamily': fontFamily,
    'preserveHeadingFonts': preserveHeadingFonts,
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'paragraphSpacing': paragraphSpacing,
    'textIndent': textIndent,
    'textAlign': textAlign,
    'hyphenation': hyphenation,
    'wordSpacing': wordSpacing,
    'letterSpacing': letterSpacing,
    'fontWeight': fontWeight,
  };

  static ReaderTypography fromJson(Map<String, dynamic> json) {
    double? number(Object? value) =>
        value is num && value.isFinite ? value.toDouble() : null;
    final legacyScale = number(json['fontScale']);
    final fontSize =
        number(json['fontSize']) ??
        (legacyScale != null && legacyScale > 0
            ? readerFontSizeDefault * legacyScale
            : readerFontSizeDefault);
    return ReaderTypography(
      fontFamily: json['fontFamily'] as String?,
      preserveHeadingFonts: json['preserveHeadingFonts'] as bool? ?? false,
      fontSize: fontSize.clamp(readerFontSizeMin, readerFontSizeMax).toDouble(),
      lineHeight: number(json['lineHeight']),
      paragraphSpacing: number(json['paragraphSpacing']),
      textIndent: number(json['textIndent']),
      textAlign: json['textAlign'] as String?,
      hyphenation: json['hyphenation'] as bool?,
      wordSpacing: number(json['wordSpacing']),
      letterSpacing: number(json['letterSpacing']),
      fontWeight: (json['fontWeight'] as num?)?.toInt(),
    );
  }
}

/// Library view mode, tile sizes, and sort (FR-LIB-01, FR-LIB-02, FR-SET-03).
class LibraryPrefs {
  const LibraryPrefs({
    this.viewMode = 'grid',
    this.gridColumns = 4,
    this.gridCoverOnly = false,
    this.listSize = 72,
    this.sort = 'recent',
  });

  /// `grid` or `list`.
  final String viewMode;

  /// Number of columns in grid view, 1 to 8.
  final int gridColumns;

  /// Whether grid cards show only covers and reading progress.
  final bool gridCoverOnly;

  /// Row thumbnail height in list view, 48 to 140.
  final double listSize;

  /// See [LibrarySort].
  final String sort;

  LibraryPrefs copyWith({
    String? viewMode,
    int? gridColumns,
    bool? gridCoverOnly,
    double? listSize,
    String? sort,
  }) => LibraryPrefs(
    viewMode: viewMode ?? this.viewMode,
    gridColumns: gridColumns ?? this.gridColumns,
    gridCoverOnly: gridCoverOnly ?? this.gridCoverOnly,
    listSize: listSize ?? this.listSize,
    sort: sort ?? this.sort,
  );

  Map<String, Object?> toJson() => {
    'viewMode': viewMode,
    'gridColumns': gridColumns,
    'gridCoverOnly': gridCoverOnly,
    'listSize': listSize,
    'sort': sort,
  };

  static LibraryPrefs fromJson(Map<String, dynamic> json) {
    double clamp(double v, double min, double max) =>
        v.isFinite ? v.clamp(min, max).toDouble() : min;
    final mode = json['viewMode'];
    return LibraryPrefs(
      viewMode: mode == 'list' ? 'list' : 'grid',
      gridColumns: ((json['gridColumns'] as num?)?.toInt() ?? 4).clamp(1, 8),
      gridCoverOnly: json['gridCoverOnly'] as bool? ?? false,
      listSize: clamp((json['listSize'] as num?)?.toDouble() ?? 72, 48, 140),
      sort: json['sort'] as String? ?? 'recent',
    );
  }
}

/// Reader ergonomics shared across books (FR-NAV-08, FR-NAV-09, FR-NAV-12).
class ReadingPrefs {
  const ReadingPrefs({
    this.keepAwake = true,
    this.dimLevel = 0,
    this.autoHideSeconds = 3,
    this.orientation = 'system',
    this.marginTop = 24,
    this.marginRight = 24,
    this.marginBottom = 24,
    this.marginLeft = 24,
  });

  final bool keepAwake;

  /// Black overlay opacity from 0 to 0.7 applied only while reading.
  final double dimLevel;

  /// Seconds before reader controls hide; 0 means never.
  final int autoHideSeconds;

  /// `system`, `portrait`, or `landscape`.
  final String orientation;

  /// Page margins per side, in logical pixels.
  final double marginTop;
  final double marginRight;
  final double marginBottom;
  final double marginLeft;

  ReadingPrefs copyWith({
    bool? keepAwake,
    double? dimLevel,
    int? autoHideSeconds,
    String? orientation,
    double? marginTop,
    double? marginRight,
    double? marginBottom,
    double? marginLeft,
  }) => ReadingPrefs(
    keepAwake: keepAwake ?? this.keepAwake,
    dimLevel: dimLevel ?? this.dimLevel,
    autoHideSeconds: autoHideSeconds ?? this.autoHideSeconds,
    orientation: orientation ?? this.orientation,
    marginTop: marginTop ?? this.marginTop,
    marginRight: marginRight ?? this.marginRight,
    marginBottom: marginBottom ?? this.marginBottom,
    marginLeft: marginLeft ?? this.marginLeft,
  );

  Map<String, Object?> toJson() => {
    'keepAwake': keepAwake,
    'dimLevel': dimLevel,
    'autoHideSeconds': autoHideSeconds,
    'orientation': orientation,
    'marginTop': marginTop,
    'marginRight': marginRight,
    'marginBottom': marginBottom,
    'marginLeft': marginLeft,
  };

  static ReadingPrefs fromJson(Map<String, dynamic> json) {
    final dim = (json['dimLevel'] as num?)?.toDouble() ?? 0;
    final orientation = json['orientation'];
    final legacyMargin = (json['margin'] as num?)?.toDouble();
    return ReadingPrefs(
      keepAwake: json['keepAwake'] as bool? ?? true,
      dimLevel: dim.isFinite ? dim.clamp(0, 0.7).toDouble() : 0,
      autoHideSeconds: ((json['autoHideSeconds'] as num?)?.toInt() ?? 3).clamp(
        0,
        120,
      ),
      orientation: orientation == 'portrait' || orientation == 'landscape'
          ? orientation as String
          : 'system',
      marginTop: _clampMargin(
        (json['marginTop'] as num?)?.toDouble() ?? legacyMargin,
      ),
      marginRight: _clampMargin(
        (json['marginRight'] as num?)?.toDouble() ?? legacyMargin,
      ),
      marginBottom: _clampMargin(
        (json['marginBottom'] as num?)?.toDouble() ?? legacyMargin,
      ),
      marginLeft: _clampMargin(
        (json['marginLeft'] as num?)?.toDouble() ?? legacyMargin,
      ),
    );
  }

  static double _clampMargin(double? value) {
    final m = value ?? 24;
    return m.isFinite ? m.clamp(0, 1000).toDouble() : 24;
  }
}

/// An item the reader can show in its bottom status bar.
enum ReaderStatusItem { timeLeft, remainingPages, progress, battery }

/// Saved read-aloud settings (FR-TTS-14..19).
///
/// Speech settings are global across books. The sleep timer, the voice filter,
/// and the playback state are not part of this model.
class TtsSettings {
  const TtsSettings({
    this.voiceId,
    this.voiceName,
    this.voiceLocale,
    this.rate = 1,
    this.pitch = 1,
    this.volume = 1,
    this.highlightSentence = true,
    this.followSpeech = true,
    this.skipNotes = true,
    this.skipRuby = true,
    this.readImageAlt = false,
  });

  /// Best-effort platform voice identifier; `null` is the device default.
  final String? voiceId;
  final String? voiceName;

  /// BCP-47 style tag, for example `en-US`.
  final String? voiceLocale;

  /// 0.5 to 2.5, where 1.0 is normal speed.
  final double rate;

  /// 0.5 to 2.0.
  final double pitch;

  /// 0 to 1.
  final double volume;

  final bool highlightSentence;
  final bool followSpeech;
  final bool skipNotes;
  final bool skipRuby;
  final bool readImageAlt;

  bool get hasVoice => (voiceId ?? '').isNotEmpty;

  static const _unset = Object();

  TtsSettings copyWith({
    Object? voiceId = _unset,
    Object? voiceName = _unset,
    Object? voiceLocale = _unset,
    double? rate,
    double? pitch,
    double? volume,
    bool? highlightSentence,
    bool? followSpeech,
    bool? skipNotes,
    bool? skipRuby,
    bool? readImageAlt,
  }) => TtsSettings(
    voiceId: identical(voiceId, _unset) ? this.voiceId : voiceId as String?,
    voiceName: identical(voiceName, _unset)
        ? this.voiceName
        : voiceName as String?,
    voiceLocale: identical(voiceLocale, _unset)
        ? this.voiceLocale
        : voiceLocale as String?,
    rate: _clampDouble(rate ?? this.rate, 0.5, 2.5, 1),
    pitch: _clampDouble(pitch ?? this.pitch, 0.5, 2.0, 1),
    volume: _clampDouble(volume ?? this.volume, 0.0, 1.0, 1),
    highlightSentence: highlightSentence ?? this.highlightSentence,
    followSpeech: followSpeech ?? this.followSpeech,
    skipNotes: skipNotes ?? this.skipNotes,
    skipRuby: skipRuby ?? this.skipRuby,
    readImageAlt: readImageAlt ?? this.readImageAlt,
  );

  Map<String, Object?> toJson() => {
    'voiceId': voiceId,
    'voiceName': voiceName,
    'voiceLocale': voiceLocale,
    'rate': rate,
    'pitch': pitch,
    'volume': volume,
    'highlightSentence': highlightSentence,
    'followSpeech': followSpeech,
    'skipNotes': skipNotes,
    'skipRuby': skipRuby,
    'readImageAlt': readImageAlt,
  };

  static TtsSettings fromJson(Map<String, dynamic> json) {
    String? text(Object? value) {
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    bool flag(Object? value, bool fallback) => value is bool ? value : fallback;

    final voiceId = text(json['voiceId']);
    final voiceName = text(json['voiceName']);
    final voiceLocale = text(json['voiceLocale']);
    return TtsSettings(
      voiceId: voiceId,
      voiceName: voiceName,
      voiceLocale: voiceLocale,
      rate: _clampDouble((json['rate'] as num?)?.toDouble(), 0.5, 2.5, 1),
      pitch: _clampDouble((json['pitch'] as num?)?.toDouble(), 0.5, 2.0, 1),
      volume: _clampDouble((json['volume'] as num?)?.toDouble(), 0.0, 1.0, 1),
      highlightSentence: flag(json['highlightSentence'], true),
      followSpeech: flag(json['followSpeech'], true),
      skipNotes: flag(json['skipNotes'], true),
      skipRuby: flag(json['skipRuby'], true),
      readImageAlt: flag(json['readImageAlt'], false),
    );
  }

  static double _clampDouble(
    double? value,
    double min,
    double max,
    double fallback,
  ) {
    if (value == null || !value.isFinite) return fallback;
    return value.clamp(min, max).toDouble();
  }
}

/// One daily goal in effect from a local-day start (UTC milliseconds).
class DailyGoalEntry {
  const DailyGoalEntry({required this.startMs, required this.minutes});

  final int startMs;
  final int minutes;

  Map<String, Object?> toJson() => {'startMs': startMs, 'minutes': minutes};

  static DailyGoalEntry? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final startMs = (json['startMs'] as num?)?.toInt();
    final minutes = (json['minutes'] as num?)?.toInt();
    if (startMs == null || minutes == null || minutes <= 0) return null;
    return DailyGoalEntry(startMs: startMs, minutes: minutes.clamp(1, 600));
  }
}

/// Per-book appearance and reading overrides (FR-TYP-09, FR-SET-02).
class BookOverrides {
  const BookOverrides({this.typography, this.themeId, this.readingPrefs});

  final ReaderTypography? typography;
  final String? themeId;
  final ReadingPrefs? readingPrefs;

  bool get isEmpty =>
      typography == null && themeId == null && readingPrefs == null;

  Map<String, Object?> toJson() => {
    if (typography != null) 'typography': typography!.toJson(),
    if (themeId != null) 'themeId': themeId,
    if (readingPrefs != null) 'readingPrefs': readingPrefs!.toJson(),
  };

  static BookOverrides fromJson(Map<String, dynamic> json) {
    ReaderTypography? typography;
    final rawTypography = json['typography'];
    if (rawTypography is Map<String, dynamic>) {
      try {
        typography = ReaderTypography.fromJson(rawTypography);
      } on Object {
        typography = null;
      }
    }
    ReadingPrefs? readingPrefs;
    final rawReading = json['readingPrefs'];
    if (rawReading is Map<String, dynamic>) {
      try {
        readingPrefs = ReadingPrefs.fromJson(rawReading);
      } on Object {
        readingPrefs = null;
      }
    }
    return BookOverrides(
      typography: typography,
      themeId: json['themeId'] as String?,
      readingPrefs: readingPrefs,
    );
  }
}

/// Built-in reader themes used when no saved themes exist yet.
List<ReaderThemePreset> defaultReaderThemes() => List.of(const [
  ReaderThemePreset(
    id: 'default',
    name: 'Default',
    light: ReaderColors(background: '#FFFFFF', foreground: '#1A1A1A'),
    dark: ReaderColors(background: '#121212', foreground: '#E6E6E6'),
  ),
  ReaderThemePreset(
    id: 'sepia',
    name: 'Sepia',
    light: ReaderColors(background: '#F4ECD8', foreground: '#5B4636'),
    dark: ReaderColors(background: '#2B2620', foreground: '#D9CBB6'),
  ),
  ReaderThemePreset(
    id: 'black',
    name: 'Black',
    light: ReaderColors(background: '#FFFFFF', foreground: '#000000'),
    dark: ReaderColors(background: '#000000', foreground: '#EEEEEE'),
  ),
]);

/// App and reader theme settings, persisted in the `settings` table.
class AppSettingsController extends ChangeNotifier {
  /// Built-in reader theme that follows the app color schemes.
  static const dynamicThemeId = 'dynamic';

  static const _kAppTheme = 'app.theme_mode';
  static const _kReaderThemeMode = 'reader.theme_mode';
  static const _kReaderThemes = 'reader.themes';
  static const _kSelectedTheme = 'reader.selected_theme';
  static const _kTypography = 'reader.typography';
  static const _kImportedFonts = 'reader.imported_fonts';
  static const _kLibraryPrefs = 'library.view';
  static const _kLibrarySortDefaultMigrated = 'library.sort_recent_default';
  static const _kReadingPrefs = 'reader.reading';
  static const _kReaderGestures = 'reader.gestures';
  static const _kStatusBar = 'reader.status_bar';
  static const _kTts = 'reader.tts';
  static const _kSoundtrack = 'reader.soundtrack';
  static const _kReadingGoal = 'stats.reading_goal';
  static const _uuid = Uuid();

  LibraryRepository? _repository;
  String _appThemeMode = 'light';
  String _readerThemeMode = 'light';
  ReadingPrefs _readingPrefs = const ReadingPrefs();
  ReaderGestureSettings _readerGestures = ReaderGestureSettings();
  Set<ReaderStatusItem> _statusBarItems = const {
    ReaderStatusItem.timeLeft,
    ReaderStatusItem.remainingPages,
    ReaderStatusItem.progress,
  };
  TtsSettings _tts = const TtsSettings();
  SoundtrackSettings _soundtrack = const SoundtrackSettings();
  int _dailyGoalMinutes = 20;
  List<DailyGoalEntry> _goalHistory = [
    const DailyGoalEntry(startMs: 0, minutes: 20),
  ];
  List<ReaderThemePreset> _readerThemes = defaultReaderThemes();
  String _selectedReaderThemeId = 'default';
  ReaderTypography _typography = const ReaderTypography();
  List<ImportedFont> _importedFonts = [];
  List<String>? _systemFonts;
  final Map<String, BookOverrides> _bookOverrides = {};
  final Set<String> _loadedBookOverrides = {};
  static const int _maxCachedBookOverrides = 32;
  LibraryPrefs _libraryPrefs = const LibraryPrefs();
  ReaderColors? _accentLight;
  ReaderColors? _accentDark;

  String get appThemeMode => _appThemeMode;
  bool get isDark => _isDarkForMode(_appThemeMode);

  String get readerThemeMode => _readerThemeMode;
  bool get isReaderDark => _isDarkForMode(_readerThemeMode);

  static bool _isDarkForMode(String mode) => switch (mode) {
    'system' =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark,
    'dark' => true,
    _ => false,
  };

  ReadingPrefs get readingPrefs => _readingPrefs;
  ReaderGestureSettings get readerGestures => _readerGestures;
  Set<ReaderStatusItem> get statusBarItems => _statusBarItems;
  TtsSettings get tts => _tts;
  SoundtrackSettings get soundtrack => _soundtrack;
  int get dailyGoalMinutes => _dailyGoalMinutes;
  List<DailyGoalEntry> get dailyGoalHistory => List.unmodifiable(_goalHistory);

  /// Daily goal active on [day]'s local calendar date.
  int goalMinutesForDay(DateTime day) {
    final dayEnd = DateTime(
      day.year,
      day.month,
      day.day + 1,
    ).toUtc().millisecondsSinceEpoch;
    var minutes = _goalHistory.isEmpty
        ? _dailyGoalMinutes
        : _goalHistory.first.minutes;
    for (final entry in _goalHistory) {
      if (entry.startMs < dayEnd) {
        minutes = entry.minutes;
      } else {
        break;
      }
    }
    return minutes;
  }

  ReaderThemePreset get dynamicReaderTheme => const ReaderThemePreset(
    id: dynamicThemeId,
    name: 'Accent',
    light: ReaderColors(background: '#FFFFFF', foreground: '#1A1A1A'),
    dark: ReaderColors(background: '#121212', foreground: '#E6E6E6'),
  );

  /// Saved themes plus the built-in Accent theme.
  List<ReaderThemePreset> get readerThemes =>
      List.unmodifiable([..._readerThemes, dynamicReaderTheme]);

  String get selectedReaderThemeId => _selectedReaderThemeId;

  ReaderThemePreset get selectedReaderTheme {
    if (_selectedReaderThemeId == dynamicThemeId) return dynamicReaderTheme;
    return _readerThemes.firstWhere(
      (theme) => theme.id == _selectedReaderThemeId,
      orElse: () => _readerThemes.first,
    );
  }

  /// Stores the reader colors derived from the app color schemes.
  ///
  /// Called by the widget tree on build, so it does not notify listeners.
  void setReaderColors({
    required ReaderColors light,
    required ReaderColors dark,
  }) {
    _accentLight = light;
    _accentDark = dark;
  }

  /// Colors for the reader mode: light or dark variant.
  ReaderColors get activeReaderColors =>
      _colorsForThemeId(_selectedReaderThemeId);

  ReaderColors _colorsForThemeId(String themeId) {
    if (themeId == dynamicThemeId) {
      final dynamic = isReaderDark ? _accentDark : _accentLight;
      if (dynamic != null) return dynamic;
      return isReaderDark
          ? const ReaderColors(background: '#121212', foreground: '#E6E6E6')
          : const ReaderColors(background: '#FFFFFF', foreground: '#1A1A1A');
    }
    final theme = _readerThemes.firstWhere(
      (theme) => theme.id == themeId,
      orElse: () => _readerThemes.first,
    );
    return theme.forDarkMode(isReaderDark);
  }

  /// Overrides for one book, loaded from `book_settings` on first use.
  BookOverrides bookOverrides(String bookId) {
    if (_loadedBookOverrides.add(bookId)) {
      final raw = _repository?.getBookSettings(bookId);
      if (raw != null) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            _bookOverrides[bookId] = BookOverrides.fromJson(decoded);
          }
        } on Object {
          // Ignore corrupt overrides and keep global defaults.
        }
      }
    }
    return _bookOverrides[bookId] ?? const BookOverrides();
  }

  bool hasBookOverrides(String bookId) => !bookOverrides(bookId).isEmpty;

  bool hasBookTypographyOverride(String bookId) =>
      bookOverrides(bookId).typography != null;

  ReaderTypography typographyFor(String bookId) =>
      bookOverrides(bookId).typography ?? _typography;

  String selectedReaderThemeIdFor(String bookId) =>
      bookOverrides(bookId).themeId ?? _selectedReaderThemeId;

  ReaderColors activeReaderColorsFor(String bookId) =>
      _colorsForThemeId(selectedReaderThemeIdFor(bookId));

  ReadingPrefs readingPrefsFor(String bookId) =>
      bookOverrides(bookId).readingPrefs ?? _readingPrefs;

  void _storeBookOverrides(String bookId, BookOverrides overrides) {
    _loadedBookOverrides.add(bookId);
    if (overrides.isEmpty) {
      _bookOverrides.remove(bookId);
      _repository?.clearBookSettings(bookId);
    } else {
      _bookOverrides[bookId] = overrides;
      _repository?.setBookSettings(bookId, overrides.toJson());
      while (_bookOverrides.length > _maxCachedBookOverrides) {
        final evicted = _bookOverrides.keys.first;
        _bookOverrides.remove(evicted);
        _loadedBookOverrides.remove(evicted);
      }
    }
    notifyListeners();
  }

  void updateBookTypography(String bookId, ReaderTypography typography) {
    final current = bookOverrides(bookId);
    _storeBookOverrides(
      bookId,
      BookOverrides(
        typography: typography,
        themeId: current.themeId,
        readingPrefs: current.readingPrefs,
      ),
    );
  }

  void resetBookTypography(String bookId) {
    final current = bookOverrides(bookId);
    _storeBookOverrides(
      bookId,
      BookOverrides(
        themeId: current.themeId,
        readingPrefs: current.readingPrefs,
      ),
    );
  }

  void selectBookReaderTheme(String bookId, String id) {
    if (id != dynamicThemeId && !_readerThemes.any((theme) => theme.id == id)) {
      return;
    }
    final current = bookOverrides(bookId);
    _storeBookOverrides(
      bookId,
      BookOverrides(
        typography: current.typography,
        themeId: id,
        readingPrefs: current.readingPrefs,
      ),
    );
  }

  void updateBookReadingPrefs(String bookId, ReadingPrefs prefs) {
    final current = bookOverrides(bookId);
    _storeBookOverrides(
      bookId,
      BookOverrides(
        typography: current.typography,
        themeId: current.themeId,
        readingPrefs: prefs,
      ),
    );
  }

  void setBookReaderDim(String bookId, double value) {
    if (!value.isFinite) return;
    final dim = value.clamp(0, 0.7).toDouble();
    updateBookReadingPrefs(
      bookId,
      readingPrefsFor(bookId).copyWith(dimLevel: dim),
    );
  }

  void setBookKeepAwake(String bookId, bool value) {
    updateBookReadingPrefs(
      bookId,
      readingPrefsFor(bookId).copyWith(keepAwake: value),
    );
  }

  void setBookReaderMargins(
    String bookId, {
    required double top,
    required double right,
    required double bottom,
    required double left,
  }) {
    updateBookReadingPrefs(
      bookId,
      readingPrefsFor(bookId).copyWith(
        marginTop: ReadingPrefs._clampMargin(top),
        marginRight: ReadingPrefs._clampMargin(right),
        marginBottom: ReadingPrefs._clampMargin(bottom),
        marginLeft: ReadingPrefs._clampMargin(left),
      ),
    );
  }

  void resetBookOverrides(String bookId) =>
      _storeBookOverrides(bookId, const BookOverrides());

  ReaderTypography get typography => _typography;
  List<ImportedFont> get importedFonts => List.unmodifiable(_importedFonts);
  LibraryPrefs get libraryPrefs => _libraryPrefs;

  void _setLibraryPrefs(LibraryPrefs prefs) {
    _libraryPrefs = prefs;
    _writeSetting(_kLibraryPrefs, prefs.toJson());
    notifyListeners();
  }

  void setLibraryViewMode(String mode) {
    if (mode != 'grid' && mode != 'list') return;
    if (_libraryPrefs.viewMode == mode) return;
    _setLibraryPrefs(_libraryPrefs.copyWith(viewMode: mode));
  }

  void setLibraryColumns(int columns) {
    final value = columns.clamp(1, 8);
    if (_libraryPrefs.gridColumns == value) return;
    _setLibraryPrefs(_libraryPrefs.copyWith(gridColumns: value));
  }

  void setLibraryCoverOnly(bool coverOnly) {
    if (_libraryPrefs.gridCoverOnly == coverOnly) return;
    _setLibraryPrefs(_libraryPrefs.copyWith(gridCoverOnly: coverOnly));
  }

  void setLibraryListSize(double size) {
    final value = size.clamp(48, 140).toDouble();
    if (_libraryPrefs.listSize == value) return;
    _setLibraryPrefs(_libraryPrefs.copyWith(listSize: value));
  }

  void setLibrarySort(String sort) {
    if (_libraryPrefs.sort == sort) return;
    _setLibraryPrefs(_libraryPrefs.copyWith(sort: sort));
  }

  /// System font families, loaded once and cached.
  Future<List<String>> systemFontFamilies() async {
    if (_systemFonts != null) return _systemFonts!;
    try {
      _systemFonts = await loadSystemFontFamilies();
    } on Object {
      _systemFonts = const [];
    }
    return _systemFonts!;
  }

  void updateTypography(ReaderTypography typography) {
    _typography = typography;
    _writeSetting(_kTypography, typography.toJson());
    notifyListeners();
  }

  void resetTypography() => updateTypography(const ReaderTypography());

  /// Lets the reader pick font files and registers them.
  Future<List<ImportedFont>> importFonts() async {
    final fonts = await pickAndImportFonts();
    if (fonts.isEmpty) return fonts;
    for (final font in fonts) {
      _importedFonts.removeWhere((f) => f.family == font.family);
      _importedFonts.add(font);
    }
    _writeSetting(_kImportedFonts, [
      for (final font in _importedFonts) font.toJson(),
    ]);
    notifyListeners();
    return fonts;
  }

  String newThemeId() => _uuid.v4();

  Future<void> load(LibraryRepository repository) async {
    _repository = repository;
    final mode = _readSetting(_kAppTheme);
    if (mode == 'light' || mode == 'dark' || mode == 'system') {
      _appThemeMode = mode as String;
    }

    final readerMode = _readSetting(_kReaderThemeMode);
    if (readerMode == 'light' ||
        readerMode == 'dark' ||
        readerMode == 'system') {
      _readerThemeMode = readerMode as String;
    } else {
      // Older data only had one theme mode; keep the reader matching it.
      _readerThemeMode = _appThemeMode;
      _writeSetting(_kReaderThemeMode, _readerThemeMode);
    }

    final themesRaw = _readSetting(_kReaderThemes);
    if (themesRaw is List) {
      final parsed = <ReaderThemePreset>[];
      for (final entry in themesRaw) {
        if (entry is Map<String, dynamic>) {
          try {
            parsed.add(ReaderThemePreset.fromJson(entry));
          } on Object {
            // Skip a corrupt theme entry.
          }
        }
      }
      if (parsed.isNotEmpty) _readerThemes = parsed;
    }

    final selected = _readSetting(_kSelectedTheme);
    if (selected is String &&
        (selected == dynamicThemeId ||
            _readerThemes.any((theme) => theme.id == selected))) {
      _selectedReaderThemeId = selected;
    }
    if (_selectedReaderThemeId != dynamicThemeId &&
        !_readerThemes.any((theme) => theme.id == _selectedReaderThemeId)) {
      _selectedReaderThemeId = _readerThemes.first.id;
    }

    final typography = _readSetting(_kTypography);
    if (typography is Map<String, dynamic>) {
      try {
        _typography = ReaderTypography.fromJson(typography);
      } on Object {
        _typography = const ReaderTypography();
      }
    }

    final libraryPrefs = _readSetting(_kLibraryPrefs);
    if (libraryPrefs is Map<String, dynamic>) {
      try {
        _libraryPrefs = LibraryPrefs.fromJson(libraryPrefs);
      } on Object {
        _libraryPrefs = const LibraryPrefs();
      }
    }
    if (_readSetting(_kLibrarySortDefaultMigrated) != true) {
      if (_libraryPrefs.sort == 'added') {
        _libraryPrefs = _libraryPrefs.copyWith(sort: 'recent');
        _writeSetting(_kLibraryPrefs, _libraryPrefs.toJson());
      }
      _writeSetting(_kLibrarySortDefaultMigrated, true);
    }

    final readingPrefs = _readSetting(_kReadingPrefs);
    if (readingPrefs is Map<String, dynamic>) {
      try {
        _readingPrefs = ReadingPrefs.fromJson(readingPrefs);
      } on Object {
        _readingPrefs = const ReadingPrefs();
      }
    }
    unawaited(applyReadingOrientation(_readingPrefs.orientation));

    final gesturesRaw = _readSetting(_kReaderGestures);
    if (gesturesRaw is Map<String, dynamic>) {
      try {
        _readerGestures = ReaderGestureSettings.fromJson(gesturesRaw);
      } on Object {
        _readerGestures = ReaderGestureSettings();
      }
    }

    final statusBarRaw = _readSetting(_kStatusBar);
    if (statusBarRaw is List) {
      _statusBarItems = {
        for (final item in ReaderStatusItem.values)
          if (statusBarRaw.contains(item.name)) item,
      };
    }

    final ttsRaw = _readSetting(_kTts);
    if (ttsRaw is Map<String, dynamic>) {
      try {
        _tts = TtsSettings.fromJson(ttsRaw);
      } on Object {
        _tts = const TtsSettings();
      }
    }

    final soundtrackRaw = _readSetting(_kSoundtrack);
    if (soundtrackRaw is Map<String, dynamic>) {
      try {
        _soundtrack = SoundtrackSettings.fromJson(soundtrackRaw);
      } on Object {
        _soundtrack = const SoundtrackSettings();
      }
    }

    final goalRaw = _readSetting(_kReadingGoal);
    if (goalRaw is Map<String, dynamic>) {
      final parsed = <DailyGoalEntry>[];
      final historyRaw = goalRaw['history'];
      if (historyRaw is List) {
        for (final entry in historyRaw) {
          final parsedEntry = DailyGoalEntry.fromJson(entry);
          if (parsedEntry != null) parsed.add(parsedEntry);
        }
      }
      parsed.sort((a, b) => a.startMs.compareTo(b.startMs));
      if (parsed.isNotEmpty) {
        if (parsed.first.startMs > 0) {
          parsed.insert(
            0,
            DailyGoalEntry(startMs: 0, minutes: parsed.first.minutes),
          );
        }
        _goalHistory = parsed;
        _dailyGoalMinutes = parsed.last.minutes;
      }
    }

    final fontsRaw = _readSetting(_kImportedFonts);
    if (fontsRaw is List) {
      _importedFonts = [
        for (final entry in fontsRaw)
          if (ImportedFont.fromJson(entry) != null)
            ImportedFont.fromJson(entry)!,
      ];
      for (final font in _importedFonts) {
        try {
          await registerFontFile(font.family, font.path);
        } on Object {
          // Skip a font whose file was moved or deleted.
        }
      }
    }
    notifyListeners();
  }

  /// Resets in-memory settings to defaults after deleting all app data.
  void resetForNewLibrary(LibraryRepository repository) {
    _repository = null;
    _appThemeMode = 'light';
    _readerThemeMode = 'light';
    _readingPrefs = const ReadingPrefs();
    _readerGestures = ReaderGestureSettings();
    _statusBarItems = const {
      ReaderStatusItem.timeLeft,
      ReaderStatusItem.remainingPages,
      ReaderStatusItem.progress,
    };
    _tts = const TtsSettings();
    _soundtrack = const SoundtrackSettings();
    _dailyGoalMinutes = 20;
    _goalHistory = [const DailyGoalEntry(startMs: 0, minutes: 20)];
    _readerThemes = defaultReaderThemes();
    _selectedReaderThemeId = 'default';
    _typography = const ReaderTypography();
    _importedFonts = [];
    _libraryPrefs = const LibraryPrefs();
    _bookOverrides.clear();
    _loadedBookOverrides.clear();
    _repository = repository;
    unawaited(applyReadingOrientation(_readingPrefs.orientation));
    notifyListeners();
  }

  Object? _readSetting(String key) {
    final raw = _repository?.getSetting(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } on Object {
      return null;
    }
  }

  void _writeSetting(String key, Object value) {
    _repository?.setSetting(key, jsonEncode(value));
  }

  void setAppThemeMode(String mode) {
    if (mode != 'light' && mode != 'dark' && mode != 'system') return;
    if (mode == _appThemeMode) return;
    _appThemeMode = mode;
    _writeSetting(_kAppTheme, mode);
    notifyListeners();
  }

  void setReaderThemeMode(String mode) {
    if (mode != 'light' && mode != 'dark' && mode != 'system') return;
    if (mode == _readerThemeMode) return;
    _readerThemeMode = mode;
    _writeSetting(_kReaderThemeMode, mode);
    notifyListeners();
  }

  /// Refreshes listeners that depend on system brightness when in system mode.
  void notifyPlatformBrightnessChanged() {
    if (_appThemeMode == 'system' || _readerThemeMode == 'system') {
      notifyListeners();
    }
  }

  void setKeepAwake(bool value) {
    if (_readingPrefs.keepAwake == value) return;
    _setReadingPrefs(_readingPrefs.copyWith(keepAwake: value));
  }

  void setReaderDim(double value) {
    if (!value.isFinite) return;
    final dim = value.clamp(0, 0.7).toDouble();
    if (_readingPrefs.dimLevel == dim) return;
    _setReadingPrefs(_readingPrefs.copyWith(dimLevel: dim));
  }

  void setAutoHideSeconds(int seconds) {
    final value = seconds.clamp(0, 120);
    if (_readingPrefs.autoHideSeconds == value) return;
    _setReadingPrefs(_readingPrefs.copyWith(autoHideSeconds: value));
  }

  void setReadingOrientation(String orientation) {
    if (orientation != 'system' &&
        orientation != 'portrait' &&
        orientation != 'landscape') {
      return;
    }
    if (_readingPrefs.orientation == orientation) return;
    _setReadingPrefs(_readingPrefs.copyWith(orientation: orientation));
    unawaited(applyReadingOrientation(orientation));
  }

  void setReaderGesturesEnabled(bool enabled) {
    if (_readerGestures.enabled == enabled) return;
    _setReaderGestures(_readerGestures.copyWith(enabled: enabled));
  }

  void setReaderGestureAction(
    ReaderGesture gesture,
    ReaderGestureAction action,
  ) {
    final next = _readerGestures.withBinding(gesture, action);
    if (next == _readerGestures) return;
    _setReaderGestures(next);
  }

  void resetReaderGestures() {
    final next = ReaderGestureSettings();
    if (next == _readerGestures) return;
    _setReaderGestures(next);
  }

  void _setReaderGestures(ReaderGestureSettings gestures) {
    _readerGestures = gestures;
    _writeSetting(_kReaderGestures, gestures.toJson());
    notifyListeners();
  }

  void setStatusBarItems(Set<ReaderStatusItem> items) {
    _statusBarItems = Set.unmodifiable(items);
    _writeSetting(_kStatusBar, [
      for (final item in ReaderStatusItem.values)
        if (_statusBarItems.contains(item)) item.name,
    ]);
    notifyListeners();
  }

  void setTtsSettings(TtsSettings value) {
    _tts = value;
    _writeSetting(_kTts, value.toJson());
    notifyListeners();
  }

  void resetTts() => setTtsSettings(const TtsSettings());

  void _setSoundtrack(SoundtrackSettings value) {
    _soundtrack = value;
    _writeSetting(_kSoundtrack, value.toJson());
    notifyListeners();
  }

  void setSoundtrackProvider(SoundtrackDecisionProvider provider) {
    if (_soundtrack.provider == provider) return;
    _setSoundtrack(
      _soundtrack.copyWith(
        provider: provider,
        endpoint: SoundtrackSettings.defaultEndpointFor(provider),
        model: SoundtrackSettings.defaultModelFor(provider),
      ),
    );
  }

  void setSoundtrackEnabled(bool value) {
    if (_soundtrack.enabled == value) return;
    _setSoundtrack(_soundtrack.copyWith(enabled: value));
  }

  void setSoundtrackBackgroundMusic(bool value) {
    if (_soundtrack.backgroundMusic == value) return;
    _setSoundtrack(_soundtrack.copyWith(backgroundMusic: value));
  }

  void setSoundtrackEndpoint(String value) {
    final next = value.trim();
    if (_soundtrack.endpoint == next) return;
    _setSoundtrack(_soundtrack.copyWith(endpoint: next));
  }

  void setSoundtrackModel(String value) {
    final next = value.trim();
    if (_soundtrack.model == next) return;
    _setSoundtrack(_soundtrack.copyWith(model: next));
  }

  void setSoundtrackApiKey(String value) {
    final next = value.trim();
    if (_soundtrack.apiKey == next) return;
    _setSoundtrack(_soundtrack.copyWith(apiKey: next));
  }

  void setSoundtrackVolume(double value) {
    final next = clampSoundtrackVolume(value);
    if ((_soundtrack.volume - next).abs() < 0.0001) return;
    _setSoundtrack(_soundtrack.copyWith(volume: next));
  }

  void _setReadingPrefs(ReadingPrefs prefs) {
    _readingPrefs = prefs;
    _writeSetting(_kReadingPrefs, prefs.toJson());
    notifyListeners();
  }

  void setDailyGoalMinutes(int minutes) {
    final value = minutes.clamp(1, 600);
    if (value == _dailyGoalMinutes) return;
    final now = DateTime.now();
    final todayStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).toUtc().millisecondsSinceEpoch;
    _dailyGoalMinutes = value;
    final next = [
      for (final entry in _goalHistory)
        if (entry.startMs != todayStart) entry,
      DailyGoalEntry(startMs: todayStart, minutes: value),
    ]..sort((a, b) => a.startMs.compareTo(b.startMs));
    _goalHistory = next;
    _writeSetting(_kReadingGoal, {
      'minutes': _dailyGoalMinutes,
      'history': [for (final entry in _goalHistory) entry.toJson()],
    });
    notifyListeners();
  }

  void saveReaderTheme(ReaderThemePreset preset, {bool select = false}) {
    if (preset.id == dynamicThemeId) return;
    final index = _readerThemes.indexWhere((theme) => theme.id == preset.id);
    if (index >= 0) {
      _readerThemes[index] = preset;
    } else {
      _readerThemes.add(preset);
    }
    if (select || !_readerThemes.any((t) => t.id == _selectedReaderThemeId)) {
      _selectedReaderThemeId = preset.id;
    }
    _writeSetting(_kReaderThemes, [for (final t in _readerThemes) t.toJson()]);
    _writeSetting(_kSelectedTheme, _selectedReaderThemeId);
    notifyListeners();
  }

  void selectReaderTheme(String id) {
    if (id != dynamicThemeId && !_readerThemes.any((theme) => theme.id == id)) {
      return;
    }
    if (_selectedReaderThemeId == id) return;
    _selectedReaderThemeId = id;
    _writeSetting(_kSelectedTheme, id);
    notifyListeners();
  }

  void deleteReaderTheme(String id) {
    if (id == dynamicThemeId || _readerThemes.length <= 1) return;
    _readerThemes.removeWhere((theme) => theme.id == id);
    if (!_readerThemes.any((theme) => theme.id == _selectedReaderThemeId)) {
      _selectedReaderThemeId = _readerThemes.first.id;
    }
    _writeSetting(_kReaderThemes, [for (final t in _readerThemes) t.toJson()]);
    _writeSetting(_kSelectedTheme, _selectedReaderThemeId);
    notifyListeners();
  }

  /// Applies the portable AscBook snapshot from a Readest-compatible
  /// `settings.json` backup. Device-local font paths are kept.
  void applyBackupSnapshot(Map<String, dynamic> snapshot) {
    final mode = snapshot['themeMode'];
    if (mode == 'light' || mode == 'dark' || mode == 'system') {
      _appThemeMode = mode as String;
      _writeSetting(_kAppTheme, _appThemeMode);
    }

    final readerMode = snapshot['readerThemeMode'];
    if (readerMode == 'light' ||
        readerMode == 'dark' ||
        readerMode == 'system') {
      _readerThemeMode = readerMode as String;
      _writeSetting(_kReaderThemeMode, _readerThemeMode);
    } else if (mode == 'light' || mode == 'dark' || mode == 'system') {
      // Backups created before reader mode existed shared the app mode.
      _readerThemeMode = mode as String;
      _writeSetting(_kReaderThemeMode, _readerThemeMode);
    }

    final themesRaw = snapshot['readerThemes'];
    if (themesRaw is List) {
      final parsed = <ReaderThemePreset>[];
      for (final entry in themesRaw) {
        if (entry is Map<String, dynamic>) {
          try {
            parsed.add(ReaderThemePreset.fromJson(entry));
          } on Object {
            // Skip a corrupt theme entry.
          }
        }
      }
      if (parsed.isNotEmpty) {
        _readerThemes = parsed;
        _writeSetting(_kReaderThemes, [
          for (final theme in _readerThemes) theme.toJson(),
        ]);
      }
    }

    final selected = snapshot['selectedReaderTheme'];
    if (selected is String &&
        (selected == dynamicThemeId ||
            _readerThemes.any((theme) => theme.id == selected))) {
      _selectedReaderThemeId = selected;
      _writeSetting(_kSelectedTheme, _selectedReaderThemeId);
    } else if (!_readerThemes.any(
      (theme) => theme.id == _selectedReaderThemeId,
    )) {
      _selectedReaderThemeId = _readerThemes.first.id;
      _writeSetting(_kSelectedTheme, _selectedReaderThemeId);
    }

    final typography = snapshot['typography'];
    if (typography is Map<String, dynamic>) {
      try {
        _typography = ReaderTypography.fromJson(typography);
        _writeSetting(_kTypography, _typography.toJson());
      } on Object {
        // Keep the current typography on a corrupt snapshot.
      }
    }

    final libraryView = snapshot['libraryView'];
    if (libraryView is Map<String, dynamic>) {
      try {
        _libraryPrefs = LibraryPrefs.fromJson(libraryView);
        _writeSetting(_kLibraryPrefs, _libraryPrefs.toJson());
      } on Object {
        // Keep the current library view on a corrupt snapshot.
      }
    }

    final reading = snapshot['readingPrefs'];
    if (reading is Map<String, dynamic>) {
      try {
        _readingPrefs = ReadingPrefs.fromJson(reading);
        _writeSetting(_kReadingPrefs, _readingPrefs.toJson());
        unawaited(applyReadingOrientation(_readingPrefs.orientation));
      } on Object {
        // Keep the current reading preferences on a corrupt snapshot.
      }
    }
    final gestures = snapshot['readerGestures'];
    if (gestures is Map<String, dynamic>) {
      try {
        _readerGestures = ReaderGestureSettings.fromJson(gestures);
        _writeSetting(_kReaderGestures, _readerGestures.toJson());
      } on Object {
        // Keep the current gesture bindings on a corrupt snapshot.
      }
    }
    final tts = snapshot['tts'];
    if (tts is Map<String, dynamic>) {
      try {
        _tts = TtsSettings.fromJson(tts);
        _writeSetting(_kTts, _tts.toJson());
      } on Object {
        // Keep the current speech settings on a corrupt snapshot.
      }
    }
    final soundtrack = snapshot['soundtrack'];
    if (soundtrack is Map<String, dynamic>) {
      try {
        _soundtrack = SoundtrackSettings.fromBackupJson(
          soundtrack,
          apiKey: _soundtrack.apiKey,
        );
        _writeSetting(_kSoundtrack, _soundtrack.toJson());
      } on Object {
        // Keep the current soundtrack settings on a corrupt snapshot.
      }
    }
    final goal = snapshot['dailyGoal'];
    if (goal is Map<String, dynamic>) {
      final minutes = (goal['minutes'] as num?)?.toInt();
      final parsed = <DailyGoalEntry>[];
      final historyRaw = goal['history'];
      if (historyRaw is List) {
        for (final entry in historyRaw) {
          final parsedEntry = DailyGoalEntry.fromJson(entry);
          if (parsedEntry != null) parsed.add(parsedEntry);
        }
      }
      parsed.sort((a, b) => a.startMs.compareTo(b.startMs));
      if (minutes != null && minutes > 0 && parsed.isNotEmpty) {
        if (parsed.first.startMs > 0) {
          parsed.insert(
            0,
            DailyGoalEntry(startMs: 0, minutes: parsed.first.minutes),
          );
        }
        _dailyGoalMinutes = minutes.clamp(1, 600);
        _goalHistory = parsed;
        _writeSetting(_kReadingGoal, {
          'minutes': _dailyGoalMinutes,
          'history': [for (final entry in _goalHistory) entry.toJson()],
        });
      }
    }
    notifyListeners();
  }

  /// Portable settings snapshot written into a backup's `settings.json`.
  Map<String, Object?> backupSnapshot() => {
    'themeMode': _appThemeMode,
    'readerThemeMode': _readerThemeMode,
    'readerThemes': [for (final theme in _readerThemes) theme.toJson()],
    'selectedReaderTheme': _selectedReaderThemeId,
    'typography': _typography.toJson(),
    'libraryView': _libraryPrefs.toJson(),
    'readingPrefs': _readingPrefs.toJson(),
    'readerGestures': _readerGestures.toJson(),
    'tts': _tts.toJson(),
    'soundtrack': _soundtrack.toBackupJson(),
    'dailyGoal': {
      'minutes': _dailyGoalMinutes,
      'history': [for (final entry in _goalHistory) entry.toJson()],
    },
  };
}
