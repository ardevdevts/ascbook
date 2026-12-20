import 'package:flutter/widgets.dart' show IconData;
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// App-wide icon set (Lucide regular weight).
///
/// Use these constants instead of `Icons.*` so the whole app can change icon
/// family from one place.
abstract final class AppIcons {
  // Navigation and chevrons.
  static const IconData sidebar = LucideIcons.panelLeft;
  static const IconData back = LucideIcons.arrowLeft;
  static const IconData chevronLeft = LucideIcons.chevronLeft;
  static const IconData chevronRight = LucideIcons.chevronRight;
  static const IconData chevronDown = LucideIcons.chevronDown;

  // Common actions.
  static const IconData close = LucideIcons.x;
  static const IconData clear = LucideIcons.x;
  static const IconData add = LucideIcons.plus;
  static const IconData check = LucideIcons.check;
  static const IconData checkCircle = LucideIcons.circleCheck;
  static const IconData more = LucideIcons.ellipsisVertical;
  static const IconData edit = LucideIcons.pencil;
  static const IconData delete = LucideIcons.trash2;
  static const IconData search = LucideIcons.search;
  static const IconData searchOff = LucideIcons.searchX;
  static const IconData externalLink = LucideIcons.externalLink;
  static const IconData info = LucideIcons.info;
  static const IconData warning = LucideIcons.triangleAlert;
  static const IconData lock = LucideIcons.lock;
  static const IconData lockOpen = LucideIcons.lockOpen;

  // Library, books, and sidebar sections.
  static const IconData library = LucideIcons.libraryBig;
  static const IconData statusUnread = LucideIcons.circle;
  static const IconData statusReading = LucideIcons.bookOpenText;
  static const IconData statusFinished = LucideIcons.circleCheck;
  static const IconData statusAbandoned = LucideIcons.circleX;
  static const IconData formatEpub = LucideIcons.bookOpen;
  static const IconData formatPdf = LucideIcons.fileText;
  static const IconData formatText = LucideIcons.notebookText;
  static const IconData tags = LucideIcons.tag;
  static const IconData authors = LucideIcons.users;
  static const IconData book = LucideIcons.bookOpen;
  static const IconData collections = LucideIcons.library;
  static const IconData bookmark = LucideIcons.bookmark;
  static const IconData bookmarkAdd = LucideIcons.bookmarkPlus;
  static const IconData highlight = LucideIcons.highlighter;
  static const IconData note = LucideIcons.notebookPen;
  static const IconData dictionary = LucideIcons.bookOpenText;
  static const IconData copy = LucideIcons.copy;
  static const IconData sort = LucideIcons.arrowUpDown;
  static const IconData viewList = LucideIcons.list;
  static const IconData viewGrid = LucideIcons.layoutGrid;
  static const IconData viewSize = LucideIcons.layoutGrid;
  static const IconData filters = LucideIcons.listFilter;
  static const IconData upload = LucideIcons.fileUp;
  static const IconData folder = LucideIcons.folderOpen;

  // Reader ribbon and settings.
  static const IconData layout = LucideIcons.rows3;
  static const IconData theme = LucideIcons.palette;
  static const IconData font = LucideIcons.type;
  static const IconData fontIncrease = LucideIcons.aArrowUp;
  static const IconData fontDecrease = LucideIcons.aArrowDown;
  static const IconData fontDownload = LucideIcons.download;
  static const IconData zoomIn = LucideIcons.zoomIn;
  static const IconData zoomOut = LucideIcons.zoomOut;
  static const IconData fitWidth = LucideIcons.moveHorizontal;
  static const IconData fitPage = LucideIcons.scan;
  static const IconData contents = LucideIcons.tableOfContents;
  static const IconData colorFill = LucideIcons.paintBucket;
  static const IconData tune = LucideIcons.slidersHorizontal;
  static const IconData palette = LucideIcons.swatchBook;
  static const IconData lightMode = LucideIcons.sun;
  static const IconData darkMode = LucideIcons.moon;
  static const IconData systemMode = LucideIcons.monitor;
  static const IconData rotate = LucideIcons.rotateCcw;
  static const IconData brightness = LucideIcons.sunMedium;
  static const IconData keepAwake = LucideIcons.eye;
  static const IconData timer = LucideIcons.timer;
  static const IconData battery = LucideIcons.batteryMedium;
  static const IconData statusBar = LucideIcons.panelBottomOpen;
  static const IconData preview = LucideIcons.eye;
  static const IconData code = LucideIcons.code;

  // Debugging.
  static const IconData debug = LucideIcons.bug;
  static const IconData memory = LucideIcons.memoryStick;
  static const IconData processor = LucideIcons.cpu;

  // Stats, metadata, and backup.
  static const IconData trending = LucideIcons.trendingUp;
  static const IconData graph = LucideIcons.chartLine;
  static const IconData calendar = LucideIcons.calendar;
  static const IconData clock = LucideIcons.clock;
  static const IconData archive = LucideIcons.archive;
  static const IconData restore = LucideIcons.archiveRestore;
  static const IconData cloud = LucideIcons.cloud;
  static const IconData sync = LucideIcons.refreshCw;

  // Read aloud.
  static const IconData headphones = LucideIcons.headphones;
  static const IconData play = LucideIcons.play;
  static const IconData pause = LucideIcons.pause;
  static const IconData stop = LucideIcons.square;
  static const IconData skipPrevious = LucideIcons.skipBack;
  static const IconData skipNext = LucideIcons.skipForward;
  static const IconData voice = LucideIcons.micVocal;
  static const IconData volume = LucideIcons.volume2;
  static const IconData speech = LucideIcons.audioLines;
}
