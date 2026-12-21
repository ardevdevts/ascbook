# Design System

This file records the visual rules for AscBook. Follow it when you add or change UI.

The goal is an iOS-like look without "liquid glass" or blur effects. The app must not look like default Material 3.

## Where the style lives

- `lib/main.dart` → `AscBookApp._iosScheme` (colors) and `AscBookApp._theme` (all component themes). This is the single source of truth for app UI styling.
- `lib/core/app_surfaces.dart` → `AppSurfaces`, the tonal surface scale (registered as a `ThemeExtension` in `_theme`). Use `AppSurfaces.of(context)` for structural surfaces.
- `lib/core/app_icons.dart` → `AppIcons`, the only icon set the app uses (Material Symbols).

Do not hardcode colors, corner radii, borders, or shadows in screens when a theme value exists.

## Color palette

Neutral surfaces come from the iOS system palette. Dynamic color (settings option) only replaces the accent color (`primary`, `onPrimary`, `primaryContainer`, `onPrimaryContainer`).

### Accent (muted deep blue, not Material 3 bright blue)

| Role | Light | Dark |
| --- | --- | --- |
| `primary` | `#27476E` | `#6C8CB5` |
| `onPrimary` | `#FFFFFF` | `#0E1A2B` |
| `primaryContainer` | `#D7E1EE` | `#1E2F47` |
| `onPrimaryContainer` | `#10223A` | `#DCE7F5` |
| `error` | `#FF3B30` | `#FF453A` |
| Switch on (iOS green) | `#34C759` | `#34C759` |

Do not bring back `#007AFF` / `#0A84FF` or other saturated blues.

### Surfaces (tonal elevation)

Dark UI depth comes from tonal steps, not shadows. `AppSurfaces` in `lib/core/app_surfaces.dart` defines the scale; neutral surfaces are static so dynamic color only tints the accent. `surfaceTint` stays transparent.

| Token | Dark | Use |
| --- | --- | --- |
| `bg` | `#0E0E12` | app background, lowest |
| `surface1` | `#17171D` | header, sidebar, floating bottom nav |
| `surface2` | `#1F1F28` | cards, inputs |
| `surface3` | `#282832` | hovered cards, menus, dialogs |
| `surface4` | `#30303C` | FAB container, popovers |
| `hairline` | white 7% | 1px separators and card borders |
| `coverOutline` | white 8% | thin frame around book covers |

- Shadows only on floating elements (FAB, menus, dialogs, floating bottom nav). Never on cards in the page flow.
- Sidebar and header sit on `surface1`; content stays on `bg`, so the regions read as different planes.
- The bottom navigation is a stock Material 3 `NavigationBar` on `surface1`, with `secondaryContainer` pill indicator, `onSecondaryContainer` selected icons, and `onSurface` / `onSurfaceVariant` labels.
- Status pills use fixed semantic colors from `AppStatusColors`: reading = muted blue, finished = green, abandoned = red, unread = neutral gray. They never derive from dynamic color.

### Text and state

| Role | Color |
| --- | --- |
| Primary text (titles) | `onSurface` (~90%) |
| Secondary text (authors, subtitles) | `onSurfaceVariant` (~60%) |
| Tertiary text (counts, percentages) | `onSurface` at 40% alpha |

- Selected sidebar row ("All books", active scope): accent-tinted fill (`primary` at 15%) with accent icon and text.

### Raw color roles

| Role | Light | Dark |
| --- | --- | --- |
| `onSurface` | `#000000` | `#FFFFFF` |
| `onSurfaceVariant` (secondary text) | `#6D6D72` | `#98989F` |
| `outline` | `#C7C7CC` | `#545458` |
| `outlineVariant` (separators) | `#D1D1D6` | `#38383A` |

## Shape and borders

- Dialogs, menus, dropdown menus, popups: 14px radius, thin hairline border (`outlineVariant` in dark, `#E0E0E5` in light, width 0.6), floating (shadow only on these).
- Cards in the page flow: `surface2`, 14px radius, 1px `hairline` border, no shadow.
- Buttons: 12px radius, minimum height 40.
- Icon buttons: `CircleBorder`.
- Text fields and dropdowns: 10px radius, filled with the `surfaceContainerHighest` color, no outline border; focus shows a 1px `outline` border; errors use `error` border.
- Chips: `StadiumBorder`, no side, no checkmark. Unselected uses the fill color; selected uses `primary` with `onPrimary` text.
- FAB: `StadiumBorder`, primary background, elevation 2.
- Bottom sheets: top corners 14px, drag handle shown, `surfaceContainerHigh` background.
- Dividers: `outlineVariant`, thickness 0.6.
- Covers and thumbnails: 10px radius for detail covers and tappable items, 6px for small list thumbnails.

## Component theme rules (in `main.dart`)

