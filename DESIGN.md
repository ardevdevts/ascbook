# Design System

This file records the visual rules for AscBook. Follow it when you add or change UI.

AscBook uses **Material 3** with **M3 Expressive** components. M3 Expressive is not in Flutter core yet, so the app uses the community `material_3_expressive` package (`^1.2.5`) on top of `material_ui`. The previous custom neutral/glass frontend is retired: do not reintroduce `AppSurfaces`, glass tokens, custom glass floating pills, or custom floating-surface recipes.

## Where the style lives

- `lib/main.dart` → `AscBookApp._scheme`, `_theme`, `_m3eTheme`, the `M3ETheme` wrapper in `MaterialApp.builder`, and the `AppStatusColors` extension. This is the single source of truth for colors, typography, and component themes.
- `lib/core/m3_surface.dart` → `M3Surface` (filled `M3ECard` wrapper), `M3Dialog` (M3 dialog shell for custom content), and `showM3Sheet` (`M3EBottomSheet.show`).
- `lib/core/m3_switch_tile.dart` → `M3SwitchTile`, an `M3EListItem` with a trailing `M3ESwitch`.
- `lib/core/app_status_colors.dart` → `AppStatusColors`, the fixed semantic colors for reading-status pills.
- `lib/core/app_icons.dart` → `AppIcons`, the only icon set the app uses (Material Symbols Rounded via `material_symbols_icons`).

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

- Font family: `Google Sans`.
- Material theme uses `Typography.material2025(colorScheme: scheme)`.
- M3 Expressive theme uses `M3ETypography.material3().apply(fontFamily: 'Google Sans')`.
- App bar titles use `textTheme.titleLarge` with `w600`, centered.
- Body, labels, and supporting text come from the theme; avoid ad-hoc font sizes unless a compact reader/chrome layout requires it.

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

## Component mapping

Prefer M3 Expressive components for interactive chrome. Material 3 components are allowed when they are themed and no M3E equivalent fits.

| UI | Use |
| --- | --- |
| App bar | `M3EAppBar.top` |
| Floating bottom navigation (compact) | `M3ENavigationBar` + `M3ENavigationBarDestination` in an asymmetric rounded floating wrapper |
| Navigation rail (medium+) | `M3ENavigationRail` + `M3ENavigationRailDestination` |
| Side sheets | `M3ESideSheetLayout` + `M3ESideSheet.standard` |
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
  - Compact windows (below 600px) use a floating rounded `M3ENavigationBar` with three destinations: Library, Search, and More. The floating wrapper is an app-specific treatment, not an official M3 navigation bar variant: 16px horizontal margin, 12px bottom gap above the system inset, flexible small size, asymmetric rounded container (8px top radius, 24px bottom radius), and elevation 3.
  - Medium and wider windows (600px and up) use `M3ENavigationRail` with the same three destinations: Library, Search, and More. The rail is collapsed on medium/expanded windows (600–1199px) and expanded on large/extra-large windows (1200px and up). The bottom navigation bar is not shown when the rail is present.
- The Library tab shows `M3EFabMenu` with Add books and Import folder. The FAB menu is hidden on other tabs and stays inside the content area so it moves clear of the filter side sheet.
- More opens an `M3EBottomSheet` fullscreen, containing the Library, Search, and Statistics destinations plus Manage authors, Manage tags, Manage collections, Library storage, Settings, and About me. The sheet uses a large More title, section headers, and compact 16px-padded cards.
- The floating compact navigation bar is the only floating navigation treatment; there is no separate floating navigation pill, no extra-options panel, and no custom FAB menu.
- The library filter sidebar is an adaptive `M3ESideSheet` on the end edge:
  - On wide windows (840px and up) it is a standard side sheet, open by default beside the Library tab content.
  - On compact and medium windows (below 840px) it is a modal side sheet, opened from the Filters action in the Library app bar. Selecting a filter closes the modal sheet.
  - The Filters app bar action toggles the side sheet on every size. The sheet uses `M3ESideSheetLayout` so it can morph between standard and modal when the window crosses the breakpoint.
- Sidebar rows are compact `M3ECard` rows (38px tall, 12px radius) with an icon, label, and count. The active scope uses a primary-tinted fill with primary icon and text.
- Sidebar filter sections (Status, Format, Collections, Tags, Authors) are collapsible and start expanded. A filter field at the top filters sections and rows by name.

## Layout and spacing

- Screen content is centered with a maximum width of 760px. Use 20px horizontal padding, 16px top padding, and 32px bottom padding. Tab screens add 120px bottom clearance for the navigation bar on compact windows.
- Use 24px between sections, 12px between cards or panels, and 8px between rows.
- Library: 16px horizontal padding for the grid and list, 12px grid spacing, 8px between list rows, 120px bottom clearance. The continue-reading section uses the same 16px horizontal padding, with a 12px top / 10px bottom header gap and a divider between it and the main library section.
- Sidebar: 280px wide side sheet, 12px inner padding. The filter field uses `M3ETextField(density: -3)`. Section headers are 11px w600 `onSurfaceVariant`. Rows are 38px tall with an 18px icon, 13.5px label (w500, w600 when selected), and a 12px muted count.
- Navigation rail: 96px collapsed, 220px expanded. The rail draws a divider on its content edge.
- Floating bottom navigation: 16px horizontal margin and 12px bottom gap above the system inset; the bar uses the flexible 64px height, 8px top / 24px bottom corner radii, and elevation 3.
- More sheet: 16px horizontal padding, 24px title, 16px section headers with 16px top gaps, 56px cards with 16px inner padding, and 8px card gaps. The first card in each section uses an 8px bottom radius and the last card an 8px top radius; other corners are 16px. Selected destinations use `primaryContainer`; actions use `surfaceContainerHigh` with a trailing chevron.
- Settings hub uses the 760px centered shell with 16px horizontal padding, 8px top padding, and 32px bottom padding. A search field sits at the top, followed by one filled card per category with 8px gaps, 16px inner padding, 16px radius, a 48px circular tonal icon badge with a 24px icon, a 16px w600 title, and a 13px `onSurfaceVariant` description.
- Settings category screens use the 760px centered shell with 16px horizontal padding, 16px top padding, and 32px bottom padding. Section headers sit flush with the content edge; grouped panels use filled cards with 16px radius and `surfaceContainerHigh`.
- Stats, dictionary, about, and detail screens use the 760px centered shell with 20px horizontal padding.
- Reader chrome: the top bar, bottom bar, and TTS bar use the reader theme colors, not the app theme colors. They remain floating reader-themed surfaces inset from the edges, with the reader background fill and reader foreground colors. The status bar is a flat full-width strip with no radius, border, or shadow so it blends with the reader. Reader content keeps its reader theme colors and adds bottom padding for the status bar and TTS bar.
- Reader navigation screen: 16px horizontal padding, `M3ECard` panels, 48px contents rows, and 16px note cards with 8px gaps.

