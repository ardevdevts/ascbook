# Design System

This file records the visual rules for AscBook. Follow it when you add or change UI.

AscBook uses **Material 3** with **M3 Expressive** components. M3 Expressive is not in Flutter core yet, so the app uses the community `material_3_expressive` package (`^1.2.5`) on top of `material_ui`. The previous custom neutral/glass frontend is retired: do not reintroduce `AppSurfaces`, glass tokens, custom glass floating pills, or custom floating-surface recipes.

## Where the style lives

- `lib/main.dart` → `AscBookApp._scheme`, `_theme`, `_m3eTheme`, the `AppM3ETheme` wrapper in `MaterialApp.builder`, and the `AppStatusColors` extension. This is the single source of truth for colors, typography, and component themes.
- `lib/core/app_m3e_theme.dart` → `AppM3ETheme`, the only way to construct `M3ETheme`. `M3EResolvedTheme` projects `M3EThemeData.textTheme` onto Material `Theme` with only the 15 baseline styles, leaving emphasized styles with `fontFamily: null`; `AppM3ETheme` restores the Material 2025 text theme (including emphasized Google Sans styles) under every M3E projection, nested ones included.
- `lib/core/m3_surface.dart` → `M3Surface` (filled `M3ECard` wrapper), `M3Dialog` (M3 dialog shell for custom content), and `showM3Sheet` (`M3EBottomSheet.show`).
- `lib/core/m3_switch_tile.dart` → `M3SwitchTile`, an `M3EListItem` with a trailing `M3ESwitch`.
- `lib/core/app_status_colors.dart` → `AppStatusColors`, the fixed semantic colors for reading-status pills.
- `lib/core/app_icons.dart` → `AppIcons`, the only icon set the app uses (Material Symbols Rounded via `material_symbols_icons`).
- `lib/features/reader/reader_chrome_style.dart` → `readerSheetTitleStyle` and the contrast-safe `readerMutedTextColor` / `readerMutedColorFor` helpers for reader chrome.

Do not hardcode colors, corner radii, borders, or shadows in screens when a theme value exists.

## Color

- The default scheme is `ColorScheme.fromSeed(seedColor: 0xFF5B4A8A)` for light and dark. When dynamic color is enabled, the platform scheme is harmonized with `dynamicScheme.harmonized()`.
- Use Material 3 color roles from `Theme.of(context).colorScheme`: `primary`, `onPrimary`, `primaryContainer`, `secondaryContainer`, `surface`, `surfaceContainerLow`, `surfaceContainer`, `surfaceContainerHigh`, `surfaceContainerHighest`, `onSurface`, `onSurfaceVariant`, `outline`, `outlineVariant`, `error`, and `inverseSurface`.
- `surfaceTint` stays transparent; surfaces are tonal, not tinted by elevation.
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
| Floating bottom navigation (compact) | `M3ENavigationBar` + `M3ENavigationBarDestination` in an asymmetric rounded floating wrapper |
| Navigation rail (medium+) | `M3ENavigationRail` + `M3ENavigationRailDestination` |
| FAB menu | `M3EFabMenu` |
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
  - Compact windows (below 600px) use a floating rounded `M3ENavigationBar` with three destinations: Library, Search, and More. The floating wrapper is an app-specific treatment, not an official M3 navigation bar variant: 16px horizontal margin, 4px bottom gap above the system inset, flexible small size at 80px height with 14px vertical inner padding, asymmetric rounded container (8px top radius, 24px bottom radius), and elevation 3.
  - Medium and wider windows (600px and up) use `M3ENavigationRail` with the same three destinations: Library, Search, and More. The rail is collapsed on medium/expanded windows (600–1199px) and expanded on large/extra-large windows (1200px and up). The bottom navigation bar is not shown when the rail is present.
- The Library tab shows `M3EFabMenu` with Add books and Import folder. The FAB menu is hidden on other tabs and stays inside the content area.
- More opens an `M3EBottomSheet` fullscreen, containing the Library, Search, and Statistics destinations plus Manage authors, Manage tags, Manage collections, Library storage, Settings, and About me. The sheet uses a large More title, section headers, and compact 16px-padded cards.
- The floating compact navigation bar is the only floating navigation treatment; it floats over the scrolling tab content with no opaque background around it. There is no separate floating navigation pill, no extra-options panel, and no custom FAB menu.
- Library filtering and sorting share one fullscreen Filter & sort sheet, opened from the single Filter & sort action in the Library app bar. It uses the same card layout as the More sheet and has three tabs: Filter, Sort, and Display.
  - The Filter tab contains only Status and Format. Collections, tags, and authors are managed from the More sheet and book details instead.
  - The Sort tab contains Sort by. The Display tab contains list/grid view and size.

## Layout and spacing

