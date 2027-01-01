import 'package:flutter/widgets.dart';
import 'package:hugeicons/hugeicons.dart';

/// Icon data for [AppIcon]: HugeIcons stroke-rounded path data.
typedef AppIconData = List<List<dynamic>>;

/// App-wide icon set (HugeIcons, stroke-rounded).
///
/// Use these constants instead of `HugeIcons.*` directly so the whole app
/// can change icon family or style from one place. Render them with
/// [AppIcon], not `Icon`, because HugeIcons paths are SVG data rather than
/// font glyphs.
abstract final class AppIcons {
  // Navigation and chevrons.
  static const AppIconData back = HugeIcons.strokeRoundedArrowLeft01;
  static const AppIconData chevronLeft = HugeIcons.strokeRoundedChevronLeft;
  static const AppIconData chevronRight = HugeIcons.strokeRoundedChevronRight;
  static const AppIconData chevronDown = HugeIcons.strokeRoundedChevronDown;

  // Common actions.
  static const AppIconData close = HugeIcons.strokeRoundedCancel01;
  static const AppIconData clear = HugeIcons.strokeRoundedCancel01;
  static const AppIconData add = HugeIcons.strokeRoundedAdd01;
  static const AppIconData check = HugeIcons.strokeRoundedTick01;
  static const AppIconData checkCircle =
      HugeIcons.strokeRoundedCheckmarkCircle01;
  static const AppIconData radioUnselected = HugeIcons.strokeRoundedCircle;
  static const AppIconData radioSelected = HugeIcons.strokeRoundedCircleDot;
  static const AppIconData more = HugeIcons.strokeRoundedMoreVertical;
  static const AppIconData edit = HugeIcons.strokeRoundedEdit02;
  static const AppIconData delete = HugeIcons.strokeRoundedDelete02;
  static const AppIconData search = HugeIcons.strokeRoundedSearch01;
  static const AppIconData searchOff = HugeIcons.strokeRoundedFileNotFound;
  static const AppIconData externalLink = HugeIcons.strokeRoundedLinkSquare01;
  static const AppIconData info = HugeIcons.strokeRoundedInformationCircle;
  static const AppIconData warning = HugeIcons.strokeRoundedAlert02;
  static const AppIconData lock = HugeIcons.strokeRoundedLock;
  static const AppIconData lockOpen = HugeIcons.strokeRoundedLockOpen;

  // Library, books, and sidebar sections.
  static const AppIconData library = HugeIcons.strokeRoundedBook01;
  static const AppIconData statusUnread = HugeIcons.strokeRoundedCircle;
  static const AppIconData statusReading = HugeIcons.strokeRoundedBook02;
  static const AppIconData statusFinished =
      HugeIcons.strokeRoundedCheckmarkCircle01;
  static const AppIconData statusAbandoned =
      HugeIcons.strokeRoundedCancelCircle;
  static const AppIconData formatEpub = HugeIcons.strokeRoundedBook02;
  static const AppIconData formatPdf = HugeIcons.strokeRoundedPdf01;
  static const AppIconData formatText = HugeIcons.strokeRoundedFileText;
  static const AppIconData tags = HugeIcons.strokeRoundedTag01;
  static const AppIconData authors = HugeIcons.strokeRoundedUserMultiple;
  static const AppIconData book = HugeIcons.strokeRoundedBook02;
  static const AppIconData collections = HugeIcons.strokeRoundedBookBookmark01;
  static const AppIconData series = HugeIcons.strokeRoundedLayers01;
  static const AppIconData bookmark = HugeIcons.strokeRoundedBookmark01;
  static const AppIconData bookmarkAdd = HugeIcons.strokeRoundedBookmarkAdd01;
  static const AppIconData highlight = HugeIcons.strokeRoundedHighlighter;
  static const AppIconData note = HugeIcons.strokeRoundedNote01;
  static const AppIconData dictionary = HugeIcons.strokeRoundedTranslate;
  static const AppIconData copy = HugeIcons.strokeRoundedCopy02;
  static const AppIconData sort = HugeIcons.strokeRoundedSorting01;
  static const AppIconData viewList = HugeIcons.strokeRoundedListView;
  static const AppIconData viewGrid = HugeIcons.strokeRoundedGridView;
  static const AppIconData viewSize = HugeIcons.strokeRoundedGridTable;
  static const AppIconData filters = HugeIcons.strokeRoundedFilter;
  static const AppIconData upload = HugeIcons.strokeRoundedUpload01;
  static const AppIconData folder = HugeIcons.strokeRoundedFolder01;