- **Typography:** font family `Google Sans`. App bar title 18px, w600, `-0.2` letter spacing, centered.
- **Dialogs:** `surfaceContainerHigh`, elevation 0, soft black shadow, title 18px w600 `onSurface`, body 14px `onSurfaceVariant` with 1.35 line height, actions padding `(16, 0, 16, 14)`.
- **Menus (`popupMenuTheme`, `menuTheme`, `menuBarTheme`, `dropdownMenuTheme`):** `surfaceContainerHigh`, elevation 8 with black 25% shadow, hairline border, padding 6px vertical and 6px horizontal, 15px text. Hovered rows get the `ListTile` rounded highlight.
- **Segmented buttons:** 9px radius, no side dividers, fill track; selected segment is white in light mode and `#636366` in dark mode with w600 text.
- **Buttons:** filled = primary background, white/dark text, w600; text = primary text, 12px horizontal padding; outlined = panel background with hairline border, primary text; elevated = panel background, primary text, no elevation.
- **Inputs:** filled, 10px radius, hint/label/icon color `onSurfaceVariant`, content padding `(14, 12)`.
- **Checkboxes:** 5px radius, blue fill when checked, outline border when unchecked.
- **Switches:** iOS green track when on, white thumb, no outline.
- **Sliders:** 4px track, white thumb radius 10, primary active track, fill inactive track, no value indicator.
- **Lists (`listTileTheme`):** 10px radius, `selectedTileColor` = fill color (this gives the selected-row pill seen in the reference image), content padding 12px horizontal, title 15px, icon color `onSurfaceVariant`.
- **Tabs:** blue label and indicator, label-sized indicator, no divider, w600 selected and w400 unselected text.
- **Snack bars:** floating, dark gray `#3A3A3C` (dark) / `#2C2C2E` (light), 12px radius, white text, `#64D2FF` action text, no elevation.
- **Tooltips:** dark gray card, 8px radius, white 12px text.
- **Text selection:** primary cursor and handles, primary at 25% alpha for selection.
- **Progress bars:** primary color, fill track, line min height 4.
- **Scrollbars:** 6px thick, radius 4, outline at 50% alpha.

## Icons

- The app uses Material Symbols Rounded only, through `AppIcons` in `lib/core/app_icons.dart`.
- Never use `Icons.*` (Material) in `lib/`.
- Add a new icon by adding a constant in `AppIcons` that maps to a `Symbols` value. Do not use `Symbols.*` directly in widgets or screens.
- Keep the `_rounded` suffix on every symbol so the icon family stays consistent.
- Flutter's icon tree shaking keeps only the used glyphs, so no runtime tree-shaking call is needed.
- Keep check that small icons (for example 16–20px in the reader ribbon) stay readable.

## Screen rules

- Use `Theme.of(context).colorScheme` and `textTheme` values. Do not add local `BorderRadius` or `OutlineInputBorder` overrides except for special cases like the library search field (10px radius, no border side).
- Dialogs use `AlertDialog` / `Dialog` / `SimpleDialog` and inherit the theme. Keep dialog content widths near 320–480px.
- Dropdown popups (`DropdownButton`, `DropdownButtonFormField`) must set `dropdownColor` to `scheme.surfaceContainerHigh` and `borderRadius` to 14, because `ThemeData` does not style those popups.
- Bottom sheets use `showModalBottomSheet` and inherit the rounded top, drag handle, and panel color.
- Reader surfaces (`reader_ribbon.dart` top/bottom bars) use the reader theme colors, not the app theme colors. Keep them separate.
- Library navigation and filtering live in the sidebar (`_sidebar` in `library_screen.dart`). On screens 900px wide or more, the sidebar is shown beside the Library tab content. Below that, it opens as a left drawer from the sidebar icon in the app bar. Sidebar rows use `ListTile` with a count, and one scope is active at a time: all books, status, format, collection, tag, or author. Search combines with the active scope. The active scope shows its name and a Clear button above the books. A filter field at the top of the sidebar filters sidebar sections and rows by name. While filtering, matching sections open and show only matching rows, and empty sections are hidden. Sidebar filter sections (Status, Format, Collections, Tags, Authors) are collapsible and start expanded; the section header toggles them and shows a chevron. The bottom navigation has four real tabs: Library, Search, Statistics, and More. Search is a dedicated tab with a search field and results list. Statistics is embedded in its tab without a nested Scaffold, and its most-read books open the book. More holds Manage authors, Manage tags, Manage collections, Settings, and About me. The Library app bar shows the Library title and a Display action for list/grid view and size. Book cards and rows expose a visible three-dot actions button with the Book actions tooltip; long-press and secondary-click open the same menu: details, edit metadata, change status, add to collection, add tag, add author, and remove. The add-books FAB appears only on the Library tab.
- Status pills use fixed semantic colors only (`AppStatusColors`): reading = muted blue, finished = green, abandoned = red, unread = neutral gray. These stay stable under dynamic color. Do not derive pill colors from the color scheme.
- Custom dialogs (`Dialog` used directly, not `AlertDialog`) must use `theme.dialogTheme.titleTextStyle` for their header title, not `textTheme.titleLarge`.

## Verification

- Run `flutter analyze` when you change UI. It must show no errors.
- For theme or icon changes, run the app and check light and dark mode.
