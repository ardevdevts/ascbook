# Design System

This file records the visual rules for AscBook. Follow it when you add or change UI.

AscBook uses **Material 3** with **M3 Expressive** components. M3 Expressive is not in Flutter core yet, so the app uses the community `material_3_expressive` package (`^1.2.5`) on top of `material_ui`. The previous custom neutral/glass frontend is retired: do not reintroduce `AppSurfaces`, glass tokens, custom glass floating pills, or custom floating-surface recipes.

## Where the style lives

- `lib/main.dart` → `AscBookApp._scheme`, `_theme`, `_m3eTheme`, the `AppM3ETheme` wrapper in `MaterialApp.builder`, and the `AppStatusColors` extension. This is the single source of truth for colors, typography, and component themes.
- `lib/core/app_m3e_theme.dart` → `AppM3ETheme`, the only way to construct `M3ETheme`. `M3EResolvedTheme` projects `M3EThemeData.textTheme` onto Material `Theme` with only the 15 baseline styles, leaving emphasized styles with `fontFamily: null`; `AppM3ETheme` restores the Material 2025 text theme (including emphasized Google Sans styles) under every M3E projection, nested ones included.
- `lib/core/m3_surface.dart` → `M3Surface` (filled `M3ECard` wrapper), `M3Dialog` (M3 dialog shell for custom content), and `showM3Sheet` (`M3EBottomSheet.show`).
- `lib/core/m3_switch_tile.dart` → `M3SwitchTile`, an `M3EListItem` with a trailing `M3ESwitch`.
- `lib/core/app_status_colors.dart` → `AppStatusColors`, the fixed semantic colors for reading-status pills.
- `lib/core/app_icons.dart` → `AppIcons` and `AppIcon` (the `HugeIcon` wrapper), the only icon set the app uses (HugeIcons stroke-rounded via `hugeicons`).
- `lib/core/app_splash_mark.dart` → `AppSplashMark`, the rounded app icon mark shared by the native launch screens and the startup loader.
- `lib/features/reader/reader_chrome_style.dart` → `readerSheetTitleStyle` and the contrast-safe `readerMutedTextColor` / `readerMutedColorFor` helpers for reader chrome.

Do not hardcode colors, corner radii, borders, or shadows in screens when a theme value exists.

## Color

- The neutral palette uses `ColorScheme.fromSeed(seedColor: AppColors.accentForBrightness(brightness), dynamicSchemeVariant: DynamicSchemeVariant.neutral)` for light and dark. The accent is fixed and monochrome: white (`#FFFFFF`) in dark mode and near-black (`#0F0F0F`) in light mode. It is not user-selectable: there is no picker, swatch row, or hex input. `primary` uses the exact accent with a contrast-safe `onPrimary`.
- Selected/active fills use `AppColors.activeColor(scheme)` rather than the accent: a lighter neutral dark surface (`#2E2E30`) in dark mode and white in light mode. `primaryContainer` and `secondaryContainer` map to this active fill with `onSurface` content, so active items read as a lighter neutral surface than their background.
- Use Material 3 color roles from `Theme.of(context).colorScheme`: `primary`, `onPrimary`, `primaryContainer`, `secondaryContainer`, `surface`, `surfaceContainerLow`, `surfaceContainer`, `surfaceContainerHigh`, `surfaceContainerHighest`, `onSurface`, `onSurfaceVariant`, `outline`, `outlineVariant`, `error`, and `inverseSurface`.
- `surfaceTint` stays transparent; surfaces are tonal, not tinted by elevation.
- The neutral dark palette overrides the `surface*`, `onSurface*`, `outline*`, and `inverseSurface` roles to neutral near-black values. Tonal roles such as `secondaryContainer` and `onSecondaryContainer` map to the neutral active fill, so tonal app-bar buttons and active navigation indicators use a lighter surface instead of the accent color.
- Status pills use fixed semantic colors from `AppStatusColors` and never derive from the color scheme:

