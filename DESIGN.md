# Design System

This file records the visual rules for AscBook. Follow it when you add or change UI.

AscBook uses a neutral, iOS-inspired glass system. Floating chrome — the bottom navigation pill, the circular add-books button, the extra-options panel, menus, popovers, dialogs, and bottom sheets — sits on translucent fills over clipped backdrop blurs with hairline borders and soft shadows. Content surfaces stay flat and tonal. The app must not look like default Material 3.

## Where the style lives

- `lib/main.dart` → `AscBookApp._neutralLightScheme`, `_neutralDarkScheme`, `_neutralLightSurfaces`, `_neutralDarkSurfaces`, `_appScheme`, and `_theme`. This is the single source of truth for colors and component themes.
- `lib/core/app_surfaces.dart` → `AppSurfaces`, the tonal surface scale and glass tokens (`glassFill`, `glassPanel`, `glassBorder`, `glassPanelBorder`, `glassShadow`, `glassPanelShadow`, `glassBlur`, `glassPanelBlur`) registered as a `ThemeExtension` in `_theme`. Use `AppSurfaces.of(context)` for structural surfaces and glass.
- `lib/core/app_status_colors.dart` → `AppStatusColors`, the fixed semantic colors for reading-status pills.
- `lib/core/app_icons.dart` → `AppIcons`, the only icon set the app uses (Material Symbols Rounded).

Do not hardcode colors, corner radii, borders, or shadows in screens when a theme value exists.

## Glass surface language

Glass is the default treatment for floating chrome that sits above content:

- the bottom navigation pill
- the circular add-books FAB
- the extra-options panel
- popovers, menus, and dropdown menus
- dialogs
- bottom sheets

Content surfaces — the app bar, sidebar, cards in the page flow, lists, inputs, and reader surfaces — are not glass. They stay flat and tonal, with no blur and no shadow.

### Glass recipe

1. Clip the surface to its shape: `ClipRRect` for rounded panels, `ClipOval` for circles, and `ClipRRect` with a stadium radius for the navigation pill.
2. Apply `BackdropFilter` with `ImageFilter.blur`:
   - compact chrome (navigation pill, FAB): `AppSurfaces.glassBlur` (18)
   - larger panels (extra-options panel, menus, dialogs, bottom sheets): `AppSurfaces.glassPanelBlur` (24)
3. Fill with the glass token:
   - compact chrome: `surfaces.glassFill` (derived from `surface2` at 72% dark / 78% light)
   - panels: `surfaces.glassPanel` (derived from `surfaceContainerHigh` at 82% dark / 86% light)
4. Add a 0.6px hairline border:
   - compact chrome: `surfaces.glassBorder`
   - panels: `surfaces.glassPanelBorder`
5. Add a soft black shadow outside the clip:
   - compact chrome: `surfaces.glassShadow` (black 50% dark / 18% light, blur 28, offset `(0, 10)`)
   - panels: `surfaces.glassPanelShadow` (black 55% dark / 22% light, blur 36, offset `(0, 16)`)

### Glass performance rules