- Screen content is centered with a maximum width of 760px. Use 20px horizontal padding, 16px top padding, and 32px bottom padding. Tab screens add 120px bottom clearance for the navigation bar on compact windows.
- Use 24px between sections, 12px between cards or panels, and 8px between rows.
- Library: 16px horizontal padding for the grid and list, 12px grid spacing, 8px between list rows, 120px bottom clearance. The continue-reading section uses the same 16px horizontal padding, with a 12px top / 10px bottom header gap and a divider between it and the main library section.
- Filter & sort sheet: same 16px horizontal padding, 24px title, 16px section headers with 16px top gaps, 56px cards with 16px inner padding, and 8px card gaps as the More sheet. A three-tab `TabBar` (Filter, Sort, and Display) sits below the title; each tab scrolls independently. Filter and sort cards use radio indicators and show counts; display actions use chevrons. The first card in each section uses an 8px bottom radius and the last card an 8px top radius; other corners are 16px.
- Navigation rail: 96px collapsed, 220px expanded. The rail draws a divider on its content edge.
- Floating bottom navigation: 16px horizontal margin and 4px bottom gap above the system inset; the bar uses the flexible 80px height with 14px vertical inner padding, 8px top / 24px bottom corner radii, and elevation 3. The compact Scaffold extends its body behind the bar so content scrolls through the surrounding transparent area instead of ending at a solid bottom dock; tab content keeps its bottom clearance above the bar and the FAB stays above it.
- More sheet: 16px horizontal padding, 24px title, 16px section headers with 16px top gaps, 56px cards with 16px inner padding, and 8px card gaps. The first card in each section uses an 8px bottom radius and the last card an 8px top radius; other corners are 16px. Selected destinations use `primaryContainer`; actions use `surfaceContainerHigh` with a trailing chevron.
- Settings hub uses the 760px centered shell with 16px horizontal padding, 8px top padding, and 32px bottom padding. A search field sits at the top, followed by one filled card per category with 8px gaps, 16px inner padding, 16px radius, a 48px circular tonal icon badge with a 24px icon, a 16px w600 title, and a 13px `onSurfaceVariant` description.
- Settings category screens use the 760px centered shell with 16px horizontal padding, 16px top padding, and 32px bottom padding. Section headers sit flush with the content edge; grouped panels use filled cards with 16px radius and `surfaceContainerHigh`.
- Stats, dictionary, about, and detail screens use the 760px centered shell with 20px horizontal padding.
- Reader chrome: the top bar, bottom bar, and TTS bar use the reader theme colors, not the app theme colors. They are docked full-width bars flush with the screen edges, with the reader background fill and reader foreground colors, no corner radius, border, or shadow. The top bar uses `M3EAppBar.top` with a centered `titleLarge` w600 title and tonal circular `M3EIconButton` actions; the bottom bar and TTS bar are docked reader-themed bars with a 1px reader-foreground hairline divider. The status bar is a flat full-width strip with no radius, border, or shadow so it blends with the reader. Reader content keeps its reader theme colors, fills the area under the overlay top bar, and adds bottom padding for the status bar and TTS bar. Do not use floating titlebars or docks in the reader.
- Reader bottom bar: 16px horizontal padding and 8px vertical padding, with an 8px gap between the page navigation row and the quick action row. Quick actions are four equal-width `M3EButton.text` medium square buttons (56px height, 16px radius, reader-foreground 8% fill, 24px icon, 4px icon-label gap, `labelMedium` label) with 8px gaps; the More action matches the same surface and target size. Page navigation icon buttons keep their 48px targets, and the page label target is at least 48px high.
- Reader navigation screen: 16px horizontal padding, `M3ECard` panels with 16px radius and `surfaceContainerHigh`, 48px contents rows, and 16px note cards with 8px gaps.
- Reader sheets (theme, layout, font, status bar, speech, and search) follow the sheet card layout: 24px title, 16px section headers, 16px-radius `surfaceContainerHigh` cards, and 8px gaps.
- Reader selection toolbar uses `M3Surface` with a 16px radius and standard `M3EIconButton` actions.

## Screen rules

