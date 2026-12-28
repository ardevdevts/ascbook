import 'package:flutter/widgets.dart' show IconData;
import 'package:material_symbols_icons/symbols.dart';

/// App-wide icon set (Material Symbols Rounded).
///
/// Use these constants instead of `Symbols.*` directly so the whole app can
/// change icon family or style from one place.
abstract final class AppIcons {
  // Navigation and chevrons.
  static const IconData back = Symbols.arrow_back_rounded;
  static const IconData chevronLeft = Symbols.chevron_left_rounded;
  static const IconData chevronRight = Symbols.chevron_right_rounded;
  static const IconData chevronDown = Symbols.expand_more_rounded;

  // Common actions.
  static const IconData close = Symbols.close_rounded;
  static const IconData clear = Symbols.close_rounded;
  static const IconData add = Symbols.add_rounded;
  static const IconData check = Symbols.check_rounded;
  static const IconData checkCircle = Symbols.check_circle_rounded;
  static const IconData radioUnselected =
      Symbols.radio_button_unchecked_rounded;
  static const IconData radioSelected = Symbols.radio_button_checked_rounded;
  static const IconData more = Symbols.more_vert_rounded;
  static const IconData edit = Symbols.edit_rounded;
  static const IconData delete = Symbols.delete_rounded;
  static const IconData search = Symbols.search_rounded;
  static const IconData searchOff = Symbols.search_off_rounded;
  static const IconData externalLink = Symbols.open_in_new_rounded;
  static const IconData info = Symbols.info_rounded;
  static const IconData warning = Symbols.warning_rounded;
  static const IconData lock = Symbols.lock_rounded;
  static const IconData lockOpen = Symbols.lock_open_rounded;

  // Library, books, and sidebar sections.
  static const IconData library = Symbols.book_rounded;
  static const IconData statusUnread = Symbols.circle_rounded;
  static const IconData statusReading = Symbols.auto_stories_rounded;
  static const IconData statusFinished = Symbols.check_circle_rounded;
  static const IconData statusAbandoned = Symbols.cancel_rounded;
  static const IconData formatEpub = Symbols.menu_book_rounded;
  static const IconData formatPdf = Symbols.picture_as_pdf_rounded;
  static const IconData formatText = Symbols.description_rounded;
  static const IconData tags = Symbols.sell_rounded;
  static const IconData authors = Symbols.group_rounded;
  static const IconData book = Symbols.menu_book_rounded;
  static const IconData collections = Symbols.collections_bookmark_rounded;
  static const IconData series = Symbols.stacks_rounded;
  static const IconData bookmark = Symbols.bookmark_rounded;
  static const IconData bookmarkAdd = Symbols.bookmark_add_rounded;
  static const IconData highlight = Symbols.format_ink_highlighter_rounded;
  static const IconData note = Symbols.edit_note_rounded;
  static const IconData dictionary = Symbols.translate_rounded;
  static const IconData copy = Symbols.content_copy_rounded;
  static const IconData sort = Symbols.sort_rounded;
  static const IconData viewList = Symbols.view_list_rounded;
  static const IconData viewGrid = Symbols.grid_view_rounded;
  static const IconData viewSize = Symbols.grid_4x4_rounded;
  static const IconData filters = Symbols.filter_alt_rounded;
  static const IconData upload = Symbols.upload_rounded;
  static const IconData folder = Symbols.folder_open_rounded;

  // Reader ribbon and settings.
  static const IconData layout = Symbols.view_agenda_rounded;
  static const IconData theme = Symbols.palette_rounded;
  static const IconData font = Symbols.format_size_rounded;
  static const IconData fontIncrease = Symbols.add_circle_rounded;
  static const IconData fontDecrease = Symbols.remove_circle_rounded;
  static const IconData fontDownload = Symbols.font_download_rounded;
  static const IconData zoomIn = Symbols.zoom_in_rounded;
  static const IconData zoomOut = Symbols.zoom_out_rounded;
  static const IconData fitWidth = Symbols.swap_horiz_rounded;
  static const IconData fitPage = Symbols.fit_screen_rounded;
  static const IconData contents = Symbols.toc_rounded;
  static const IconData colorFill = Symbols.format_color_fill_rounded;
  static const IconData tune = Symbols.tune_rounded;
  static const IconData settings = Symbols.settings_rounded;
  static const IconData palette = Symbols.palette_rounded;
  static const IconData lightMode = Symbols.light_mode_rounded;
  static const IconData darkMode = Symbols.dark_mode_rounded;
  static const IconData systemMode = Symbols.computer_rounded;
  static const IconData rotate = Symbols.refresh_rounded;
  static const IconData brightness = Symbols.brightness_6_rounded;
  static const IconData keepAwake = Symbols.visibility_rounded;
  static const IconData timer = Symbols.timer_rounded;
  static const IconData battery = Symbols.battery_5_bar_rounded;
  static const IconData statusBar = Symbols.vertical_align_bottom_rounded;
  static const IconData preview = Symbols.visibility_rounded;
  static const IconData code = Symbols.code_rounded;

  // Debugging.
  static const IconData debug = Symbols.bug_report_rounded;
  static const IconData memory = Symbols.memory_rounded;
  static const IconData processor = Symbols.memory_alt_rounded;

  // Stats, metadata, and backup.
  static const IconData trending = Symbols.trending_up_rounded;
  static const IconData graph = Symbols.show_chart_rounded;
  static const IconData calendar = Symbols.calendar_month_rounded;
  static const IconData clock = Symbols.schedule_rounded;
  static const IconData archive = Symbols.archive_rounded;
  static const IconData restore = Symbols.restore_rounded;
  static const IconData cloud = Symbols.cloud_rounded;
  static const IconData cloudDownload = Symbols.cloud_download_rounded;
  static const IconData download = Symbols.download_rounded;
  static const IconData cloudOff = Symbols.cloud_off_rounded;
  static const IconData sync = Symbols.sync_rounded;
  static const IconData wifi = Symbols.wifi_rounded;
  static const IconData mobileData = Symbols.signal_cellular_alt_rounded;
  static const IconData storage = Symbols.storage_rounded;

  // Read aloud.
  static const IconData headphones = Symbols.headphones_rounded;
  static const IconData play = Symbols.play_arrow_rounded;
  static const IconData pause = Symbols.pause_rounded;
  static const IconData stop = Symbols.stop_rounded;
  static const IconData skipPrevious = Symbols.skip_previous_rounded;
  static const IconData skipNext = Symbols.skip_next_rounded;
  static const IconData voice = Symbols.mic_rounded;
  static const IconData volume = Symbols.volume_up_rounded;
  static const IconData speech = Symbols.graphic_eq_rounded;
}