| Status | Light background / foreground | Dark background / foreground |
| --- | --- | --- |
| Unread | `#E8E8ED` / `#5C5C66` | `#282832` / `#A6A6B2` |
| Reading | `#DCE7F5` / `#27476E` | `#1E2F47` / `#A9C4E4` |
| Finished | `#DCF3E2` / `#1E6B38` | `#14311F` / `#7DDC9E` |
| Abandoned | `#FCE3E0` / `#A02A22` | `#3A1D1B` / `#F09A92` |

## Typography

- Typeface: `Google Sans` (`assets/fonts/GoogleSans.ttf`, OFL variable font, `wght` 400–700). Flutter drives the `wght` axis from `FontWeight`, so 400, 500, 600, and 700 render natively. The font ships a single upright face: italic runs use synthetic oblique, so pick a reader font with a real italic if designed italics matter. Both themes set `fontFamilyFallback: ['Roboto', 'Noto Sans']`.
- Material theme uses `Typography.material2025(colorScheme: scheme)`, which carries the 15 baseline and 15 emphasized M3 2025 type styles.
- M3 Expressive theme uses `M3ETypography.material3().apply(fontFamily: 'Google Sans', fontFamilyFallback: ...)`.
- Never construct `M3ETheme` directly; use `AppM3ETheme` (guarded by `test/typography_guard_test.dart`) so emphasized Material styles keep Google Sans even inside nested M3E theme overrides.
- The theme is the only place type sizes, weights, line heights, and tracking are defined. In screens:
  - Never pass `fontSize`, `fontWeight`, `height`, or `letterSpacing` to `textTheme.<role>?.copyWith(...)`. Switch to the role whose token matches, and only override `color` (or `fontFeatures` for tabular numbers).
  - Emphasis uses the emphasized roles: `headlineSmallEmphasized`, `titleLargeEmphasized`, `titleMediumEmphasized`, `titleSmallEmphasized`, `body*Emphasized`, `label*Emphasized`. Do not recreate emphasis with manual weights.
  - Sizes stay on the M3 scale: 11, 12, 14, 16, 22, 24, 28, 32, 36, 45, 57. No ad-hoc 12.5, 13, 15, 18, or 20.
- Role mapping: screen, sheet, and dialog titles `headlineSmallEmphasized` (24); secondary headers `titleLargeEmphasized` (22); card and section titles `titleMedium` or `titleMediumEmphasized` (16); body copy `bodyMedium` (14) and `bodySmall` (12); large intros `bodyLarge` (16); meta and captions `labelMedium` (12) and `labelSmall` (11).
- App bars: `M3EAppBar.top` renders its title with the M3E theme's baseline `titleLarge` (22, w400). Material's `appBarTheme` is not read by `M3EAppBar`; do not add a `titleTextStyle` weight override.
- Dialogs: `dialogTheme.titleTextStyle` is `headlineSmallEmphasized`; content is `bodyMedium`. Tabs: selected `titleSmallEmphasized`, unselected `titleSmall`. Popup and dropdown menus: `labelLarge`. Filled inputs: `bodyLarge` for input, hint, and resting label; `bodySmall` for the floating label. Tooltips: `bodySmall`. Chips: `labelLarge`. List tiles: `bodyLarge` title, `bodyMedium` subtitle. Snackbars: `bodyMedium`.
- Reader content is the exception: book text in `text_reader_screen.dart` and `markdown_view.dart` is user-configurable reading typography (default 17px at 1.55 line height, 0.7–2× scale, custom family, weight, and spacing), not UI chrome. The reading column caps at `fontSize * 34` (280–640px) for a comfortable measure.
- Reader chrome follows the theme tokens. Muted chrome text uses `readerMutedTextColor` and `readerMutedColorFor` from `lib/features/reader/reader_chrome_style.dart`, which guarantee at least 4.5:1 contrast against the active reader background.
- Numbers that change (stats, percentages, page counts, timers) use `FontFeature.tabularFigures()`.
- Accessibility: never clamp system text scaling; keep contrast at 4.5:1 for small text and 3:1 for large text.

## Shape and elevation