- Use `Theme.of(context).colorScheme`, `textTheme`, and `AppStatusColors.of(context)`. Do not add local `BorderRadius` or `OutlineInputBorder` overrides except for special cases like the reader editor.
- Use M3E components for new interactive chrome. Do not add new custom glass, blur, or floating-surface recipes.
- Every pushed screen uses `AppBackButton` (a tonal circular `M3EIconButton`) as the app bar leading action. `M3EAppBar.top` does not imply a leading button by default, so pass it explicitly.
- Dialogs use `AlertDialog` / `M3Dialog` and inherit the theme. Custom dialog content uses `M3Dialog`. Keep dialog content widths near 320–480px.
- Bottom sheets use `showM3Sheet` from `lib/core/m3_surface.dart` so they get the M3 Expressive sheet treatment. The Library More sheet and the Filter & sort sheet open fullscreen.
- Dropdown popups (`DropdownButton`, `DropdownButtonFormField`) must set `dropdownColor` to `scheme.surfaceContainerHigh` and `borderRadius` to 16, because `ThemeData` does not style those popups.
- Reader chrome (`reader_ribbon.dart` top/bottom/status bars and `reader_tts_bar.dart`) uses the reader theme colors, not the app theme colors, and is docked rather than floating.
- Library filtering and sorting live in the Filter & sort sheet (`_openLibraryOptionsSheet` in `library_screen.dart`), opened from the single Filter & sort action in the Library app bar.
  - The sheet has three tabs: Filter, Sort, and Display.
  - The Filter tab has only Status and Format. One filter is active at a time; selecting a filter clears the other. Search combines with the active filter.
  - The active filter shows its name and a Clear button above the books. The sheet also shows Clear in its title row while a filter is active.
  - The Sort tab contains Sort by. The Display tab contains list/grid view and size.
- Navigation:
  - Two real tabs: Library and Search, plus the More destination. Statistics is available from the More sheet. Compact windows use the floating bottom navigation bar; medium and wider windows use the navigation rail. The FAB menu follows the Navigation section above.
  - Inside the Library tab, a fixed header holds a horizontally scrollable row of pill tab buttons (`M3EButton.filled` with `isSelected`) switching between Books, Tags, Collections, Series, and Authors. Selected pills use `primary`/`onPrimary`; unselected pills use `surfaceContainer`/`onSurfaceVariant`. The header and app bar use `surfaceContainerHigh`, while the library content below the tabs is a `surface` panel with 24px rounded top corners. The four browse tabs are standalone widgets (`TagsBrowseScreen`, `CollectionsBrowseScreen`, `SeriesBrowseScreen`, `AuthorsBrowseScreen` in `library_browse_screens.dart`) that load their own data and list entries as 56px filled cards with book counts; they never filter the books list. Non-empty tabs show their entry count inside the pill label.
  - Search is a dedicated tab with a search field and results list.
  - Statistics is embedded in its tab without a nested Scaffold, and its most-read books open the book.
  - More opens the M3 Expressive bottom sheet with Library, Search, Statistics, Manage authors, Manage tags, Manage collections, Library storage, Settings, and About me.
- The Library app bar uses `surfaceContainerHigh` and shows a large left-aligned `primary` Library title, circular tonal `md` icon actions (Drive sync and Filter & sort) at the top right, and the Filter & sort action only when the library has books.
- Book cards and rows expose a visible three-dot actions button with the Book actions tooltip; long-press and secondary-click open the same actions drawer: an M3 Expressive bottom sheet (`showM3Sheet`) titled Book actions with one 56px sheet card per action (details, download for cloud-only books, edit metadata, change status, add to collection, add tag, add author, Drive sync toggle, and remove), following the More sheet card layout. Dangerous actions such as Remove book render their icon and label in `scheme.error`.
- Book cards use `M3ECard(variant: filled)` with a 14px cover radius. Book list rows use `M3ECard(variant: filled)` with a 16px radius. The actions button is `M3EIconButton`.
- Status pills use fixed semantic colors only (`AppStatusColors`): reading = muted blue, finished = green, abandoned = red, unread = neutral gray. These stay stable under dynamic color. Do not derive pill colors from the color scheme.

## Icons

- The app uses **Material Symbols Rounded** from the `material_symbols_icons` package, following the Material 3 icon guidance (https://m3.material.io/styles/icons/overview).
- All icons go through `AppIcons` in `lib/core/app_icons.dart`. Never use `Icons.*`, `Symbols.*`, or another icon family directly in widgets or screens.
- Add a new icon by adding a constant in `AppIcons` that maps to a `Symbols.<name>_rounded` value.
- Keep the rounded style for consistency; do not mix outlined, sharp, filled, or other icon families unless the design explicitly calls for it.
- Flutter's icon tree shaking keeps only the used glyphs, so no runtime tree-shaking call is needed.
- Keep small icons (for example 16–20px in the reader ribbon) readable.
- Navigation icons: `library`, `search`, `more`. Filter & sort action: `tune`. Filter and sort radio cards: `radioSelected`, `radioUnselected`. FAB menu: `add`, `folder`. More sheet: `library`, `search`, `graph`, `authors`, `tags`, `collections`, `storage`, `settings`, `info`.

## Verification

- Run `flutter analyze` when you change UI. It must show no errors.
- Per `AGENTS.md`, leave app launches and visual/UI checks to the user. Run non-GUI checks and report their results.
- When verifying visually, check light, dark, and dynamic color modes, the floating M3E navigation bar on compact widths, the navigation rail on medium and wider widths, the fullscreen Filter & sort sheet with its Filter, Sort, and Display tabs and card layout, the FAB menu, the fullscreen More sheet and its card layout, cards, buttons, dialogs, sheets, and reader chrome.