## Screen rules

- Use `Theme.of(context).colorScheme`, `textTheme`, and `AppStatusColors.of(context)`. Do not add local `BorderRadius` or `OutlineInputBorder` overrides except for special cases like the reader editor.
- Use M3E components for new interactive chrome. Do not add new custom glass, blur, or floating-surface recipes.
- Every pushed screen uses `AppBackButton` (a tonal circular `M3EIconButton`) as the app bar leading action. `M3EAppBar.top` does not imply a leading button by default, so pass it explicitly.
- Dialogs use `AlertDialog` / `M3Dialog` and inherit the theme. Custom dialog content uses `M3Dialog`. Keep dialog content widths near 320–480px.
- Bottom sheets use `showM3Sheet` from `lib/core/m3_surface.dart` so they get the M3 Expressive sheet treatment. The Library More sheet opens fullscreen; the Display sheet opens expanded so its content is visible without dragging.
- Dropdown popups (`DropdownButton`, `DropdownButtonFormField`) must set `dropdownColor` to `scheme.surfaceContainerHigh` and `borderRadius` to 16, because `ThemeData` does not style those popups.
- Reader chrome (`reader_ribbon.dart` top/bottom/status bars and `reader_tts_bar.dart`) uses the reader theme colors, not the app theme colors.
- Library navigation and filtering live in the sidebar (`_sidebar` in `library_screen.dart`):
  - The sidebar is an adaptive side sheet: standard on wide windows (840px and up), modal on compact and medium windows (below 840px). The Filters action in the Library app bar toggles it.
  - One scope is active at a time: all books, status, format, collection, tag, or author. Search combines with the active scope.
  - The active scope shows its name and a Clear button above the books.
  - A filter field at the top of the sidebar filters sidebar sections and rows by name. While filtering, matching sections open and show only matching rows, and empty sections are hidden.
- Navigation:
  - Two real tabs: Library and Search, plus the More destination. Statistics is available from the More sheet. Compact windows use the floating bottom navigation bar; medium and wider windows use the navigation rail. The FAB menu follows the Navigation section above.
  - Search is a dedicated tab with a search field and results list.
  - Statistics is embedded in its tab without a nested Scaffold, and its most-read books open the book.
  - More opens the M3 Expressive bottom sheet with Library, Search, Statistics, Manage authors, Manage tags, Manage collections, Library storage, Settings, and About me.
- The Library app bar shows the Library title, a Filters action when the library has books, and a Display action for list/grid view and size.
- Book cards and rows expose a visible three-dot actions button with the Book actions tooltip; long-press and secondary-click open the same menu: details, edit metadata, change status, add to collection, add tag, add author, and remove.
- Book cards use `M3ECard(variant: filled)` with a 14px cover radius. Book list rows use `M3ECard(variant: filled)` with a 16px radius. The actions button is `M3EIconButton`.
- Status pills use fixed semantic colors only (`AppStatusColors`): reading = muted blue, finished = green, abandoned = red, unread = neutral gray. These stay stable under dynamic color. Do not derive pill colors from the color scheme.

## Icons

- The app uses **Material Symbols Rounded** from the `material_symbols_icons` package, following the Material 3 icon guidance (https://m3.material.io/styles/icons/overview).
- All icons go through `AppIcons` in `lib/core/app_icons.dart`. Never use `Icons.*`, `Symbols.*`, or another icon family directly in widgets or screens.
- Add a new icon by adding a constant in `AppIcons` that maps to a `Symbols.<name>_rounded` value.
- Keep the rounded style for consistency; do not mix outlined, sharp, filled, or other icon families unless the design explicitly calls for it.
- Flutter's icon tree shaking keeps only the used glyphs, so no runtime tree-shaking call is needed.
- Keep small icons (for example 16–20px in the reader ribbon) readable.
- Navigation icons: `library`, `search`, `more`. Filter side sheet action: `filters`. FAB menu: `add`, `folder`. More sheet: `library`, `search`, `graph`, `authors`, `tags`, `collections`, `storage`, `settings`, `info`.

## Verification

- Run `flutter analyze` when you change UI. It must show no errors.
- Per `AGENTS.md`, leave app launches and visual/UI checks to the user. Run non-GUI checks and report their results.
- When verifying visually, check light, dark, and dynamic color modes, the floating M3E navigation bar on compact widths, the navigation rail on medium and wider widths, the filter side sheet in standard and modal modes, the FAB menu, the fullscreen More sheet and its card layout, cards, buttons, dialogs, sheets, and reader chrome.