- Cards and panels: 16px radius, filled variant, no shadow.
- Dialogs: 28px radius, `surfaceContainerHigh`, elevation 3.
- Bottom sheets: 28px top radius, `surfaceContainerLow`, elevation 1, drag handle shown.
- Menus and popup menus: 16px radius, `surfaceContainer`, elevation 3.
- Buttons: M3 Expressive pill shape (`M3EButtonShape.round`); square shape is available for compact reader controls.
- Icon buttons: circular (`M3EIconButtonShapeVariant.round`).
- Chips: 8px radius.
- Inputs: Material 3 filled fields, 4px radius; `M3ETextField` uses the M3 Expressive field shape.
- Search bars: `M3ESearchBar` (M3 Expressive).
- Snack bars: 12px radius, floating, `inverseSurface`.
- Tooltips: 8px radius, `inverseSurface`.
- Dividers: `outlineVariant`, 1px.

## Motion

- Motion follows the Material 3 physics system (https://m3.material.io/styles/motion/overview/how-it-works): spatial springs move elements, and effects springs (no overshoot) animate opacity and color.
- Springs come from `M3Motion` in `lib/core/m3_motion.dart`, which maps the `material_3_expressive` `M3EMotion` tokens. Do not hardcode stiffness/damping values or use `Curves` + durations for new motion.
- Use the helpers in `lib/core/m3_motion.dart` instead of `AnimatedSlide`, `AnimatedOpacity`, or `AnimatedContainer` for custom animation: `SpringSlide` (movement, fractional like `AnimatedSlide` or `pixel: true`), `SpringFade` (opacity), `SpringScale` (scale), `SpringAnimated` (any animated double through a builder), and `SpringFadeThrough` (tab and content swaps: outgoing fades out, incoming fades in with a slight scale-up). Every helper takes `animate:`; pass `!MediaQuery.disableAnimationsOf(context)` so reduced motion snaps to the target.
- Speeds: `M3Motion.spatialFast` for small elements such as reader chrome bars and the selection toolbar; `M3Motion.spatialDefault` for partial-screen movement such as the read-aloud bar and swapped tab content; `effectsFast` for small-element opacity and `effectsDefault` for content opacity.
- Route transitions use the M3 fade-forwards builder on all platforms (set once in `main.dart`), and book covers fly from the library grid into the details screen through a `Hero` with `bookCoverHeroTag`.
- The reader page turn (galley) settles on springs: `kTurnSpring` for tap- and app-triggered turns, and `kPageTurnSpring` seeded with the release velocity for drags; catches mid-turn inherit the turn's velocity.
- Keep springs out of the reading surface itself: page content, pagination, and the PDF viewer never animate with springs; only chrome, overlays, and app screens do.

## Component mapping

Prefer M3 Expressive components for interactive chrome. Material 3 components are allowed when they are themed and no M3E equivalent fits.

| UI | Use |
| --- | --- |
| App bar | `M3EAppBar.top` |
| Floating bottom navigation (compact) | `LibraryCompactNavigationBar`: a 64dp full pill with live `Inspire.backdropBlur` and a translucent surface tint, built with `M3ETappable` and `M3Motion` springs, an active horizontal icon+label tonal pill, icon-only inactive destinations, paired with `LibraryFabMenu` beside it |
| Navigation rail (medium+) | `M3ENavigationRail` + `M3ENavigationRailDestination` |
| FAB menu | `LibraryFabMenu`: custom 64dp circle (matching the 64dp navigation bar height) on the fixed `AppColors` tokens (`surfaceHigh` surface, on-surface content, elevation 3), opening `surfaceHigh` stadium pills for Import folder and Add books |
| Cards and panels | `M3ECard(variant: M3ECardVariant.filled)` or `M3Surface` |
| Buttons | `M3EButton.filled`, `.tonal`, `.outlined`, `.text`, `.elevated`, `M3EButton.icon` |
| Icon buttons | `M3EIconButton` (`tonal` for app bar/back actions, `standard` for inline actions; `sm`/`xs` sizes) |
| Chips | `M3EChip` with the matching `M3EChipType` |
| Segmented buttons | `M3ESegmentedButton` / `M3ESegment` |
| Sliders | `M3ESlider(size: M3ESliderSize.s)` |
| Switches | `M3SwitchTile` (or `M3ESwitch` directly) |
| Progress | `M3EProgressIndicator.circular` / `.linear` |
| Tooltips | `M3ETooltip` |
| Search fields | `M3ESearchBar` |
| Text fields | `M3ETextField`; Material `TextField` only for the custom text-reader editor |
| Lists and settings rows | `M3EListItem`; Material `ListTile` is allowed for popup menu items and dense lists |
| Bottom sheets | `showM3Sheet` / `M3EBottomSheet.show` |
| Dialogs | `AlertDialog` or `M3Dialog` for custom content; keep dialog widths near 320–480px |
| Snack bars | Material `SnackBar` (themed) |
| Tabs | Material `TabBar` (themed) |
| Menus and dropdowns | Material `PopupMenuButton` / `DropdownButton` (themed); set `dropdownColor: scheme.surfaceContainerHigh` and `borderRadius: 16` |

## Navigation

- Navigation is responsive:
  - Compact windows (below 600px) use a floating 64dp full-pill `LibraryCompactNavigationBar` with three destinations: Library, Search, and Statistics. The floating pill is an app-specific treatment, not an official M3 navigation bar variant: 16px horizontal margin, 16px bottom gap above the system inset, 64px height, 44px round container radius, 3 elevation (no custom shadow or border), and active-only labels. The active destination is a 56px-high neutral pill inset 4px from the bar edges, with its icon and label side by side (16px inner inset, 4px gap, tightened only when a narrow screen needs the room); inactive destinations are 48px icon-only targets. The active pill absorbs the leftover outer gap while the spacing between destinations stays fixed. The label expands on a spatial spring, and the pill is capped at 264px wide. The bar keeps the same width and position on every tab: its width always reserves the 64px FAB slot plus 8px gap, so switching tabs never shifts the bar. The pill has a live blur behind it via `Inspire.backdropBlur` (uniform sigma 10) with a 88% `surfaceHigh` tint on top. Its colors come from the fixed custom tokens in `AppColors` (`lib/core/app_colors.dart`, Linear-inspired), not from the color scheme or dynamic color: `surfaceHigh` container, a neutral active pill filled with the lighter `AppColors.activeColor` surface and on-surface content, and muted inactive destinations. The blur is scoped to the pill's 64px-high bounds, clipped to its shape, and wrapped in a repaint boundary; `Inspire.warmUp()` preloads the shaders at app startup.
  - Medium and wider windows (600px and up) use `M3ENavigationRail` with the same three destinations: Library, Search, and Statistics. The rail is collapsed on medium/expanded windows (600–1199px) and expanded on large/extra-large windows (1200px and up). The bottom navigation bar is not shown when the rail is present.
- The `LibraryFabMenu` with Add books and Import folder stays available on Library, Search, and Statistics. On compact windows it sits beside the navigation pill, 8px to its right, with both centered as a group inside the 16px margins; on the rail layout it stays at the bottom-right of the content area. Its button and menu pills use the same fixed `AppColors` tokens as the pill (`surfaceHigh` surface, on-surface content, elevation 3), not dynamic color.
- A single Settings action in the app bar opens the Settings hub on every tab. The Settings hub contains Manage authors, Manage tags, Manage collections, Library storage, and About me in addition to the existing app settings.
- The floating compact navigation pill is the only floating navigation treatment; it floats over the scrolling tab content with no opaque background around it. There is no second floating navigation pill, no extra-options panel, and no More sheet.
- Library filtering and sorting share one fullscreen Filter & sort sheet, opened from the single Filter & sort action in the Library app bar. It uses the sheet card layout and has three tabs: Filter, Sort, and Display.
  - The Filter tab contains only Status and Format. Collections, tags, and authors are managed from Settings and book details instead.
  - The Sort tab contains Sort by. The Display tab contains list/grid view and size.

## Layout and spacing

- Screen content is centered with a maximum width of 760px. Use 20px horizontal padding, 16px top padding, and 32px bottom padding. Tab screens add 120px bottom clearance for the navigation bar on compact windows.
- Use 24px between sections, 12px between cards or panels, and 8px between rows.
- Library: 16px horizontal padding for the grid and list, 12px grid spacing, 8px between list rows, 120px bottom clearance. The continue-reading section uses the same 16px horizontal padding, with a 12px top / 10px bottom header gap and a divider between it and the main library section.
- Filter & sort sheet: same 16px horizontal padding, 24px title, 16px section headers with 16px top gaps, 56px cards with 16px inner padding, and 8px card gaps. A three-tab `TabBar` (Filter, Sort, and Display) sits below the title; each tab scrolls independently. Filter and sort cards use radio indicators and show counts; display actions use chevrons. The first card in each section uses an 8px bottom radius and the last card an 8px top radius; other corners are 16px.
- Navigation rail: 96px collapsed, 220px expanded. The rail draws a divider on its content edge.
- Floating bottom navigation: 16px horizontal margin and 16px bottom gap above the system inset; the pill is 64px high with a 44px full-pill radius, 3 elevation, live backdrop blur scoped to the pill shape with a 88% `surfaceHigh` tint (fixed `AppColors` tokens, no dynamic color), and active-only horizontal labels (active icon + label side by side in a 56px-high pill inset 4px from the bar edges with on-surface content; inactive icon-only 48px targets in muted neutrals). The bar is capped at 264px wide. The 64px FAB sits 8px to its right on every tab, and the pill + FAB group is centered within the 16px margins. The compact Scaffold extends its body behind the bar so content scrolls through the surrounding transparent area instead of ending at a solid bottom dock; tab content keeps its 120px bottom clearance.
- Settings hub uses the 760px centered shell with 16px horizontal padding, 8px top padding, and 32px bottom padding. A search field sits at the top, followed by grouped sections (Appearance, Reader, Library, Backup & sync, System) with 20px between sections. Each section has a `labelMediumEmphasized` `onSurfaceVariant` header above one filled `surfaceContainerHigh` card (16px radius) of flat rows separated by dividers: 24px primary icon, title, muted `bodySmall` description, and a trailing chevron. Searching filters entries and hides sections with no matches. The hub includes Manage authors, Manage tags, Manage collections, Library storage, and About me.
- Settings category screens use the 760px centered shell with 16px horizontal padding, 16px top padding, and 32px bottom padding. Section headers sit flush with the content edge; grouped panels use filled cards with 16px radius and `surfaceContainerHigh`.
- Stats, dictionary, about, and detail screens use the 760px centered shell with 20px horizontal padding.
- Reader chrome: the top bar, bottom bar, and TTS bar use the reader theme colors, not the app theme colors. They are docked full-width bars flush with the screen edges, with the reader background fill and reader foreground colors, no corner radius, border, or shadow. The top bar uses `M3EAppBar.top` with a centered `titleLarge` w600 title and tonal circular `M3EIconButton` actions; the bottom bar and TTS bar are docked reader-themed bars with a 1px reader-foreground hairline divider. The status bar is a flat full-width strip with no radius, border, or shadow so it blends with the reader. Reader content keeps its reader theme colors, fills the area under the overlay top bar, and adds bottom padding for the status bar and TTS bar. Do not use floating titlebars or docks in the reader.
- Reader bottom bar: 16px horizontal padding and 8px vertical padding, with an 8px gap between the page navigation row and the quick action row. Quick actions are four equal-width `M3EButton.text` medium square buttons (56px height, 16px radius, reader-foreground 8% fill, 24px icon, 4px icon-label gap, `labelMedium` label) with 8px gaps; the More action matches the same surface and target size. Page navigation icon buttons keep their 48px targets, and the page label target is at least 48px high.
- Reader navigation screen: 16px horizontal padding, `M3ECard` panels with 16px radius and `surfaceContainerHigh`, 48px contents rows, and 16px note cards with 8px gaps.
- Reader sheets (theme, layout, font, status bar, speech, and search) follow the sheet card layout: 24px title, 16px section headers, 16px-radius `surfaceContainerHigh` cards, and 8px gaps.
- Reader selection toolbar uses `M3Surface` with a 16px radius and standard `M3EIconButton` actions.

## Splash and startup

- The native launch screens and the startup loader share one brand mark: the rounded app icon tile (`assets/icon/splash_mark.png`, 18% corner radius) generated from `assets/icon/app_icon.png` by `tool/generate_app_icons.py`. The mark renders at 96dp/pt on every platform. Android 12+ wraps the bitmap in a 16dp inset so the circular system mask keeps the artwork inside the safe circle.
- Launch backgrounds use the fixed monochrome palette surfaces: `#FAF9F9` in light and the app's neutral dark surface `#0F0F0F` in dark, matching the Flutter `surface` so the handoff to the first frame has no color flash.
- The startup loader (`_LibraryLoading` in `library_screen.dart`) centers `AppSplashMark`, the app title in `headlineSmallEmphasized`, the loading status in `bodyMedium` with `onSurfaceVariant`, and an `M3EProgressIndicator.linear` with a 4px stroke. Use 24px between sections and 8px between the title and status.

## Screen rules

- Use `Theme.of(context).colorScheme`, `textTheme`, and `AppStatusColors.of(context)`. Do not add local `BorderRadius` or `OutlineInputBorder` overrides except for special cases like the reader editor.
- Use M3E components for new interactive chrome. Do not add new custom glass, blur, or floating-surface recipes.
- Every pushed screen uses `AppBackButton` (a tonal circular `M3EIconButton`) as the app bar leading action. `M3EAppBar.top` does not imply a leading button by default, so pass it explicitly.
- Dialogs use `AlertDialog` / `M3Dialog` and inherit the theme. Custom dialog content uses `M3Dialog`. Keep dialog content widths near 320–480px.
- Bottom sheets use `showM3Sheet` from `lib/core/m3_surface.dart` so they get the M3 Expressive sheet treatment. The Filter & sort sheet opens fullscreen.
- Reader drawers (theme/layout/font/status bar/TTS sheets in `reader_ribbon.dart`/`reader_tts_bar.dart`), the contents screen (`ReaderNavigationScreen`), the stats drawer, the book-actions sheet, Filter & sort sheet, dictionary lookup sheet, reader search sheet, and highlight color picker use `AppDrawerTheme` (`lib/core/app_drawer_theme.dart`): the fixed `AppColors` palette remapped onto both the Material and M3E schemes (`surface` sheet, `surfaceHigh` cards, monochrome accent content, neutral active fills for selected states), independent of dynamic color. Sheets passed through `showM3Sheet` also pass `appDrawerBottomSheetTheme(context)` so the sheet container and drag handle use the same tokens (no seam). `M3Dialog` (`lib/core/m3_surface.dart`) uses the same surface token and wraps its content in `AppDrawerTheme`.
- Dropdown popups (`DropdownButton`, `DropdownButtonFormField`) must set `dropdownColor` to `scheme.surfaceContainerHigh` and `borderRadius` to 16, because `ThemeData` does not style those popups.
- Reader chrome (`reader_ribbon.dart` top/bottom/status bars and `reader_tts_bar.dart`) uses the reader theme colors, not the app theme colors, and is docked rather than floating.
- Library filtering and sorting live in the Filter & sort sheet (`_openLibraryOptionsSheet` in `library_screen.dart`), opened from the single Filter & sort action in the Library app bar.
  - The sheet has three tabs: Filter, Sort, and Display.
  - The Filter tab has only Status and Format. One filter is active at a time; selecting a filter clears the other. Search combines with the active filter.
  - The active filter shows its name and a Clear button above the books. The sheet also shows Clear in its title row while a filter is active.
  - The Sort tab contains Sort by. The Display tab contains list/grid view and size.
- Navigation:
  - Three real tabs: Library, Search, and Statistics. Compact windows use the floating bottom navigation pill with active-only horizontal labels; medium and wider windows use the navigation rail. The FAB menu follows the Navigation section above.
  - Inside the Library tab, a fixed header holds a horizontally scrollable row of underline tabs switching between Books, Tags, Collections, Series, and Authors: selected tab is bright with an exact-accent underline, unselected tabs are muted text with no background. The header sits on `LibraryHeaderBackdrop` (`library_header_backdrop.dart`): a flat `surfaceHigh` block, one step lighter than the content panel below it, with no gradient or blur. The app bar is transparent over this backdrop, the tab row lets it show through, and the library content below the tabs is a `surface` panel with 24px rounded top corners. The backdrop extends 24px behind the panel's rounded corners. The four browse tabs are standalone widgets (`TagsBrowseScreen`, `CollectionsBrowseScreen`, `SeriesBrowseScreen`, `AuthorsBrowseScreen` in `library_browse_screens.dart`) that load their own data and list entries as 56px filled cards with book counts; they never filter the books list. Non-empty tabs show their entry count inside the pill label.
  - Search is a dedicated tab with a search field and results list.
  - Statistics is embedded in its tab without a nested Scaffold, and its most-read books open the book.
  - A single Settings action in the app bar opens the Settings hub on every tab. The hub hosts Manage authors, Manage tags, Manage collections, Library storage, and About me; there is no More sheet.
- The Library app bar is transparent over the header backdrop and shows a large left-aligned `primary` Library title, flat ghost icon actions (Drive sync, Filter & sort when the library has books, and Settings) at the top right. Search and Statistics use the `surfaceHigh` app bar with Drive sync and Settings.
- Book cards and rows expose a visible three-dot actions button with the Book actions tooltip; long-press and secondary-click open the same actions drawer: an M3 Expressive bottom sheet (`showM3Sheet`, no title) with one 56px sheet card per action (details, download for cloud-only books, edit metadata, change status, add to collection, add tag, add author, Drive sync toggle, and remove), following the sheet card layout. Dangerous actions such as Remove book render their icon and label in `scheme.error`.
- Book cards use `M3ECard(variant: filled)` with a 14px cover radius. Book list rows use `M3ECard(variant: filled)` with a 16px radius. The actions button is `M3EIconButton`.
- Status pills use fixed semantic colors only (`AppStatusColors`): reading = muted blue, finished = green, abandoned = red, unread = neutral gray. These stay stable regardless of the app theme. Do not derive pill colors from the color scheme.

## Icons

- The app uses **HugeIcons stroke-rounded** from the `hugeicons` package.
- All icons go through `AppIcons` in `lib/core/app_icons.dart` and are rendered with `AppIcon` (HugeIcons paths are SVG data, not font glyphs, so `Icon` cannot render them). Never use `Icons.*`, `HugeIcons.*`, or another icon family directly in widgets or screens.
- Add a new icon by adding a constant in `AppIcons` that maps to a `HugeIcons.strokeRounded<name>` value, and render it with `AppIcon`.
- Keep the stroke-rounded style for consistency; do not mix other icon styles or families unless the design explicitly calls for it.
- Keep small icons (for example 16–20px in the reader ribbon) readable.
- Navigation icons: `library`, `search`, `graph`. Settings action: `settings`. Filter & sort action: `tune`. Filter and sort radio cards: `radioSelected`, `radioUnselected`. FAB menu: `add`, `folder`. Settings management cards: `authors`, `tags`, `collections`, `storage`, `info`.

## Verification

- Run `flutter analyze` when you change UI. It must show no errors.
- Per `AGENTS.md`, leave app launches and visual/UI checks to the user. Run non-GUI checks and report their results.
- When verifying visually, check light and dark modes with the fixed monochrome accent, the floating M3E navigation pill with live blur and its lighter neutral active fill, active-only horizontal labels, and the FAB beside it on compact widths (including scrolling content behind the pill), the navigation rail on medium and wider widths, the fullscreen Filter & sort sheet with its Filter, Sort, and Display tabs and card layout, the FAB menu, the Settings hub and its management dialogs, cards, buttons, dialogs, sheets, and reader chrome.
