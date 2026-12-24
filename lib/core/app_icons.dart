import 'package:flutter/widgets.dart' show IconData;
import 'package:picons/picons.dart';

/// App-wide icon set (Phosphor Regular).
///
/// Use these constants instead of `PiconsRegular.*` directly so the whole app
/// can change icon family from one place.
abstract final class AppIcons {
  // Navigation and chevrons.
  static const IconData sidebar = PiconsRegular.sidebarSimple;
  static const IconData back = PiconsRegular.arrowLeft;
  static const IconData chevronLeft = PiconsRegular.caretLeft;
  static const IconData chevronRight = PiconsRegular.caretRight;
  static const IconData chevronDown = PiconsRegular.caretDown;
  static const IconData unfoldMore = PiconsRegular.caretUpDown;
  static const IconData unfoldLess = PiconsRegular.arrowsInSimple;

  // Common actions.
  static const IconData close = PiconsRegular.x;
  static const IconData clear = PiconsRegular.x;
  static const IconData add = PiconsRegular.plus;
  static const IconData check = PiconsRegular.check;
  static const IconData checkCircle = PiconsRegular.checkCircle;
  static const IconData more = PiconsRegular.dotsThreeVertical;
  static const IconData edit = PiconsRegular.pencilSimple;
  static const IconData delete = PiconsRegular.trash;
  static const IconData search = PiconsRegular.magnifyingGlass;
  static const IconData searchOff = PiconsRegular.magnifyingGlass;
  static const IconData externalLink = PiconsRegular.arrowSquareOut;
  static const IconData info = PiconsRegular.info;
  static const IconData warning = PiconsRegular.warning;
  static const IconData lock = PiconsRegular.lock;
  static const IconData lockOpen = PiconsRegular.lockOpen;

  // Library, books, and sidebar sections.
  static const IconData library = PiconsRegular.books;
  static const IconData statusUnread = PiconsRegular.circle;
  static const IconData statusReading = PiconsRegular.bookOpen;
  static const IconData statusFinished = PiconsRegular.checkCircle;
  static const IconData statusAbandoned = PiconsRegular.xCircle;
  static const IconData formatEpub = PiconsRegular.bookOpenText;
  static const IconData formatPdf = PiconsRegular.filePdf;
  static const IconData formatText = PiconsRegular.fileText;
  static const IconData tags = PiconsRegular.tag;
  static const IconData authors = PiconsRegular.users;
  static const IconData book = PiconsRegular.bookOpen;
  static const IconData collections = PiconsRegular.stack;
  static const IconData bookmark = PiconsRegular.bookmarkSimple;
  static const IconData bookmarkAdd = PiconsRegular.bookmark;
  static const IconData highlight = PiconsRegular.highlighter;
  static const IconData note = PiconsRegular.notePencil;
  static const IconData dictionary = PiconsRegular.translate;
  static const IconData copy = PiconsRegular.copy;
  static const IconData sort = PiconsRegular.arrowsDownUp;
  static const IconData viewList = PiconsRegular.list;
  static const IconData viewGrid = PiconsRegular.squaresFour;
  static const IconData viewSize = PiconsRegular.gridFour;
  static const IconData filters = PiconsRegular.funnel;
  static const IconData upload = PiconsRegular.uploadSimple;
  static const IconData folder = PiconsRegular.folderOpen;

  // Reader ribbon and settings.
  static const IconData layout = PiconsRegular.rows;
  static const IconData theme = PiconsRegular.palette;
  static const IconData font = PiconsRegular.textAa;
  static const IconData fontIncrease = PiconsRegular.plusCircle;
  static const IconData fontDecrease = PiconsRegular.minusCircle;
  static const IconData fontDownload = PiconsRegular.downloadSimple;
  static const IconData zoomIn = PiconsRegular.magnifyingGlassPlus;
  static const IconData zoomOut = PiconsRegular.magnifyingGlassMinus;
  static const IconData fitWidth = PiconsRegular.arrowsLeftRight;
  static const IconData fitPage = PiconsRegular.cornersOut;
  static const IconData contents = PiconsRegular.listBullets;
  static const IconData colorFill = PiconsRegular.paintBucket;
  static const IconData tune = PiconsRegular.slidersHorizontal;
  static const IconData settings = PiconsRegular.gear;
  static const IconData palette = PiconsRegular.swatches;
  static const IconData lightMode = PiconsRegular.sun;
  static const IconData darkMode = PiconsRegular.moon;
  static const IconData systemMode = PiconsRegular.monitor;
  static const IconData rotate = PiconsRegular.arrowClockwise;
  static const IconData brightness = PiconsRegular.sunDim;
  static const IconData keepAwake = PiconsRegular.eye;
  static const IconData timer = PiconsRegular.timer;
  static const IconData battery = PiconsRegular.batteryMedium;
  static const IconData statusBar = PiconsRegular.arrowLineDown;
  static const IconData preview = PiconsRegular.eye;
  static const IconData code = PiconsRegular.code;

  // Debugging.
  static const IconData debug = PiconsRegular.bug;
  static const IconData memory = PiconsRegular.memory;
  static const IconData processor = PiconsRegular.cpu;

  // Stats, metadata, and backup.
  static const IconData trending = PiconsRegular.trendUp;
  static const IconData graph = PiconsRegular.chartLine;
  static const IconData calendar = PiconsRegular.calendar;
  static const IconData clock = PiconsRegular.clock;
  static const IconData archive = PiconsRegular.archive;
  static const IconData restore = PiconsRegular.arrowCounterClockwise;
  static const IconData cloud = PiconsRegular.cloud;
  static const IconData cloudDownload = PiconsRegular.cloudArrowDown;
  static const IconData download = PiconsRegular.downloadSimple;
  static const IconData cloudOff = PiconsRegular.cloudSlash;
  static const IconData sync = PiconsRegular.arrowsClockwise;
  static const IconData wifi = PiconsRegular.wifiHigh;
  static const IconData mobileData = PiconsRegular.cellSignalHigh;
  static const IconData storage = PiconsRegular.database;

  // Read aloud.
  static const IconData headphones = PiconsRegular.headphones;
  static const IconData play = PiconsRegular.play;
  static const IconData pause = PiconsRegular.pause;
  static const IconData stop = PiconsRegular.stop;
  static const IconData skipPrevious = PiconsRegular.skipBack;
  static const IconData skipNext = PiconsRegular.skipForward;
  static const IconData voice = PiconsRegular.microphone;
  static const IconData volume = PiconsRegular.speakerHigh;
  static const IconData speech = PiconsRegular.waveform;
}