- Keep blur areas small. Never blur the full screen or a scrolling content region.
- Wrap each glass surface in a `RepaintBoundary`.
- Disable blur on a glass surface while another glass surface covers it (for example, the navigation pill's blur is disabled while the extra-options panel is open).
- Animate glass surfaces with transform and opacity only (scale and fade). Never animate the blur sigma.
- Avoid nested backdrop filters. If a panel covers another glass surface, disable the covered surface's blur.
- Use `BackdropFilter` for background blur. Use `ImageFiltered` only when blurring a widget's own content.

## Color palette

The default theme is neutral with a monochrome accent. Dynamic color (settings option) replaces the accent and tints the surfaces through `_appScheme`; `surfaceTint` stays transparent in both modes. The fallback dynamic seed is `#5B4A8A`.

### Accent (neutral mode)

| Role | Light | Dark |
| --- | --- | --- |
| `primary` | `#111111` | `#FFFFFF` |
| `onPrimary` | `#FFFFFF` | `#0A0A0A` |
| `primaryContainer` | `#E8E8E8` | `#2A2A2A` |
| `onPrimaryContainer` | `#111111` | `#FFFFFF` |
| `secondary` | `#525252` | `#A3A3A3` |
| `onSecondary` | `#FFFFFF` | `#0A0A0A` |
| `secondaryContainer` | `#E8E8E8` | `#262626` |
| `onSecondaryContainer` | `#171717` | `#F5F5F5` |
| `error` | `#D93025` | `#FF453A` |
| `onError` | `#FFFFFF` | `#2B0000` |
| `errorContainer` | `#FCE3E0` | `#3A1D1B` |
| `onErrorContainer` | `#6B120E` | `#FFDAD6` |

In dynamic color mode, `_appScheme` shades the dynamic scheme: surface tone 0.46 in dark / 0.07 in light, accent tone 0.16 / 0.10, accent container tone 0.24 / 0.16, outline tone 0.12 / 0.05. `surfaceTint` stays transparent.

### Surfaces (tonal scale)

`AppSurfaces` defines the structural surface scale. Neutral surfaces are static so dynamic color only tints the accent.

| Token | Neutral light | Neutral dark | Dynamic light | Dynamic dark | Use |
| --- | --- | --- | --- | --- | --- |
| `bg` | `#F5F5F5` | `#171717` | `#F2F2F7` | `#0E0E12` | app background, lowest |
| `surface1` | `#FFFFFF` | `#0D0D0D` | `#FFFFFF` | `#17171D` | app bar, sidebar, drawer |
| `surface2` | `#FFFFFF` | `#1F1F1F` | `#F2F2F7` | `#1F1F28` | compact glass fill base (pill, FAB), cards, inputs |
| `surface3` | `#FFFFFF` | `#262626` | `#FFFFFF` | `#282832` | hovered cards, menus, dialogs |
| `surface4` | `#F0F0F0` | `#303030` | `#FFFFFF` | `#30303C` | popovers, elevated containers |
| `hairline` | black 8% | white 8% | black 7% | white 7% | 1px separators, card borders, compact glass borders |
| `coverOutline` | black 10% | white 9% | black 10% | white 8% | thin frame around book covers |

The neutral color scheme's panel token `surfaceContainerHigh` is `#FFFFFF` in light mode and `#1F1F1F` in dark mode; it is the base for glass panels, menus, dialogs, cards, and bottom sheets. `surfaceContainerHighest` is the fill token for inputs, chips, and selected list rows (`#ECECEC` light / `#262626` dark in neutral mode).

### Glass tokens

`AppSurfaces` exposes the glass tokens used by the navigation bar, FAB, extra-options panel, and the floating component themes.

| Token | Light | Dark | Use |
| --- | --- | --- | --- |
| `glassFill` | white 78% | `#1F1F1F` 72% | compact glass fill (navigation pill, FAB) |
| `glassPanel` | white 86% | `#1F1F1F` 82% | glass panel fill (extra-options panel, menus, dialogs, bottom sheets) |
| `glassBorder` | black 8% | white 8% | compact glass hairline border |
| `glassPanelBorder` | `#DEDEDE` | `#2E2E2E` | glass panel hairline border |
| `glassShadow` | black 18%, blur 28, `(0, 10)` | black 50%, blur 28, `(0, 10)` | compact glass shadow |
| `glassPanelShadow` | black 22%, blur 36, `(0, 16)` | black 55%, blur 36, `(0, 16)` | glass panel shadow |
| `glassBlur` | 18 | 18 | compact glass blur sigma |
| `glassPanelBlur` | 24 | 24 | glass panel blur sigma |

In dynamic color mode, `glassFill` derives from the dynamic `surface2`, `glassPanel` from the dynamic `surfaceContainerHigh`, `glassBorder` from the dynamic hairline, and `glassPanelBorder` from the dynamic `outlineVariant`; the shadow alphas stay the same.

- Shadows appear only on floating glass surfaces. Cards in the page flow never cast shadows.
- The app bar and sidebar sit on `surface1`; content sits on `bg`, so the regions read as separate planes.
- Status pills use fixed semantic colors from `AppStatusColors`: reading = muted blue, finished = green, abandoned = red, unread = neutral gray. They never derive from the color scheme.

### Text and state

| Role | Color |
| --- | --- |
| Primary text (titles) | `onSurface` |
| Secondary text (authors, subtitles) | `onSurfaceVariant` |
| Tertiary text (counts, percentages) | `onSurface` at 40% alpha |

- Selected sidebar row (active scope): accent-tinted fill (`primary` at 15%) with accent icon and text.
- Selected navigation destination: `secondaryContainer` pill with `onSurface` icon.
- Selected menu row: `secondaryContainer` pill with `onSurface` icon and w600 text.

### Raw color roles (neutral mode)

| Role | Light | Dark |
| --- | --- | --- |
| `onSurface` | `#111111` | `#F5F5F5` |
| `onSurfaceVariant` | `#6B6B6B` | `#A3A3A3` |
| `outline` | `#C7C7C7` | `#525252` |
| `outlineVariant` | `#DEDEDE` | `#2E2E2E` |
| `surface` | `#FFFFFF` | `#0D0D0D` |
| `surfaceContainerLowest` | `#FFFFFF` | `#080808` |
| `surfaceContainerLow` | `#FAFAFA` | `#0D0D0D` |
| `surfaceContainer` | `#F7F7F7` | `#151515` |
| `surfaceContainerHigh` | `#FFFFFF` | `#1F1F1F` |
| `surfaceContainerHighest` | `#ECECEC` | `#262626` |
| `inverseSurface` | `#2E2E2E` | `#2E2E2E` |
| `onInverseSurface` | `#F5F5F5` | `#F5F5F5` |
| `inversePrimary` | `#FFFFFF` | `#FFFFFF` |

### Status pills

`AppStatusColors` defines fixed light and dark pairs:

| Status | Light background / foreground | Dark background / foreground |
| --- | --- | --- |
| Unread | `#E8E8ED` / `#5C5C66` | `#282832` / `#A6A6B2` |
| Reading | `#DCE7F5` / `#27476E` | `#1E2F47` / `#A9C4E4` |
| Finished | `#DCF3E2` / `#1E6B38` | `#14311F` / `#7DDC9E` |
| Abandoned | `#FCE3E0` / `#A02A22` | `#3A1D1B` / `#F09A92` |

## Shape and borders

- Navigation pill: stadium, 56px tall, 248px wide, 6px inner padding, 4 items of 56×44 with 4px gaps; selected item radius 22.
- Add-books FAB: 56px circle, 12px gap to the right of the navigation pill.
- Extra-options panel: 20px radius, 300px wide (shrinks on narrow screens to avoid overlapping the FAB), max height = available height above the bottom bar minus 16px.
- Menus, popovers, dialogs: 14px radius, 0.6px hairline border, glass treatment.
- Bottom sheets: top corners 14px, drag handle shown, glass treatment.
- Cards in the page flow: `surface2` / `surfaceContainerHigh`, 14px radius, 0.6px hairline border, no shadow, no blur.
- Buttons: 12px radius, minimum height 40; text buttons 10px radius, minimum height 36.
- Icon buttons: `CircleBorder`.
- Text fields and dropdowns: 10px radius, filled with `surfaceContainerHighest`, no outline border; focus shows a 1px `outline` border; errors use `error`.
- Chips: `StadiumBorder`, no side, no checkmark. Unselected uses the fill color; selected uses `primary` with `onPrimary` text.
- Dividers: `outlineVariant`, thickness 0.6.
- Covers and thumbnails: 10px radius for detail covers and tappable items, 6px for small list thumbnails.
- Tooltips: 8px radius.
- Snack bars: 12px radius.
- Segmented buttons: 9px radius.
- Checkboxes: 5px radius.

## Layout and spacing

- Screen content is centered with a maximum width of 760px. Use 20px horizontal padding, 16px top padding, and 32px bottom padding. Tab screens add 120px bottom clearance for the floating navigation bar.
- Use 24px between sections, 12px between cards or panels, and 8px between rows.
- Panels and cards: 14px radius, 0.6px hairline border, `surface2` (or `surfaceContainerHigh`), no shadow, no blur. Internal padding is 16px (12px for compact panels).
- List rows: 48px minimum height (40px compact), 10px radius, 12px horizontal content padding, 12px gap between leading icon and title. Selected rows use `surfaceContainerHighest` or the sidebar's primary-15% fill.
- App bar: 56px tall, `surface1`, centered 18px w600 title. Leading and action buttons are 36px circular tonal buttons (`surfaceContainerHighest` fill, `onSurface` 20px icon) with 8px spacing. Do not leave default Material icon buttons in the app bar.
- Sidebar: 280px wide, `surface1`, 0.6px right hairline, 12px inner padding. The filter field is 36px tall, 10px radius, filled `surfaceContainerHighest`, no border. Section headers are 11px w600 `onSurfaceVariant` with 16px top and 6px bottom padding. Rows are 38px tall, 10px radius, 10px horizontal padding, 18px icon, 13.5px label (w500, w600 when selected), and a 12px muted count. The selected row uses `primary` at 15% fill with primary icon and text. The narrow-screen drawer is 300px wide with 20px right corners and a hairline border.
- Library: 16px horizontal padding for the grid and list, 12px grid spacing, 8px between list rows, 120px bottom clearance. The continue-reading shelf is a `surface1` panel inset 16px with 14px radius, 0.6px hairline, 12px padding, and a 12px bottom gap; its header has 12px horizontal padding and 10px bottom gap.
- Settings, stats, dictionary, about, and detail screens use the 760px centered shell with 20px horizontal padding. Settings category rows use a 36px circular tonal icon container, 12px gap, 15px w500 title, 12.5px muted description, and an 18px outline chevron; dividers are 0.6px and indented 60px.
- Reader chrome: the top bar, bottom bar, status bar, and TTS bar are floating reader-themed surfaces, not full-width Material bars. Inset them 12px from the sides and 8px from the top/bottom safe area, with 14px radius, 0.6px reader-foreground 12% hairline, soft shadow, and a clipped 18px backdrop blur over the reader background at 92% alpha. Top bar is 48px tall with 40px circular buttons and a 16px w600 title. Bottom bar has 8px padding, a position row with 36px circular prev/next buttons and a 4px progress bar, and an actions row of four 44px-tall buttons with 20px icons and 10.5px labels. Status bar is a 28px pill with 12px horizontal padding and 11px text. TTS bar is 44px tall with 32px circular buttons and 12.5px text. Reader content keeps its reader theme colors and adds bottom padding for the status bar and TTS bar.
- Reader navigation screen: 16px horizontal padding, 14px panels, 0.6px hairline, 48px contents rows with 10px radius, and 16px note cards with 8px gaps.

## Buttons and controls

- Filled buttons: 40px minimum height, 12px radius, 16px horizontal padding, 15px w600.
- Outlined and elevated buttons: 40px minimum height, 12px radius, 16px horizontal padding, 15px w500, panel background, hairline border.
- Text buttons: 36px minimum height, 10px radius, 12px horizontal padding, 15px w500.
- Icon buttons: 40px circular hit target with 8px padding; compact icon buttons are 32px circular. App bar actions and panel header buttons use 36px circular tonal buttons (`surfaceContainerHighest`).
- Inputs and dropdowns: 40px minimum height, 10px radius, filled `surfaceContainerHighest`, no border; focus shows a 1px `outline` border; errors use a 1px `error` border.
- Segmented buttons: 36px minimum height, 9px radius, 12px horizontal padding.
- Chips: stadium, 13px w500/w600, 10px horizontal and 4px vertical padding.
- Switches, checkboxes, and sliders follow the component theme rules; align them to the trailing edge of 48px rows.

## Navigation bar

The bottom navigation is the canonical implementation of the glass standard.

### Layout

- The bottom bar is a centered horizontal group: the glass navigation pill, then a 12px gap, then the circular glass add-books FAB on the Library tab.
- The group is centered horizontally. When the FAB is hidden (Search and Statistics tabs), the pill centers alone.
- The group sits 12px above the system safe-area bottom and is centered horizontally.
- The pill is 56px tall and 248px wide. The FAB is 56px in diameter.

### Navigation pill

- Four icon-only destinations: Library (`AppIcons.library`), Search (`AppIcons.search`), Statistics (`AppIcons.graph`), and the extra-options toggle (`AppIcons.unfoldMore` closed, `AppIcons.unfoldLess` open).
- Icons are 22px. The selected destination sits on a `secondaryContainer` pill (56×44, radius 22) with an `onSurface` icon. Unselected icons use `onSurface` at 78% alpha.
- Every destination has a tooltip with its label.
- The pill uses the compact glass recipe: `surfaces.glassFill`, `AppSurfaces.glassBlur`, `surfaces.glassBorder`, and `surfaces.glassShadow`.

### Add-books FAB

- A 56px circular glass button to the right of the pill, using the compact glass recipe (`surfaces.glassFill`, `AppSurfaces.glassBlur`, `surfaces.glassBorder`, `surfaces.glassShadow`).
- Shows `AppIcons.add` (24px) and rotates to `AppIcons.close` when open.
- Tapping toggles a menu that expands upward from the FAB with two floating pills: Add books and Import folder.
- The FAB appears only on the Library tab. While importing, it shows a spinner; when disabled, the icon dims to 38% alpha.

### Extra-options panel

- Tapping the extra-options toggle opens a floating glass panel that grows from the pill's bottom-right corner: scale 0.2 → 1.0 with a fade, 220ms `easeOutCubic`; closing reverses over 160ms `easeInCubic`.
- The panel covers the navigation pill while open. Its bottom edge aligns with the pill's bottom edge, and its right edge aligns with the pill's right edge.
- The panel is 300px wide. On narrow screens it shrinks so it covers the pill without overlapping the FAB.
- The panel uses the panel glass recipe: `surfaces.glassPanel`, `AppSurfaces.glassPanelBlur`, `surfaces.glassPanelBorder`, and `surfaces.glassPanelShadow`, with a 20px radius.
- The panel's max height is the available height above the bottom bar minus 16px. The header stays fixed and the item list scrolls.
- Header: a 28px `primary` circle with `AppIcons.book`, the app title, and a chevron (opens Library storage); on the right, a 36px circular `surfaceContainerHighest` button with `AppIcons.sort` (opens the display sheet).
- Items: Library, Search, Statistics (the active tab is highlighted with a `secondaryContainer` pill), a divider, Manage authors, Manage tags, Manage collections, Settings, About me.
- Each item is 44px tall with a 22px radius, a 20px icon, and 15px text (w500, w600 when selected).
- Tapping outside the panel, an app-bar action, or a tab item closes the panel. Selecting a tab switches directly.
- The FAB menu and the extra-options panel are mutually exclusive. Opening one closes the other.
- While the panel is open, the navigation pill's blur is disabled because the panel covers it.

## Component theme rules (in `main.dart`)

- **Typography:** font family `Google Sans`. App bar title 18px, w600, `-0.2` letter spacing, centered.
- **App bar:** `surfaces.surface1` background, `onSurface` foreground, elevation 0, scrolled-under elevation 0, transparent surface tint, centered title, 56px toolbar height, 56px leading width, 12px actions padding, 20px icon theme.
- **Dialogs:** glass panel (`surfaces.glassPanel` over `AppSurfaces.glassPanelBlur`), 14px radius, `surfaces.glassPanelBorder` hairline border, `surfaces.glassPanelShadow` shadow, elevation 8, title 18px w600 `onSurface`, body 14px `onSurfaceVariant` with 1.35 line height, actions padding `(16, 0, 16, 14)`, inset padding `(28, 24)`.
- **Menus (`popupMenuTheme`, `menuTheme`, `menuBarTheme`, `dropdownMenuTheme`):** glass panel (`surfaces.glassPanel`), 14px radius, `surfaces.glassPanelBorder` hairline border, 6px padding, 15px text. Popup and menu elevation 8 with `surfaces.glassPanelShadow` shadow; menu bar elevation 0. Hovered rows get the `ListTile` rounded highlight.
- **Segmented buttons:** 9px radius, no side dividers, fill track; selected segment uses `secondaryContainer` with `onSecondaryContainer` w600; unselected uses the fill with `onSurfaceVariant` w500; minimum height 36; horizontal padding 12; overlay `onSurface` at 6%.
- **Buttons:** filled = `primary` background, `onPrimary` text, w600, minimum height 40, horizontal padding 16, 12px radius; text = `primary` text, w500, minimum height 36, horizontal padding 12, 10px radius; outlined = panel background with hairline border, `primary` text, w500, minimum height 40, 12px radius; elevated = panel background, `primary` text, w500, no elevation, minimum height 40, 12px radius.
- **Inputs:** filled with `surfaceContainerHighest`, 10px radius, hint/label/floating label/prefix/suffix icon `onSurfaceVariant`, content padding `(14, 12)`, no border side; focus shows a 1px `outline` border; errors use a 1px `error` border; focused errors use 1.2px.
- **Checkboxes:** 5px radius, `primary` fill when checked, transparent when unchecked, `outline` 1.5px border, `onPrimary` check.
- **Switches:** `primary` track when on with `onPrimary` thumb; fill track when off with `outline` thumb; no track outline; `primary` 8% overlay; disabled thumb `onSurface` 38% and track fill 60%.
- **Sliders:** 4px track, `primary` active track, fill inactive track, `primary` thumb radius 10, `primary` 14% overlay, no value indicator.
- **Lists (`listTileTheme`):** 10px radius, transparent tile, `selectedTileColor` = fill, `onSurface` text, `onSurfaceVariant` icon, `onSurface` selected color, horizontal content padding 12, 48px minimum tile height, 8px minimum vertical padding, 12px horizontal title gap, 24px minimum leading width, title 15px w500 `onSurface`, subtitle 12.5px `onSurfaceVariant`, leading/trailing text 12.5px `onSurfaceVariant`.
- **Tabs:** `primary` label and indicator, `onSurfaceVariant` unselected label, label-sized indicator, no divider, 14px w600 selected and w400 unselected.
- **Snack bars:** floating, `inverseSurface` background, `onInverseSurface` 14px text, `inversePrimary` action, 12px radius, no elevation.
- **Tooltips:** `inverseSurface` card, 8px radius, `onInverseSurface` 12px w500 text, padding `(8, 5)`, wait 400ms.
- **Text selection:** `primary` cursor and handles, `primary` at 25% alpha for selection.
- **Progress bars:** `primary` color, fill track, linear minimum height 4, transparent circular track.
- **Scrollbars:** 6px thick, radius 4, `outline` at 50% alpha.
- **Cards:** `surfaceContainerHigh`, elevation 0, 14px radius, hairline border, no shadow, no blur, zero margin (screens own their spacing).
- **Bottom sheets:** `surfaces.glassPanel` glass panel over `AppSurfaces.glassPanelBlur`, top corners 14px, `surfaces.glassPanelBorder` hairline border, `surfaces.glassPanelShadow` shadow, elevation 8, drag handle shown in `outline`, clip antiAlias. Use `showGlassSheet` from `lib/core/glass_surface.dart`.
- **Dropdown menus:** `surfaces.glassPanel` glass panel, 14px radius, `surfaces.glassPanelBorder` hairline border, `surfaces.glassPanelShadow` shadow, elevation 8, 15px text; input decoration 10px filled with no side, focus 1px `outline`.
- **Chips:** `StadiumBorder`, no side, no checkmark, fill unselected, `primary`/`onPrimary` selected, 13px w500/w600, padding `(10, 4)`, label padding `(2, 0)`.
- **Dividers:** `outlineVariant`, thickness 0.6, space 16.

## Icons

- The app uses Material Symbols Rounded only, through `AppIcons` in `lib/core/app_icons.dart`.
- Never use `Icons.*` (Material) in `lib/`.
- Add a new icon by adding a constant in `AppIcons` that maps to a `Symbols` value. Do not use `Symbols.*` directly in widgets or screens.
- Keep the `_rounded` suffix on every symbol so the icon family stays consistent.
- Flutter's icon tree shaking keeps only the used glyphs, so no runtime tree-shaking call is needed.
- Keep small icons (for example 16–20px in the reader ribbon) readable.
- Navigation icons: `library`, `search`, `graph`, `unfoldMore`, `unfoldLess`. FAB: `add`, `close`. Extra-options panel: `book`, `chevronDown`, `sort`, `authors`, `tags`, `collections`, `settings`, `info`.

## Screen rules

- Use `Theme.of(context).colorScheme`, `textTheme`, `AppSurfaces.of(context)`, and `AppStatusColors.of(context)`. Do not add local `BorderRadius` or `OutlineInputBorder` overrides except for special cases like the library search field (10px radius, no border side).
- Floating surfaces use the glass tokens (`surfaces.glassFill` / `surfaces.glassPanel`, `surfaces.glassBorder` / `surfaces.glassPanelBorder`, `surfaces.glassShadow` / `surfaces.glassPanelShadow`, `AppSurfaces.glassBlur` / `AppSurfaces.glassPanelBlur`). Content surfaces stay flat and tonal.
- Dialogs use `AlertDialog` / `Dialog` / `SimpleDialog` and inherit the theme. Custom `Dialog` content uses `GlassDialog`. Keep dialog content widths near 320–480px.
- Dropdown popups (`DropdownButton`, `DropdownButtonFormField`) must set `dropdownColor` to `surfaces.glassPanel` and `borderRadius` to 14, because `ThemeData` does not style those popups.
- Bottom sheets use `showGlassSheet` from `lib/core/glass_surface.dart` so they get the glass panel, blur, hairline border, shadow, and drag handle.
- Reader chrome (`reader_ribbon.dart` top/bottom/status bars and `reader_tts_bar.dart`) uses the reader theme colors, not the app theme colors. It follows the floating rounded geometry in Layout and spacing (inset 12px, 14px radius, 0.6px hairline, soft shadow, clipped 18px backdrop blur) while keeping the reader theme palette separate.
- Library navigation and filtering live in the sidebar (`_sidebar` in `library_screen.dart`):
  - On screens 900px wide or more, the sidebar is shown beside the Library tab content. Below that, it opens as a left drawer from the sidebar icon in the app bar.
  - Sidebar rows use `ListTile` with a count. One scope is active at a time: all books, status, format, collection, tag, or author. Search combines with the active scope.
  - The active scope shows its name and a Clear button above the books.
  - A filter field at the top of the sidebar filters sidebar sections and rows by name. While filtering, matching sections open and show only matching rows, and empty sections are hidden.
  - Sidebar filter sections (Status, Format, Collections, Tags, Authors) are collapsible and start expanded; the section header toggles them and shows a chevron.
- Bottom navigation:
  - Three real tabs: Library, Search, and Statistics, plus the extra-options toggle. The glass pill, FAB, and extra-options panel follow the Navigation bar section above.
  - Search is a dedicated tab with a search field and results list.
  - Statistics is embedded in its tab without a nested Scaffold, and its most-read books open the book.
  - The extra-options toggle opens the glass panel with Library, Search, Statistics, Manage authors, Manage tags, Manage collections, Settings, and About me. The panel header shows the app identity (opens Library storage) and a Display button (opens the display sheet).
- The Library app bar shows the Library title and a Display action for list/grid view and size.
- Book cards and rows expose a visible three-dot actions button with the Book actions tooltip; long-press and secondary-click open the same menu: details, edit metadata, change status, add to collection, add tag, add author, and remove.
- The add-books FAB appears only on the Library tab, as a circular glass button to the right of the navigation pill. It expands upward into Add books and Import folder.
- Status pills use fixed semantic colors only (`AppStatusColors`): reading = muted blue, finished = green, abandoned = red, unread = neutral gray. These stay stable under dynamic color. Do not derive pill colors from the color scheme.
- Custom dialogs (`Dialog` used directly, not `AlertDialog`) must use `theme.dialogTheme.titleTextStyle` for their header title, not `textTheme.titleLarge`.

## Verification

- Run `flutter analyze` when you change UI. It must show no errors.
- For theme, glass, or icon changes, run the app and check light and dark mode.
- Check the navigation bar in both states: the pill with the FAB on the Library tab, the pill alone on Search and Statistics, and the extra-options panel growing from and covering the pill.
- Check glass performance: blur only on floating chrome, no full-screen blur, `RepaintBoundary` around each glass surface, and covered surfaces disable blur.