  // Reader ribbon and settings.
  static const AppIconData layout = HugeIcons.strokeRoundedLayout01;
  static const AppIconData theme = HugeIcons.strokeRoundedPalette;
  static const AppIconData font = HugeIcons.strokeRoundedTextFont;
  static const AppIconData fontIncrease = HugeIcons.strokeRoundedAddCircle;
  static const AppIconData fontDecrease = HugeIcons.strokeRoundedRemoveCircle;
  static const AppIconData fontDownload = HugeIcons.strokeRoundedDownload01;
  static const AppIconData zoomIn = HugeIcons.strokeRoundedZoomIn;
  static const AppIconData zoomOut = HugeIcons.strokeRoundedZoomOut;
  static const AppIconData fitWidth = HugeIcons.strokeRoundedHorizontalResize;
  static const AppIconData fitPage = HugeIcons.strokeRoundedFitToScreen;
  static const AppIconData contents = HugeIcons.strokeRoundedMenu01;
  static const AppIconData colorFill = HugeIcons.strokeRoundedPaintBucket;
  static const AppIconData tune = HugeIcons.strokeRoundedSlidersHorizontal;
  static const AppIconData settings = HugeIcons.strokeRoundedSettings01;
  static const AppIconData palette = HugeIcons.strokeRoundedPalette;
  static const AppIconData lightMode = HugeIcons.strokeRoundedSun01;
  static const AppIconData darkMode = HugeIcons.strokeRoundedMoon02;
  static const AppIconData systemMode = HugeIcons.strokeRoundedComputer;
  static const AppIconData rotate = HugeIcons.strokeRoundedRefresh01;
  static const AppIconData gestures = HugeIcons.strokeRoundedDragDropHorizontal;
  static const AppIconData brightness = HugeIcons.strokeRoundedContrast;
  static const AppIconData keepAwake = HugeIcons.strokeRoundedEye;
  static const AppIconData timer = HugeIcons.strokeRoundedTimer01;
  static const AppIconData battery = HugeIcons.strokeRoundedBatteryFull;
  static const AppIconData statusBar = HugeIcons.strokeRoundedAlignBottom;
  static const AppIconData preview = HugeIcons.strokeRoundedEye;
  static const AppIconData code = HugeIcons.strokeRoundedCode;

  // Debugging.
  static const AppIconData debug = HugeIcons.strokeRoundedBug01;
  static const AppIconData memory = HugeIcons.strokeRoundedCpu;
  static const AppIconData processor = HugeIcons.strokeRoundedCpuCharge;

  // Stats, metadata, and backup.
  static const AppIconData trending = HugeIcons.strokeRoundedTrendingUp;
  static const AppIconData graph = HugeIcons.strokeRoundedAnalyticsUp;
  static const AppIconData calendar = HugeIcons.strokeRoundedCalendar01;
  static const AppIconData clock = HugeIcons.strokeRoundedClock01;
  static const AppIconData archive = HugeIcons.strokeRoundedArchive01;
  static const AppIconData restore = HugeIcons.strokeRoundedArchiveRestore;
  static const AppIconData cloud = HugeIcons.strokeRoundedCloud;
  static const AppIconData cloudDownload = HugeIcons.strokeRoundedCloudDownload;
  static const AppIconData download = HugeIcons.strokeRoundedDownload01;
  static const AppIconData cloudOff = HugeIcons.strokeRoundedCloudOff;
  static const AppIconData sync = HugeIcons.strokeRoundedCloudSync;
  static const AppIconData wifi = HugeIcons.strokeRoundedWifi01;
  static const AppIconData mobileData = HugeIcons.strokeRoundedSignal;
  static const AppIconData storage = HugeIcons.strokeRoundedDatabase;

  // Read aloud.
  static const AppIconData headphones = HugeIcons.strokeRoundedHeadphones;
  static const AppIconData play = HugeIcons.strokeRoundedPlay;
  static const AppIconData pause = HugeIcons.strokeRoundedPause;
  static const AppIconData stop = HugeIcons.strokeRoundedStop;
  static const AppIconData skipPrevious = HugeIcons.strokeRoundedSkipBack;
  static const AppIconData skipNext = HugeIcons.strokeRoundedSkipForward;
  static const AppIconData voice = HugeIcons.strokeRoundedMic01;
  static const AppIconData volume = HugeIcons.strokeRoundedVolumeHigh;
  static const AppIconData speech = HugeIcons.strokeRoundedAudioWaveform;

  // Reading soundtrack.
  static const AppIconData music = HugeIcons.strokeRoundedMusicNote01;
  static const AppIconData key = HugeIcons.strokeRoundedKey01;
  static const AppIconData sparkles = HugeIcons.strokeRoundedSparkles;
}

/// Renders an [AppIcons] glyph, mirroring the subset of `Icon` used in this
/// app (`size` and `color`, both falling back to the ambient `IconTheme`).
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size, this.color});

  final AppIconData icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return HugeIcon(icon: icon, size: size, color: color);
  }
}
