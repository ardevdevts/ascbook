# 09 — Technology proposal

Status: Draft v0.3 · Last updated 2026-12-17

This is the "how" companion to the specification. Documents 01–08 say what the
app must do; this one says what it would be built with, why, and where the risk
is. It is a proposal, not a contract: changing a library here does not change a
requirement. Where a choice is still open, it is listed in
[Decisions requested](#15-decisions-requested).

Evidence was collected on 2026-12-15 from the `pub.flutter-io.cn` mirror (the
pub.dev API returns 403 from this network), each package's published repository,
its GitHub metadata, and the project's own docs. The Galley vendoring pin and
file inventory were confirmed on 2026-12-17. Versions, licenses, and platform
declarations in this document were read from those sources, not recalled. The
appendix lists them.

## 1. Recommendation

| Area | Choice | Version | Why, in one line |
|------|--------|---------|------------------|
| Toolchain | Flutter stable / Dart | **≥ 3.50.0 / ≥ 3.14.0** | `pdfrx` and `window_manager` require it; the installed 3.41.6 cannot resolve either |
| PDF | `pdfrx` | 3.7.0 | PDFium, every target platform, search, outline, selection, passwords, progressive loading |
| EPUB | `galley`, vendored | 0.2.2 pinned | The only engine that paginates, keeps layout-independent positions, and runs on all four v1 platforms; vendored so the shipped code is ours |
| Database | `drift` + `sqlite3` | 2.36.0 / 3.9.3 | Typed SQL, migrations with tests, streamed queries, FTS5 available, single-file backup |
| State | `flutter_riverpod` | 3.5.0 | Scoped, testable state without a global service locator |
| Routing | `go_router` | 18.2.1 | Declarative routes plus deep links for "open with" and desktop |
| i18n | Flutter `gen_l10n` + `intl` | SDK / 0.20.3 | ICU plurals, locale dates, no extra runtime |
| Files | `file_picker`, `desktop_drop`, `receive_sharing_intent`, `windows_single_instance` | see §9 | One path per entry point: picker, drag-and-drop, share sheet, file association |
| Desktop shell | `window_manager` | 0.7.2 | Minimum size, restore, per-monitor behavior |
| Reader utilities | `wakelock_plus`, `screen_brightness`, `path_provider` | see §9 | Keep-awake, dimming where the OS exposes it, storage paths |
| Stats UI | `fl_chart` + a custom heatmap | 1.3.2 | Charts without a charting framework; the calendar is a `CustomPainter` |
| Backup | `archive` + SQLite `VACUUM INTO` | 4.7.1 | One archive, consistent database snapshot, verified restore |
| Testing | `flutter_test`, `integration_test`, `patrol`, `alchemist`, `mocktail` | see §9 | Unit, E2E, goldens, fakes |
| Lint | `very_good_analysis` | 11.1.0 | Strict by default, no per-rule bikeshedding |

**The one thing that can sink v1 is the EPUB engine.** PDF has a mature
answer. EPUB does not: every off-the-shelf package except Galley fails at least
one v1 platform, and Galley is weeks old with a single maintainer. The decision
is to **vendor Galley at a pinned commit** (`v0.2.2`,
`d70ae99f9340d192959bcb8634fe6b9c3764787f`) under `packages/galley/`, still
**behind an adapter and behind a five-day spike**, with a written fallback. That
removes the "upstream disappears or breaks us" failure mode without writing a
renderer. The spike still gates phase 3: if the engine fails, the schedule
changes; the product does not.

## 2. What the requirements force

The stack is not chosen on taste. These are the constraints that eliminate
options.

| Requirement | Technical consequence | Source |
|-------------|----------------------|--------|
| PDF and EPUB are equal citizens on phone, tablet, Windows, and Linux | Two rendering engines, both working on five targets; no engine that skips desktop | [01](01-vision-and-scope.md), `FR-PDF-*`, `FR-EPUB-*` |
| EPUB position survives font, spacing, theme, window size, and orientation changes | A layout-independent text locator, not a page number; progress computed from content, not from layout | `FR-EPUB-07`, `FR-NAV-13`, `NFR-REL-01` |
| Publisher CSS with a reader override | A CSS engine and a preference layer that can override it without reloading the book | `FR-EPUB-03`, `FR-EPUB-14`, `FR-TYP-10` |
| Honest reading time: idle, background, sleep, focus, crashes, midnight | A monotonic-clock session state machine, checkpointed every 30 s, independent of both engines | `FR-STA-01`, `FR-STA-03`, `FR-STA-14`, `NFR-REL-02` |
| Jumps never inflate pages read or pace | The shell must know *why* the position changed, not just that it did | [06](06-reading-stats.md) |
| 5,000 books, 100,000 sessions, five years | SQL with indexes and grouping, not an in-memory JSON store; dashboard under 500 ms | `NFR-SCALE-01`, `NFR-SCALE-02`, `NFR-PERF-11` |
| 500 MB PDF, 2 million-word EPUB | Progressive rendering, background parsing, bounded caches; memory ceilings | `NFR-SCALE-03`, `NFR-SCALE-04`, `NFR-PERF-13` |
| EPUB text read in order by a screen reader | Engine-level semantics with source mapping, not a screenshot of text | `FR-ACC-01`, `NFR-ACC-07` |
| No account, no server, no request | No HTTP client in the reading path, no analytics SDK, local files and a local database | `FR-DAT-04`, `NFR-PRIV-01` |
| Backup and restore that cannot lose the library | A consistent database snapshot, a manifest, verification before swap | `FR-DAT-02`, `NFR-REL-05` |

Two targets do most of the elimination:

- **Open an EPUB in under 1.5 s and turn a reflowed page in under 150 ms**
  (`NFR-PERF-07`, `NFR-PERF-08`). A WebView that loads a full HTML engine per
  chapter misses this on mid-range Android, and gives no reliable position
  model.
- **Apply a typography change in under 200 ms without losing position**
  (`NFR-PERF-09`, `FR-TYP-10`). This requires incremental repagination, not a
  reload.

## 3. Toolchain baseline

The installed toolchain is **Flutter 3.41.6 / Dart 3.11.4** (stable, March
2026). The chosen packages need more:

| Package | Dart | Flutter | Installed satisfies? |
|---------|------|---------|----------------------|
| `pdfrx` 3.7.0 | `^3.14.0` | `>=3.50.0` | No |
| `window_manager` 0.7.2 | `^3.14.0` | `>=3.50.0` | No |
| `very_good_analysis` 11.1.0 | `^3.14.0` | — | No |
| `desktop_drop` 0.9.2 | `^3.13.5` | `>=3.47.7` | No |
| `galley` 0.2.2 | `>=3.13.0` | `>=3.47.0` | No |
| `go_router` 18.2.1 | `^3.12.0` | `>=3.44.0` | No |
| `flutter_riverpod` 3.5.0 | `^3.12.0` | — | No |
| `intl` 0.20.3 | `^3.9.0` | — | Yes (pinned by `flutter_localizations`) |

**Floor: Flutter 3.50.x stable, Dart 3.14.x.** The upgrade is a prerequisite,
not a parallel task: `pub get` will refuse the current setup, and the first
spike cannot start without it.

Upgrade notes:

- Go through `flutter upgrade` on a branch, then `flutter pub upgrade
  --major-versions`. The lockfile changes are large; review the resolved set for
  duplicate `intl`/`meta` pins.
- **Material split.** `pdfrx` 3.7 imports `package:material_ui/material_ui.dart`,
  the standalone Material package (`material_ui` 1.14.0, Flutter ≥ 3.47). Before
  writing app UI, confirm on the upgraded SDK whether `package:flutter/material.dart`
  still re-exports Material and whether the two can coexist. If the app must
  import `material_ui` directly, it is a mechanical change across the UI layer,
  but it touches every screen — do it in phase 0, not phase 4.
- Pin the SDK for CI with `.fvmrc`/`flutter-version-file` so a runner upgrade
  cannot silently change the language version.
- Desktop builds need a C toolchain anyway: MSVC + Windows SDK on Windows,
  `clang`/`ninja`/GTK 3 headers on Linux, Xcode on macOS. Phase 0 proves it,
  because both PDFium and SQLite compile or link native code.
- **Artifact access.** pub.dev's API returns HTTP 403 from the development
  network, and Flutter's `storage.googleapis.com` can return `AccessDenied`
  ("not available in your location") for engine `artifacts.zip`. The pub mirror
  `pub.flutter-io.cn` works, but it is not a Flutter-artifact mirror. The Nexus
  proxy at `nexus.prod.uci.cu` proxies pub/npm/maven/pypi (it has a `pub.dev`
  repository) but exposes no Flutter engine artifacts. CI needs unrestricted
  access to Flutter's storage host or an internal mirror of it.

## 4. How options were judged

Two criteria are gates; the rest break ties.

| Criterion | Weight | What "good" means here |
|-----------|--------|------------------------|
| Platform coverage | Gate | Every v1 target: Android, iOS, Windows, Linux. A missing platform is not a trade-off, it is a scope change |
| Capability fit | Gate | Can it satisfy the Must requirements of its area without a rewrite? |
| Position and progress model | High | A stable, serializable locator; content-based progress; events that distinguish a page turn from a jump |
| Performance | High | Meets the NFR budgets on the weakest reference device, not on a workstation |
| Maintenance | High | Recent releases, responsive issues, a license that lets us fork or vendor |
| Integration cost | Medium | How much app code must exist before the first page is readable |
| Dependency weight | Medium | Native code, app size, build complexity, transitive packages |
| License | Medium | Permissive and compatible with a paid or free app; no per-seat fees |

## 5. PDF engine

### Candidates

| Engine | Version | License | Platforms | Rendering | Notes | Verdict |
|--------|---------|---------|-----------|-----------|-------|---------|
| **`pdfrx`** | 3.7.0 | MIT | Android, iOS, Windows, macOS, Linux, Web | PDFium via `pdfium_flutter` (MIT) | Search, outline, password provider, text selection, tagged-PDF structure, progressive loading, custom page layouts, dark mode | **Chosen** |
| `pdfx` | 2.11.1 | MIT | Android, iOS, macOS, Windows, Web — **no Linux** | PDFium | Simpler API, smaller feature surface | Rejected on platform |
| `syncfusion_flutter_pdfviewer` | 35.2.17 | Commercial | All | Own renderer | Broad features, but a commercial license and a vendor relationship for a core capability | Rejected on license |
| `dart_pdf_editor` | 16.4.0 | Apache-2.0 | Pure Dart (`pdf_cos`, `pdf_document`, `pdf_graphics`); verify each target | Dart rasterizer, no PDFium | Editor-oriented, younger, no native build | **Fallback** if native PDFium becomes a packaging problem |

`pdfrx` wins on three things the requirements care about:

- **Platforms without exceptions.** Linux is present, which `pdfx` cannot say.
  `pdfium_flutter` 0.4.4 ships PDFium for Android, iOS, Windows, macOS, and
  Linux.
- **The features that are Must are engine features, not demos.** Text search
  (`PdfTextSearcher`/`PdfTextSearchSession`), outline, password provider, text
  selection, and page layout customization are documented and exercised in the
  package's own examples.
- **Progressive rendering for large files.** `FR-PDF-10` and `NFR-PERF-07` are
  about not freezing on a 200 MB document; progressive loading and partial
  rendering are built in, not something we add.

### Requirement mapping

| Requirement | Provided by `pdfrx` | Built in AscBook |
|-------------|--------------------|------------------|
| `FR-PDF-01` faithful rendering at every zoom | PDFium rasterization, device-pixel-ratio aware | Cache and eviction policy |
| `FR-PDF-02` scroll and paged modes, remembered per book | Custom page layouts; viewer supports continuous and single-page | Mode persistence, mode switch UI |
| `FR-PDF-03` zoom by pinch, Ctrl+wheel, controls, fit | `PdfViewerController`, `InteractiveViewer`, keyboard handling | Toolbar, shortcuts, double-tap policy |
| `FR-PDF-04` smooth pan without accidental page turn | Viewer gesture handling | Gesture arbitration with the reader shell |
| `FR-PDF-05` page jump and scrubber | `goToPage`, page count | Slider, page-number entry, indicator |
| `FR-PDF-06` outline and thumbnails | Outline API; page rendering | Outline panel, thumbnail strip, disk cache |
| `FR-PDF-07` exact position restore | Page + matrix + zoom state | `PdfPosition` model and persistence |
| `FR-PDF-08` search with hits and context | `PdfTextSearcher`, text ranges, bounds | Results list with snippets, highlight overlay |
| `FR-PDF-09` select and copy text | Selection API | Copy action, line-break cleanup |
| `FR-PDF-10` large documents, progressive | Progressive loading, partial rendering, visible-page state | Memory budget, cache limits, loading UX |
| `FR-PDF-11` two-page spread | Page layout customization | Even/odd pairing, wide-screen breakpoint |
| `FR-PDF-12` scanned PDFs by page | Page rendering without text | Progress by page; no OCR |
| `FR-TYP-11` night dimming | — | `ColorFiltered` dim overlay (see OQ-7), no inversion |
| `FR-ACC-01` PDF semantics | Tagged-PDF structure; text semantics | Semantics labels and reading-order announcements |

### What we build around it

- `PdfPosition`: `{page, offsetX, offsetY, zoom, mode}` with a canonical
  content fraction `(page − 1) / (pages − 1)`, clamped for single-page files.
- Thumbnail pipeline: render once at ~200 px wide, store as JPEG in
  `covers/thumbs/`, evict by LRU, cap by `NFR-RES-02`.
- Search UI: `PdfTextSearcher` gives page and rectangles; we add debouncing,
  result list, and "jump as search hit" classification so stats exclude it.
- Memory guard: cap page-image cache from the device class; release the document
  on close; measure against `NFR-PERF-13` (under 400 MB for a 200 MB PDF).
- Password flow: `passwordProvider` callback, keep the password in memory only
  (`NFR-PRIV-04`), retry on failure, never persist.

### Risks

- **Native build.** PDFium is a large native dependency; each desktop runner
  needs the toolchain, and app size grows. Phase 0 builds all four targets
  before any reader code depends on it.
- **Memory.** PDFium keeps decoded page images; a 200 MB, 300-page scan can
  exceed the budget if the cache is unbounded. The cap is a hard requirement,
  not tuning.
- **`pdfrx` version floor.** `pdfrx` 3.7 is pinned to Flutter 3.50; older SDKs
  cannot resolve it. That is consistent with the toolchain decision, but it
  means no "quick build on the current SDK" detour.

## 6. EPUB engine — the critical decision

### Why not a WebView

The obvious shortcut is epub.js (or Readium's WebView) inside a WebView. It is
rejected for two independent reasons:

1. **No supported WebView on Windows and Linux.** `webview_windows` is stale and
   declares an SDK below 3.0; there is no credible cross-platform WebView for
   the two desktop targets in v1. A WebView approach would make EPUB
   mobile-only, which contradicts [01](01-vision-and-scope.md).
2. **Even where it works, it fights the requirements.** Position stability
   across font and window changes (`FR-EPUB-07`), a 150 ms page turn
   (`NFR-PERF-08`), 200 ms typography application without reload
   (`NFR-PERF-09`), and screen-reader text in reading order (`NFR-ACC-07`) are
   all harder through a browser engine than through Flutter's own text layout.

### Candidates

| Option | Version | License | Windows | Linux | Mobile | Rendering model | Pagination | Position | Verdict |
|--------|---------|---------|---------|-------|--------|-----------------|------------|----------|---------|
| **`galley`** | 0.2.2 | BSD-3 | Yes | Yes | Android, iOS (also macOS) | Own XHTML tree, CSS engine, Flutter canvas | Paged, scroll, spread | `DocumentPosition(spine, node, offset)`; JSON save/restore; `progress` 0–1 | **Vendored**, gated by spike |
| `epub_view` | 3.3.0 | MIT | Yes (pure Dart) | Yes | Yes | `flutter_html` inside `ScrollablePositionedList` | **Scroll only** | CFI | Rejected: no pagination (`FR-EPUB-02`) |
| `flutter_readium` | 0.10.2 | BSD-3 | **No** | **No** | Android, iOS, Web | Readium native | Yes | Locator | Rejected on platform |
| `flureadium` | 0.19.6 | LGPL-3.0 | **No** | **No** | Android, iOS, macOS, Web | Readium native | Yes | Locator | Rejected on platform and license obligations |
| `sakura_epub` | 0.1.3 | No license asserted | No | No | Android, iOS, macOS | WebView | ? | ? | Rejected: WebView, no license |
| In-house on `flutter_widget_from_html_core` | 0.18.x | MIT | Yes | Yes | Yes | HTML → widgets | **None** | Must build | Fallback, 5–9 months for a v1 subset |
| WebView + epub.js | — | — | No | No | Yes | Browser | Yes | CFI | Rejected on platform |

The table is the argument: **every packaged candidate except Galley is missing
at least one v1 platform.** That is not a preference; it is `FR-EPUB-01` plus
the platform table in [01](01-vision-and-scope.md).

### Galley in detail

Evidence gathered from the repository (BSD-3, created 2026-11-24, ~1,095 files,
10 open issues, pushed daily), its docs site, and its public API:

- **Container:** its own zip reader with limits, OPF/NAV/NCX parsers, EPUB 2/3
  metadata resolution, cover resolution, font deobfuscation, encryption/DRM
  detection, diagnostics instead of hard failures.
- **Document:** XHTML → its own tree, tolerant recovery for malformed books.
- **Style:** its own CSS engine with reader preferences layered on top; a theme
  change repaints without repaginating.
- **Layout:** paged, continuous scroll, and two-page spread; hyphenation
  patterns for English, Spanish, French, German, and Portuguese; RTL, CJK, and
  ruby.
- **Reading:** selection, highlights, footnotes in the book's style, internal
  and external links, background full-text search with accents and case
  ignored, sentences in reading order for TTS, typed metadata and `readInfo`
  for shelves, JSON positions.
- **Accessibility:** `page_semantics.dart` builds page text in paint order,
  reconstructs hyphenated words, and maps painted text back to document ranges.
- **Dependencies:** `meta` and `xml` only. That is unusually light for a
  renderer and makes vendoring realistic.
- **License:** BSD-3 with a `NOTICE` for hyphenation patterns and Unicode data;
  notices surface in `showLicensePage` once a controller exists.

Its public API is broad enough to wrap without reaching into internals:
`EpubBook`, `EpubInfo`, `EpubMetadata`, `GalleyController`, `GalleyReader`,
`GalleySearch`, `DocumentPosition`, `ReaderState`, `PageChangeOrigin`,
`InteractionKind`, and reader events (`PageChanged`, `PositionSettled`,
`ReaderInteraction`, link events).

**Maturity is the risk, and vendoring is the answer to the part we control.**
Weeks old, four stars, one maintainer, 0.x versioning with breaking changes
allowed on minor bumps, and the open issues are mostly performance. Do not treat
"it has the feature" as "it is production ready". Vendoring does not make the
engine better; it makes us independent of the maintainer's next decision. The
spike still decides whether the engine is good enough.

### Vendoring plan

We consume Galley as source in this repository, not as a pub dependency. That
converts an upstream risk into a maintenance cost we can see and budget.

| Item | Decision |
|------|----------|
| Upstream | `github.com/EduardoSA8006/galley`, tag `v0.2.2` |
| Commit | `d70ae99f9340d192959bcb8634fe6b9c3764787f` (annotated tag object `3200b0fff89d51c116dd1eec455b9fc1b5c4b0af`) |
| Path | `packages/galley/` |
| Package name | stays `galley`, so imports read `package:galley/galley.dart` and a later swap back to pub is mechanical |
| Version | `0.2.2+ascbook.1`, bumped on every local patch set |
| Publishing | `publish_to: none` |
| Included | `lib/`, `test/`, `corpus/`, `LICENSE`, `NOTICE`, `CHANGELOG.md`, `README.md`, `pubspec.yaml` |
| Excluded | `example/` (150 files), `benchmark/` (159), `tool/` (149), `doc/` (43) — 501 files that are upstream tooling and documentation. The 5 vendored tests that import them (`test/docs/`, `test/tool/`) were dropped; they test the upstream repository, not the engine. |
| Test config | `analysis_options.yaml` and `dart_test.yaml` kept so `flutter analyze` and `flutter test` use the upstream rules and tag timeouts |
| Provenance | `packages/galley/VENDORED.md`: upstream URL, tag, commit, date, what changed, why |
| License | keep `LICENSE` and `NOTICE` verbatim; the app's license page must list Galley, hyphenation patterns, and Unicode data |

Size at the pinned tag: `lib/` is 196 files (~3.01 MB), `test/` is 289 files
(~3.9 MB), and the corpus is 38 files (~103 KB). The vendored copy keeps 284
test files after dropping the five governance tests. That is acceptable in the
repository; the test tree is the larger half and it is the part worth keeping,
because it is the regression suite for code we now own. A SHA-256 comparison at
import found all `lib/` and `corpus/` files byte-identical to the tag.

**Patch policy.** Every local change is a separate commit on top of a tagged
import, with a one-line reason in `VENDORED.md`. Fixes that are generally useful
go upstream as a PR and are dropped from our patch set when the next tag lands.
Fixes that are AscBook-specific (progress hooks, diagnostics, an API we need)
stay local and are listed. No drive-by refactors: the diff between our copy and
upstream is the thing that makes the next sync expensive. We currently carry two
test-only Windows portability patches (POSIX path assumptions and a temp-file
lock); both are candidates to upstream.

**Upstream sync.** Re-import a new tag as a single commit, then replay the patch
list. Sync quarterly, or immediately for a correctness or security fix. If
upstream goes quiet, the copy still builds; if it goes hostile (license change,
API rewrite), we are already forked.

**Spike first, vendor first.** Vendoring happens in phase 0, before the spike,
so the spike measures the code we will ship rather than a pub package that might
diverge. If the spike says no-go, the vendored copy is deleted and the fallback
ladder starts from a clean tree.

**Security review of the vendored code.** The engine parses untrusted files, so
the copy gets a focused review before phase 3, with the findings recorded as
tests:

- **Zip bombs and decompression limits** — entry count, total uncompressed size,
  compression ratio, and per-entry size caps.
- **Path traversal** — `..` and absolute paths in entry names never reach the
  filesystem; entries are read in memory or written under a canonical root.
- **XML entities** — external entities disabled, internal entity expansion
  bounded, DTDs ignored.
- **No network fetches** — `url()` in CSS, `src` in XHTML, and remote fonts must
  not trigger HTTP; remote references are dropped, not followed (`FR-DAT-04`,
  `NFR-PRIV-01`).
- **Image bombs** — decode dimensions checked against a pixel budget before
  allocation.
- **Resource bounds** — chapter cache, image cache, and search index all have
  explicit ceilings (`NFR-SCALE-03`, `NFR-SCALE-04`).

### Requirement mapping

| Requirement | Galley | AscBook |
|-------------|--------|---------|
| `FR-EPUB-01` EPUB 2/3, reading order | Container, spine, tolerant parsing | Probe and import through the same adapter |
| `FR-EPUB-02` paged and scroll, remembered | Both modes | Mode persistence per book |
| `FR-EPUB-03` publisher CSS + override | CSS engine, `ReaderPreferences` | Settings resolution, one-toggle switch |
| `FR-EPUB-04` nested TOC | NAV/NCX, `ReaderChapter.tocEntry` | TOC sheet, chapter jump classification |
| `FR-EPUB-05` footnotes and links | Footnote overlay, link events | Overlay shell, external-link confirmation |
| `FR-EPUB-06` images and SVG, captions | Layout engine, image cache | Sizing overrides, failure placeholders |
| `FR-EPUB-07` stable position | `DocumentPosition` + `resumePosition` | Word-offset progress map, persistence, restore |
| `FR-EPUB-08` cross-chapter search | Background `GalleySearch` | Results UI, snippets, jump classification |
| `FR-EPUB-09` select and copy | Selection API | Copy action |
| `FR-EPUB-10` DRM detection | `DrmProtectedException`, `EpubInfo.drmProtected` | Import rejection with explanation |
| `FR-EPUB-11` RTL, page progression | RTL pages, spine direction | Locale/RTL UI, preference defaults |
| `FR-EPUB-12` chapter progress and book progress | `chapter`, `progress`, `pagesLeftInChapter` | Book progress from word offsets; chapter label |
| `FR-EPUB-13` malformed books | Recovery + diagnostics | Non-blocking warning list on the book page |
| `FR-EPUB-14` embedded fonts honored or ignored | Font registry; publisher styling toggle | "Publisher styling" preference |
| `FR-TYP-01…10` typography and themes | `ReaderPreferences`, `GalleyLayout` | Global/per-book resolution, contrast checks, live apply |
| `FR-TYP-14` two-column text | **Not evident** | Verify in spike; two-page spread is not two columns |
| `FR-ACC-01/07` text in reading order | Page semantics | Screen-reader verification in the spike |
| `FR-STA` position → progress | `progress` exists, but its basis must be checked | Own word-offset map, furthest/accounted tracking |

### The gap the spec cannot ignore: progress

[06](06-reading-stats.md) defines EPUB progress as **word offset ÷ total words**
because it must survive layout changes. Galley exposes `progress` (0–1) and a
`DocumentPosition`, but Galley's own open issue #39 ("Progresso e capítulo de
uma posição qualquer") says that progress from an arbitrary position is not
settled. Two consequences:

1. The spike must test whether `progress` is stable across font size, line
   height, window width, and orientation. If it moves, it cannot be the stat
   basis.
2. Plan B, which is likely needed anyway for `FR-MET-04`: at import, extract the
   text of each linear spine item in an isolate, count words, and build a map
   from `(spineHref, node, offset)` to a global word index. Progress then comes
   from our map; Galley's `progress` is only a sanity check. The map is also
   what makes "pages read" (words ÷ 300) and pace possible.

The map is deterministic if the document tree is stable. The spike must confirm
that Galley's `node`/`offset` refer to the same tree across opens and across
repagination. If they do not, the fallback is to map by chapter + character
offset into the raw XHTML text, which is more work but still layout-independent.

### Jump classification

Galley's `PageChangeOrigin` distinguishes `gesture`, `program`, `accessibility`,
`restore`, and `speech`, but not "TOC" from "search hit" from "bookmark". The
shell initiates every non-gesture navigation, so it tags the jump kind itself
and passes it to the progress tracker. This is why the reader adapter, not the
engine, owns navigation intent.

### Spike protocol

**Five days, one engineer, before phase 3 is committed.** The output is a
one-page go/no-go with evidence, not an opinion. It runs against the **vendored
copy in `packages/galley/`**, not the pub package, so the measurements describe
the code we will ship.

Corpus (30 books, license-clean, stored outside the repo and referenced by
manifest):

| Bucket | Count | Examples |
|--------|-------|----------|
| Ordinary reflowable EPUB 2 | 5 | Project Gutenberg novels |
| Ordinary reflowable EPUB 3 | 8 | Modern technical and trade books |
| RTL | 3 | Arabic and Hebrew |
| CJK and ruby | 2 | Japanese vertical writing is out of scope; horizontal CJK is not |
| Footnotes, endnotes, internal links | 3 | Academic and annotated editions |
| Tables, figures, SVG, captions | 3 | Textbooks and manuals |
| Deliberately malformed | 3 | Broken spine, missing NCX, bad entities, duplicate IDs |
| Large (≥ 1.5 M words) | 2 | Omnibus editions |
| Fixed-layout and DRM | 2 | Expected: detected and rejected with a clear message, not opened |

Pass criteria:

| # | Check | Pass |
|---|-------|------|
| 1 | Opens the book | ≥ 28/30 open; the two fixed-layout/DRM samples are rejected correctly |
| 2 | Pagination | No clipped text, no horizontal overflow, no blank pages in the 28 |
| 3 | CSS fidelity | ≥ 90% of a written checklist (headings, emphasis, lists, blockquotes, tables, figures, captions, footnotes, drop caps, small caps) |
| 4 | Position stability | Save, change font size + line height + window width + orientation + theme, restore: visible text matches within one sentence, 100/100 trials |
| 5 | Cold restore | Kill the process, reopen: same sentence, 20/20 |
| 6 | Progress basis | Progress changes by ≤ 0.1 percentage point across the layout matrix for the same position |
| 7 | Search | First result < 500 ms at 1 M words; snippets correct; jump lands on the match |
| 8 | Semantics | TalkBack (Android) and NVDA (Windows) read a page in order, including hyphenated words joined and list markers announced |
| 9 | Interaction | Page turn p95 < 150 ms; scroll at 60 fps on the reference Android phone; 200 random navigations without a crash |
| 10 | Memory | Under 250 MB resident for a 2 M-word book |
| 11 | Hostile input | Zip bomb, path-traversal entries, entity-expansion bomb, remote `url()`/`src`, and a decompression-bomb image are all rejected or neutralized without exceeding the memory ceiling; no network request is attempted |

Also recorded, not gated: time to first page, isolate behavior, API friction in
the adapter, diagnostics quality, every place we had to reach into `src/`, and
the size of the patch set needed to make the engine usable.

**Go:** criteria 1, 2, 4, 6, 8, 9, 11 pass. **Conditional go:** a specific,
bounded gap with an upstream issue or a local patch, where the whole patch set
stays **under ~10 engineer-days** and does not fork layout or position logic.
**No-go:** position or semantics fail, a security check cannot be bounded, or
the patch set crosses the budget; then the fallback ladder starts.

### Fallback ladder

1. **Patch the vendored copy.** It is already in the tree, BSD-3 permits it, the
   dependency surface is tiny (`meta`, `xml`), and the feature modules are
   cleanly separated. This is the first move because it preserves the layout
   engine and the CSS work. The spike's patch budget (~10 engineer-days) is the
   line: inside it, patch; past it, move to step 2.
2. **Replace the renderer, keep the container.** If layout/pagination fails but
   the container, metadata, and positions are sound, the container can feed our
   own renderer. Cost: high; only if the failure is isolated to layout.
3. **In-house renderer on `flutter_widget_from_html_core`.** HTML → widgets,
   plus our own paginator, position map, and CSS subset. Realistically **5–9
   months** for one senior engineer to pass the Must requirements, and CSS
   fidelity would still trail Galley. The expensive part is not parsing EPUB; it
   is splitting styled paragraphs across page boundaries, then keeping positions
   and semantics correct. This is the honest worst case.
4. **Cut EPUB.** Not an option. EPUB is half the product (`FR-EPUB-*` are
   mostly Must). If both 1 and 3 fail, the project is late, not smaller.

### Could we build our own?

Yes. But "our own" means three different things, and only one of them fits v1.

| Path | What it means | Effort | Own the code? | Fits v1? |
|------|---------------|--------|---------------|----------|
| **Vendor or fork Galley** — decided | Copy the BSD-3 source into `packages/galley`, pin a tag, patch locally, upstream what is generally useful | Days to integrate, then a day or two a month | Yes — the shipped code is ours | **Yes** |
| **Own engine, v1 subset** | Container, XHTML tree, CSS subset, inline and block layout, pagination, positions, search, semantics | 5–9 months, one senior engineer | Yes | No — it is 2–3× the entire v1 plan |
| **Own engine, parity** | Floats, generated content, full tables, bidi/ruby edge cases, footnotes, TTS | 12+ months | Yes | No |

**What we would reuse:** `archive` for the zip, `xml` for OPF/NAV, `html` for
XHTML, `csslib` for parsing CSS, Flutter's `TextPainter` for line layout, and
`image` for images. Those are stable and not where the time goes.

**What we would write:** selector matching and the cascade, the box model,
inline runs (bold, italic, links, ruby), block layout, page breaks, tables,
images with intrinsic sizing, hyphenation, selection, search, semantics, and the
position map. That is an engine, not a parser.

**Why it is months, not weeks.** The hard part is not opening an EPUB. It is a
page break *inside* a styled paragraph. Flutter lays out a paragraph as one
`TextPainter`; paginating means computing line metrics, slicing the inline span
at a line boundary without breaking styles, links, or images, laying out the
remainder, and doing it again for the next page. Tables and floats compound it.
Then positions must survive font and window changes, and semantics must map
painted lines back to source text. Parsing OPF and XHTML is the easy 10%; the
rest is the product.

**What it buys.** An exact position and progress model with no adapter, one
codebase for import and reading, no upstream API churn, and the ability to fix a
CSS bug the day a reader reports it. Those are real advantages, and they are why
this is worth revisiting after v1.

**What it costs.** The v1 schedule, first. The CSS long tail, second: publisher
books contain floats, drop caps, generated content, and broken markup, and that
is where reader complaints come from. Third, the security work is ours too: zip
bombs, path traversal, XML entities, decompression limits, and image bombs.
Galley has already done some of that; a new engine starts from zero.

**Recommendation.** Do not build an engine for v1; we decided that. The
single-maintainer risk is real, and the answer is **vendoring Galley as source
now** — the practical version of "our own" — while keeping the adapter, the
spike, and the fallback ladder. A full engine remains a post-v1 project, with
the adapter as the seam and the corpus as the acceptance test. If the spike
shows the vendored copy needs more than the patch budget, step 2 (replace the
renderer, keep the container) comes before writing an engine from scratch.

## 7. Data layer

### Why SQL

The stats requirements are relational: sum by period, group by author, series,
tag, collection, format; distinct days for streaks; a 30-day window per book for
pace; 100,000 sessions and five years of history. A key-value or document store
would move all of that into Dart, where it is slower, harder to index, and
harder to prove correct. SQLite is the only option that makes the stats queries
a query rather than a program.

| Option | Model | Aggregation | Migrations | Backup | Verdict |
|--------|-------|-------------|------------|--------|---------|
| **`drift` + `sqlite3`** | Typed SQL | SQL, indexes, views | Versioned, with schema tests | Single file + `VACUUM INTO` | **Chosen** |
| `sqflite` | Raw SQL | SQL | Manual | Single file | Viable, but weaker typed API and desktop story |
| `isar` / `isar_community` | Object, query language | In Dart, no SQL | Migration scripts | Snapshot | Rejected: community fork, no relational grouping |
| `objectbox` | Object, binary core | In Dart | Model-based | Snapshot | Rejected: binary distribution and separate terms |
| `sembast` | JSON document | In Dart | Manual | Single file | Rejected: 100k-session aggregation and migrations |
| `hive_ce` | Key-value | In Dart | Manual | Boxes | Rejected: same, plus weaker querying |

### The `drift_flutter` trap

`drift_flutter` 0.3.1 still depends on `sqlite3_flutter_libs` 0.6.0+eol and
`sqlcipher_flutter_libs` 0.7.0+eol. Both are marked end-of-life ("Not used
anymore, update to version 3.x of package:sqlite3 instead"). Depending on
`drift_flutter` therefore freezes SQLite at an unmaintained native shim.

The bootstrap is therefore explicit:

```dart
// Pseudocode: the actual path comes from the chosen library root.
final file = File(p.join(libraryRoot.path, '.ascbook', 'library.db'));
final db = AppDatabase(NativeDatabase.createInBackground(file));
```

- `sqlite3` 3.9.3 compiles SQLite through a Dart build hook (`hook/build.dart`)
  with the upstream amalgamation, or downloads a pinned prebuilt binary. Its
  default defines include `SQLITE_ENABLE_FTS5`, `SQLITE_ENABLE_RTREE`,
  `SQLITE_ENABLE_MATH_FUNCTIONS`, and `SQLITE_DQS=0`.
- Cost: a C toolchain on every build machine and CI runner, and a phase-0 proof
  that the hook works on Android, iOS, Windows, and Linux.
- Escape hatch: if the hook is not usable on a target, `sqlite3_flutter_libs`
  0.6.0+eol still resolves and works. Use it only as a dated debt item, because
  it will not receive updates.
- `NativeDatabase.createInBackground` keeps SQLite off the UI isolate. One
  writer, WAL mode, short transactions.

### Schema outline

The metadata model in [05](05-metadata-model.md) maps to tables, not one wide
row, so that author merges, tag counts, and grouping are queries.

| Table | Purpose | Key columns |
|-------|---------|-------------|
| `books` | Identity, file, bibliographic scalars, cover reference, hot sort keys | `id`, `fingerprint`, `format`, `file_path`, `title`, `sort_title`, `series_id`, `word_count`, `last_read_at`, `progress_percent`, `deleted_at` |
| `authors`, `book_authors` | Author entities with roles and order | `authors(id, name, sort_name)`, `book_authors(book_id, author_id, role, position)` |
| `identifiers` | ISBN/DOI/ASIN/etc. | `book_id`, `scheme`, `value`, `normalized` |
| `series` | Series identity, sortable | `id`, `name`, `sort_name` |
| `tags`, `book_tags` | Reader vocabulary, countable | `tags(id, name)`, `book_tags(book_id, tag_id)` |
| `collections`, `collection_books` | Reader shelves, many-to-many | `collections(id, name, position)` |
| `book_subjects` | Publisher subjects, filterable | `book_id`, `value` |
| `metadata_provenance` | Per-field origin, confidence, time | `(book_id, field)` primary key, `source`, `confidence`, `updated_at` |
| `metadata_locks` | Reader-edited fields automatic sources must not touch | `(book_id, field)` primary key |
| `reading_state` | Current position, furthest and accounted frontier, status, dates | `book_id`, `position_json`, `resume_json`, `progress`, `furthest_json`, `accounted_json`, `status` |
| `read_throughs` | One pass through a book; progress resets | `id`, `book_id`, `ordinal`, `started_at`, `finished_at`, `furthest_percent` |
| `bookmarks` | Reader bookmarks | `id`, `book_id`, `position_json`, `label`, `created_at` |
| `sessions` | One reading session | see below |
| `session_days` | Session apportioned by local date | see below |
| `reading_days` | Per-day totals plus the goal that was active | see below |
| `book_stats` | Derived per-book cache (time, pace, finish count) | `book_id`, `total_active_seconds`, `pace_value`, `pace_unit` |
| `settings` | Global settings as namespaced JSON | `key`, `value_json` |
| `book_settings` | Per-book appearance override | `book_id`, `override_json`, `updated_at` |
| `book_search` | Denormalized search text | `book_id`, `text` |

The three tables that carry the stats rules deserve explicit shape:

```sql
CREATE TABLE sessions (
  id                TEXT PRIMARY KEY,
  book_id           TEXT NOT NULL REFERENCES books(id),
  read_through_id   TEXT NOT NULL REFERENCES read_throughs(id),
  started_at_utc    INTEGER NOT NULL,
  ended_at_utc      INTEGER,
  end_reason        TEXT NOT NULL,   -- closed|backgrounded|screen_off|idle|exit|crash
  active_seconds    INTEGER NOT NULL,
  start_position    TEXT,
  end_position      TEXT,
  furthest_position TEXT,
  pages_read        INTEGER NOT NULL DEFAULT 0,
  words_read        INTEGER,
  jumps             INTEGER NOT NULL DEFAULT 0,
  device            TEXT,
  intervals_json    TEXT,            -- active intervals, for midnight apportioning; null after finalize
  checkpoint_at_utc INTEGER,         -- crash recovery
  recovered         INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE session_days (
  session_id     TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
  date           TEXT NOT NULL,      -- local ISO date
  active_seconds INTEGER NOT NULL,
  pages_read     INTEGER NOT NULL DEFAULT 0,
  words_read     INTEGER,
  PRIMARY KEY (session_id, date)
);

CREATE TABLE reading_days (
  date           TEXT PRIMARY KEY,
  active_seconds INTEGER NOT NULL,
  pages_read     INTEGER NOT NULL DEFAULT 0,
  words_read     INTEGER,
  goal_kind      TEXT NOT NULL,      -- minutes|pages
  goal_value     INTEGER NOT NULL,   -- in force for the day; frozen once the day ends
  goal_met       INTEGER NOT NULL DEFAULT 0
);
```

Invariants:

- **Soft delete.** Deleting a book with "keep stats" sets `deleted_at`; the row
  and its sessions survive so a re-import can reattach. Only "delete all app
  data" removes rows.
- **Duplicate detection is service-enforced.** Fingerprints are indexed, not
  unique: "Keep both" is an explicit reader choice (`FR-IMP-05`), so the
  database must allow it. The import service is the single place that decides
  Skip, Replace, or Keep both; nothing else inserts a book.
- **Hot sort keys are denormalized.** `last_read_at` and `progress_percent` live
  on `books` for `FR-LIB-02` sorting and the continue row, and are updated in
  the same transaction as `reading_state`. The rest sort with a join at 5,000
  rows.
- **Finished sessions are append-only.** Corrections delete a session or edit a
  book's dates; nothing rewrites history silently. The only update is finalizing
  the open row. `session_days` and `reading_days` are derived, except the goal in
  force for a day: past days are frozen, while today's row follows a goal change
  and recomputes `goal_met`.
- **Provenance is sparse.** A missing `(book_id, field)` row means the field is
  at its default/derived value. The API still returns the complete model
  (`FR-MET-08`); the table does not need 60 rows per book to say "nothing
  special".
- **Covers are files, not BLOBs.** `cover_path` points into the library's
  `covers/` directory. This keeps the database small, makes backup and cache
  eviction independent, and avoids loading images to render a list.

Indexes that matter:

```sql
CREATE INDEX books_fingerprint ON books(fingerprint);
CREATE INDEX books_recent ON books(deleted_at, last_read_at DESC);
CREATE INDEX books_sort_title ON books(sort_title);
CREATE INDEX sessions_book_time ON sessions(book_id, started_at_utc);
CREATE INDEX session_days_date ON session_days(date);
CREATE INDEX book_authors_author ON book_authors(author_id);
CREATE INDEX book_tags_tag ON book_tags(tag_id);
```

### Search

- **Library search** (`FR-LIB-04`, `NFR-PERF-04`) uses a `book_search` row per
  book, rebuilt in the same transaction as any metadata change: lowercase
  title, subtitle, authors, series, tags, normalized. Query with a bounded
  `LIKE '%term%'` and a limit. At 5,000 rows this is well under the 100 ms
  budget; measure before adding machinery.
- **FTS5 is available but not used for the library yet.** The SQLite build
  enables it by default, so if measurement fails, an external-content FTS5
  table and triggers can be added without changing the native build. This is a
  deliberate "measure first" decision, not an omission.
- **In-book search is engine-side.** `GalleySearch` and `PdfTextSearcher` own
  it. Do not copy 2-million-word book text into SQLite: it would multiply
  storage, slow imports, and duplicate an index the engines already build.

### Size estimate

| Data | Rows at the ceiling | Approx. size |
|------|---------------------|--------------|
| Books + joins + provenance | 5,000 books, ~300,000 provenance/lock rows | 40–60 MB |
| Sessions + day slices | 100,000 sessions, ~120,000 slices | 25–35 MB |
| Reading days | 5 years, ~1,800 rows | < 1 MB |
| Search rows | 5,000 | < 5 MB |
| **Total database** | | **~100 MB or less** |

That keeps the session and day data inside `NFR-RES-01`'s 100 MB line even at
the five-year ceiling, and the whole database — metadata included — lands around
the same figure, inside the scale targets. Covers and thumbnails live on disk
and are counted by `FR-DAT-01`'s used-space display, with the cache cap from
`NFR-RES-02`.

### Library folder

The library is self-contained:

```
<library root>/
  .ascbook/library.db        database (WAL alongside)
  books/<book-id>/<original name>
  covers/<book-id>.jpg
  covers/thumbs/<book-id>.jpg
  backups/
```

- On mobile the root is the app's documents directory. On desktop the reader
  chooses it (`FR-DAT-01`), and moving the folder keeps everything because the
  database moves with it (`FR-DAT-05`).
- SQLite locking over SMB/NFS is unsafe. Network roots are not supported in v1;
  a cloud-synced root gets the `FR-DAT-06` warning. That is honest: a database
  on a sync client is a corruption report waiting to happen.
- Manual file copies can capture a torn WAL. The in-app backup snapshots
  correctly; the UI says so.

### Backup and restore

1. `VACUUM INTO` a temporary database file (consistent snapshot while WAL is
   active).
2. Open the copy and run `PRAGMA integrity_check`; abort on anything but `ok`.
3. Write `manifest.json`: app version, schema version, counts, and SHA-256 per
   file.
4. Zip database, covers, manifest, and optionally book files (`archive`).
5. Restore extracts to a temporary directory, verifies the manifest and
   database, then swaps. The existing library is untouched until the swap
   succeeds (`NFR-REL-05`).

### Migrations

- `schemaVersion` on the drift database; step-by-step `onUpgrade`, never a
  destructive reset.
- Export schemas in tests (`drift_dev schema dump`) and verify each migration
  against a database created at the previous version.
- A failed migration opens read-only with a clear message and points at the last
  backup (`NFR-REL-04`); it never starts empty.

## 8. Architecture

### Shape

```
lib/
  main.dart
  app/            bootstrap, router, theme, l10n, error UI
  core/           clock, ids, hashing, logging, failures, db, isolate helpers
  features/
    library/      grid/list, detail, collections, search
    import/       pickers, queue, duplicates, folder watch
    reader/       shell, engine contract, session + progress trackers, settings
      engines/
        pdf/      pdfrx adapter
        epub/     galley adapter
    metadata/     probe, normalize, derive, cover, provenance
    stats/        queries, dashboard, goals, streaks, export
    settings/     global profile, per-book overrides
    backup/       archive, restore, diagnostics export
  ui/             shared widgets, design tokens, accessibility primitives
```

Feature-first, because the requirements are feature-shaped and each area gets
its own tests. `core/` holds only things with no product opinion.

### Reader contract

The shell does not know which engine is underneath.

```dart
abstract interface class ReaderEngine {
  Future<EngineBook> open(LibraryFile file, {String? password});
  Future<void> restore(BookPosition position);
  Future<void> applyAppearance(ResolvedAppearance appearance);
  Future<void> goTo(BookLocation location, {required NavigationKind kind});
  Future<SearchResults> search(String query);
  Future<List<OutlineEntry>> outline();
  Stream<ReaderEvent> get events;
  ReaderSnapshot get snapshot;
  Future<void> dispose();
}

sealed class ContentLocator {}
final class EpubLocator extends ContentLocator {
  final String spineHref; final int node; final int offset;
}
final class PdfLocator extends ContentLocator {
  final int page; final double offsetX, offsetY, zoom; final ViewMode mode;
}

final class BookPosition {
  final ContentLocator content;
  final double fraction;        // layout-independent, 0..1
  final int? chapterIndex;
}
```

- `ReaderShell` owns chrome, gestures, keyboard, progress display, bookmarks,
  appearance sheet, and semantics announcements. It is identical for both
  formats.
- Each adapter owns the engine's lifecycle, maps preferences, converts
  positions, and translates events.
- `NavigationKind` (`sequential`, `toc`, `slider`, `pageEntry`, `searchHit`,
  `bookmark`, `footnoteReturn`, `link`) is assigned by the shell, never guessed
  from the engine. This is what makes jump exclusion correct.
- The interface is also the test seam: a fake engine exercises the shell,
  trackers, and stats without a 200 MB fixture.

### Session tracker

One app-wide tracker, because focus and visibility are app-wide. It receives:

- `visible(bool)` — reader route active, app foreground, window focused.
- `activity(ActivityKind)` — tap, drag, scroll, select, key, accessibility.
- `position(PositionSnapshot)` — current fraction and content offset.
- `navigation(NavigationKind)` — to separate progress from pages read.

Rules are implemented once, from [06](06-reading-stats.md):

| Rule | Implementation |
|------|----------------|
| Starts when the book is visible and foreground | `visible && route == reader` |
| Any reading interaction resets idle | one timer at `lastEvent + 180 s`, not polling |
| Gap ≤ 180 s counts; longer gap ends the session | merge active intervals; close at `lastEvent`, not "now" |
| Background, screen off, sleep, focus loss end it immediately | lifecycle + window focus listeners |
| Under 30 s active is discarded | finalize check; position still saved |
| Checkpoint every 30 s and on page turn | open session row + `checkpoint_at_utc` |
| Crash recovers ≤ 30 s | startup finds an open session, closes it as `crash`, caps at checkpoint |
| Duration is monotonic | `Stopwatch`, never wall-clock subtraction |
| Midnight splits days, not sessions | apportion active intervals across local dates |
| Two books side by side | only the focused reader is visible; focus change closes one and opens the other |
| Negative or impossible duration is discarded | clock-jump guard, no repair |

Persistence: the tracker writes an open session row with intervals; finalize
updates it and inserts `session_days` + upserts `reading_days` in one
transaction. `session_days` is derived from the interval list, so a midnight
split is apportioned by actual active time, not by a pro-rata guess.

Tests are table-driven from the seven verification scenarios in
[06](06-reading-stats.md), plus 179/180/181 s boundaries, clock jumps, crash
replay, midnight, and two books.

### Progress tracker

Three values, deliberately separate:

- `furthest` — the furthest content offset in the current read-through. Drives
  progress. Any forward move updates it, jump included.
- `accounted` — the furthest offset whose content has been counted as read or
  deliberately skipped. Drives pages and words read.
- `current` — where the reader is now. Backtracking moves it down and changes
  nothing else.

The rules that make jumps harmless:

| Move | `furthest` | `accounted` | Pages / words |
|------|------------|-------------|---------------|
| Sequential forward past `accounted` | max | becomes the new offset | add the delta |
| Sequential forward below `accounted` (re-reading) | unchanged | unchanged | none |
| Jump forward past `accounted` | becomes the landing point | becomes the landing point | none — the gap was skipped |
| Jump backward | unchanged | unchanged | none |
| New read-through | reset to start | reset to start | reset |

Counter-example that shaped this: jump from 10% to 90%, then read to 95%. A
naive "sequential frontier" would count 5%, not 85%; an "accounted" frontier
counts 5% and never charges for the 80% that was skipped. Jumping back to 5% and
reading to 15% counts only the 3% beyond the previous frontier, not the re-read.

Pages read for EPUB = words advanced ÷ 300; for PDF = pages advanced. Pace uses
the same numerator over active time, excluding jumps (`FR-STA-10`). Finish
requires the *last* move to the end to be sequential, after reaching 98%; a jump
to the end offers "Mark as finished?" (`FR-STA-02`, [06](06-reading-stats.md)).

### Settings resolution

```
defaults (FR-SET-01)  ⊕  per-book overrides (FR-SET-02)  →  ResolvedAppearance
                                                              ↓
                                     Galley ReaderPreferences + GalleyLayout
                                     PDF viewer params + dim overlay
```

- Store overrides **per field**, present them as a whole modified profile. That
  supports either answer to OQ-6 without a migration; if the product decides
  all-or-nothing, the resolver changes, not the schema.
- Resolution is a pure function, unit-tested, cached per book and invalidated on
  any settings write.
- OS text scaling multiplies the reader's font size, clamped, and the UI says so
  when it is active (`FR-ACC-02`, `NFR-ACC-03`).
- Contrast validation runs before applying a custom theme; a failing pair shows
  a suggested alternative (`FR-TYP-08`, `FR-ACC-04`).
- Live apply uses the engines' preference setters, which keep position; there is
  no reload path.

### Metadata and import pipeline

```
pick / drop / share / folder watch
        ↓
  fingerprint (streaming SHA-256, isolate, progress)
        ↓
  probe (isolate)
    EPUB: EpubBook.readInfo(withCover: true) — metadata, version, rendition,
          direction, cover, DRM, diagnostics, content fingerprint
    PDF:  document info + XMP + page count/size, encryption state
        ↓
  normalize + derive (pure functions from 05)
        ↓
  cover (embedded → downscale; PDF → render page 1; else generated placeholder)
        ↓
  atomic copy: temp file → rename into books/<id>/
        ↓
  one transaction: book + authors + identifiers + subjects + provenance + locks
        ↓
  search row rebuild
```

- Duplicate by **file content** (`FR-IMP-05`): SHA-256 of the bytes, streamed in
  chunks, never the file name. Galley's `contentFingerprint` is useful for
  recognizing a repacked EPUB, but it is explicitly not cryptographic and is not
  the duplicate key.
- Replacement keeps id, position, bookmarks, and stats; refreshes file-derived
  fields only where no lock exists (`FR-MET-07`, `FR-STA-11`).
- Unreadable files get a row with `readable = false` and a reason, so the
  library can explain itself (`FR-IMP-07`, `FR-IMP-06`).
- Import runs off the UI isolate, one file at a time per worker, bounded
  concurrency; the library stays usable (`FR-IMP-09`).
- Cancellation removes the temp file and the row; atomicity is the temp-directory
  rule, not a cleanup job (`FR-IMP-11`, `NFR-REL-03`).
- `readInfo` is cheap and isolate-safe, which is why the shelf can show metadata
  before the reader ever opens the book.

Word count for EPUB (`FR-MET-04`) is extracted at import from linear spine items
using `html` 0.15.8, excluding `script`/`style`/nav, in the same isolate as the
probe. This also builds the spine → word-range map used for progress.

> Dependency note: the vendored Galley pins `xml ^6.5.0`, so the app must not add
> `xml 7.x` directly (and the vendored `pubspec.yaml` is where that pin lives).
> If we need XML parsing beyond Galley, pin `xml: ^6.5.0`. The `html` parser is
> independent of that constraint.

### Stats pipeline

**Write path** (per checkpoint, per page turn, at finalize):

```
tracker → session row update
        → session_days (midnight split)
        → reading_days upsert (with goal snapshot)
        → book_stats recompute (time, pace, finish count)
        → read_through update (furthest, finish)
```

One transaction. The UI listens to drift streams; nothing recomputes on the
widget side.

**Read path**:

- Period totals: `SUM(active_seconds)` and friends over `session_days` with a
  date index.
- Heatmap: `GROUP BY date` over `session_days`, last 12 months.
- Streak: distinct dates descending, walked in Dart; bounded by five years.
- Pace: last 30 days of sessions for the book, weighted by duration, ignoring
  sessions under 2 minutes and zero/negative progress; cached in `book_stats`
  and recomputed at session end and on open (`FR-STA-10`).
- Time left: remaining words/pages ÷ measured pace, with the fallback pace and
  the "estimate" label ([06](06-reading-stats.md)).
- Breakdowns: join sessions → books → authors/series/tags/collections. Grouping
  uses current metadata, so renaming an author regroups history immediately
  (`FR-STA-09`).

### State, routing, i18n, errors

- **Riverpod 3** providers per feature; `Notifier`/`AsyncNotifier` for reader and
  session lifecycles. No global singletons beyond the database and logger.
  Provider codegen is skipped initially to keep `build_runner` for drift only.
- **go_router** routes: `/library`, `/book/:id`, `/read/:id`, `/stats`,
  `/settings`, `/book/:id/metadata`; a shell route renders desktop sidebar or
  mobile navigation. Deep links serve "open with" and resume.
- **gen_l10n** (ARB) with ICU plurals/select; `intl` for dates and numbers; no
  hardcoded strings (`NFR-I18N-01`). RTL is a layout concern from day one
  (`NFR-I18N-05`), not a later pass.
- **Failures** are sealed types mapped to localized messages with a named action
  and a next step (`NFR-SUPP-02`). Logs exclude book text and redact paths to the
  library root (`NFR-PRIV-05`).
- **Concurrency:** UI isolate for rendering and gestures; database in a
  background isolate; imports and hashing in workers; Galley's own chapter
  isolates for layout. No `compute()` on book-sized payloads without a size
  check.

## 9. Packages

### Runtime

| Package | Version | License | Platforms | Role |
|---------|---------|---------|-----------|------|
| `pdfrx` | 3.7.0 | MIT | Android, iOS, Windows, macOS, Linux, Web | PDF engine |
| `pdfrx_engine` | 0.10.7 (transitive) | MIT | same | PDFium bindings and API |
| `pdfium_flutter` | 0.4.4 (transitive) | MIT | Android, iOS, Windows, macOS, Linux | PDFium binaries via build hooks |
| `galley` | 0.2.2+ascbook.1, pinned source | BSD-3 | Android, iOS, Linux, macOS, Windows | EPUB engine; vendored in `packages/galley/` as a path dependency, upstream `v0.2.2` |
| `drift` | 2.36.0 | MIT | Dart | Typed SQL and streams |
| `sqlite3` | 3.9.3 | MIT | Android, iOS, Windows, macOS, Linux | SQLite via build hook |
| `flutter_riverpod` | 3.5.0 | MIT | Flutter | State |
| `go_router` | 18.2.1 | BSD-3 | Flutter | Routing |
| `file_picker` | 13.6.3 | MIT | All targets | System picker |
| `desktop_drop` | 0.9.2 | MIT | Windows, macOS, Linux | Drag-and-drop |
| `receive_sharing_intent` | 1.9.0 | Apache-2.0 | Android, iOS | Share sheet |
| `windows_single_instance` | 1.2.0 | MIT | Windows | Forward "open with" to the running app |
| `window_manager` | 0.7.2 | MIT | Windows, macOS, Linux | Window size, restore, minimum |
| `wakelock_plus` | 1.8.2 | BSD-3 | All targets | Keep awake in the reader |
| `screen_brightness` | 2.1.12 | MIT | Android, iOS, Windows, macOS (no Linux) | In-reader dimming where the OS allows |
| `path_provider` | 2.1.6 | BSD-3 | All targets | App directories |
| `archive` | 4.7.1 | MIT | Dart | Backup zip |
| `crypto` | 3.0.8 | BSD-3 | Dart | Streaming SHA-256 |
| `image` | 4.13.1 | MIT | Dart | Cover decode, downscale, encode |
| `html` | 0.15.8 | BSD-3 | Dart | EPUB text extraction and word count |
| `uuid` | 4.7.0 | MIT | Dart | Book, session, read-through ids |
| `intl` | 0.20.3 | BSD-3 | Dart | Locale dates, numbers, plurals |
| `clock` | 1.1.3 | BSD-3 | Dart | Fakeable time in tests and trackers |
| `watcher` | 1.2.1 | BSD-3 | Windows, macOS, Linux | Watched-folder import |
| `fl_chart` | 1.3.2 | MIT | Flutter | Stats charts |
| `share_plus` | 13.3.1 | BSD-3 | All targets | Share exports on mobile |
| `url_launcher` | 6.3.3 | BSD-3 | All targets | External links after confirmation |
| `logging` | 1.3.0 | BSD-3 | Dart | Structured logs |
| `package_info_plus` | 10.2.2 | BSD-3 | All targets | Diagnostics export |
| `device_info_plus` | 13.3.0 | BSD-3 | All targets | Diagnostics export |

`material_ui` 1.14.0 arrives transitively through `pdfrx`; see §3 for the import
decision. It is BSD-3, from `flutter/packages`.

`galley` is not resolved from pub. The root `pubspec.yaml` declares it as a
path dependency on `packages/galley/`, and the vendored copy declares
`publish_to: none`. Its only dependencies are `meta` and `xml`; see the
vendoring plan in §6 for the pinned commit, included files, and patch policy.

### Development

| Package | Version | License | Role |
|---------|---------|---------|------|
| `drift_dev` | 2.36.0 | MIT | Codegen, schema export, migration tests |
| `build_runner` | 2.17.1 | BSD-3 | Codegen |
| `very_good_analysis` | 11.1.0 | MIT | Lints |
| `mocktail` | 1.0.5 | MIT | Fakes for engine and platform seams |
| `alchemist` | 0.15.0 | MIT | Golden tests for themes, scaling, RTL |
| `patrol` | 4.12.0 | Apache-2.0 | Native E2E on Android/iOS |
| `msix` | 3.18.0 | MIT | Windows packaging |

`flutter_test`, `integration_test`, and `flutter_localizations` come from the
SDK.

### Fonts

Bundle one serif, one sans, and one dyslexia-friendly family, all OFL-licensed,
with their license files in `NOTICE` and on the Flutter license page:

- Serif: Literata (OFL-1.1).
- Sans: Inter (OFL-1.1).
- Dyslexia-friendly: Atkinson Hyperlegible (OFL-1.1).

Device-installed fonts are a separate path (`FR-TYP-01`) and are listed, not
bundled. Custom font import (`FR-TYP-12`) copies the file into app storage and
shows the license note.

## 10. Platform integration

| Platform | File entry | Storage | Window / focus | Brightness | Packaging and toolchain |
|----------|------------|---------|----------------|------------|-------------------------|
| Android 10+ | Picker (SAF), share intent | App documents; copy from content URIs | Lifecycle and focus split sessions | `screen_brightness` | AAB, arm64/armv7/x86_64; PDFium ABIs; `receive_sharing_intent` |
| iOS 16+ | Document picker, share extension | App container; copy in | Scene phase and focus | `screen_brightness` | Xcode, signing, iPad pointer/keyboard |
| Windows 10 21H2+ | Picker, drag-and-drop, file association | Reader-chosen folder, database inside | `window_manager`, per-monitor DPI | `screen_brightness` | MSVC + Windows SDK, CMake, MSIX, `windows_single_instance` |
| Linux (Ubuntu 22.04+, Fedora 38+) | Picker, drag-and-drop, `.desktop` MIME | Reader-chosen folder, database inside | X11/Wayland; window manager | Overlay only (package has no Linux support) | clang, ninja, GTK 3; AppImage/deb decision pending |
| macOS | Deferred (OQ-9) | Sandbox + security-scoped bookmarks if enabled | Native window | Supported | Xcode; add only if decided |

Notes that change code:

- **Desktop "open with"** needs a single running instance, otherwise a second
  process opens the same library. `windows_single_instance` forwards the file
  path; the second window is not created. On Linux the `.desktop` entry passes
  the path as an argument and the app focuses the existing window.
- **Linux dimming** is an in-app overlay. `FR-NAV-09` is mobile-scoped, so this
  is not a gap, but the UI must not pretend the system brightness changed.
- **iOS storage** is not a general file system. Import always copies into the
  container; the "library folder" is the container's documents directory.
- **Android scoped storage** means the original URI may disappear; `FR-IMP-04`
  is implemented by the copy, which is also why the library survives a source
  deletion.
- **Per-monitor DPI** (`FR-NAV-13`): store window geometry in logical pixels and
  re-clamp on the target monitor; test a 150% → 100% move explicitly.

## 11. Testing and CI

Tests follow the risk, not a coverage number.

| Layer | What it proves | Tools | Gate |
|-------|----------------|-------|------|
| Unit: stats rules | Sessions, idle, midnight, streaks, pace, finish | `flutter_test`, `clock`, table-driven | Every rule and edge case in [06](06-reading-stats.md) has a test |
| Unit: progress | Furthest vs accounted frontier, jumps, re-reads, read-throughs | `flutter_test` | Property tests: progress never decreases, pages never negative, skipped content never counted |
| Unit: metadata | Normalization, precedence, locks, dates with precision | `flutter_test` | Each rule in [05](05-metadata-model.md) has a case |
| Unit: settings | Resolution, override, contrast validation | `flutter_test` | Same result for cached and fresh resolution |
| Database | Constraints, indexes, migrations, backup/restore | `drift_dev` schema export, `SchemaVerifier` | Migration from every released schema; restore leaves the original intact |
| Widget | Shell, chrome, keyboard, semantics, themes | `flutter_test`, `alchemist` | Goldens at 100%/200% text, LTR/RTL, four themes, phone/desktop |
| Engine integration | Corpus behavior, positions, search | Corpus manifest + runner | Spike criteria become regression tests |
| E2E | Import → read → change font → resume → stats | `patrol` (Android/iOS), `integration_test` (Windows/Linux) | Must pass on the release build, not debug |
| Performance | Open, page turn, search, dashboard, memory | Timeline + benchmark harness | `NFR-PERF-*` on reference devices |
| Accessibility | Semantics order, labels, focus, scaling | Semantics assertions + manual matrix | NVDA/Narrator, TalkBack, VoiceOver, Orca before release |

### Phase-0 baseline: vendored `galley`

Measured on 2026-12-17 with Flutter 3.50.3 / Dart 3.14.3, from
`packages/galley/`:

| Command | Result |
|---------|--------|
| `flutter pub get` | Resolved `meta`, `xml ^6.5.0`, `flutter_lints` |
| `flutter analyze` | `No issues found!` |
| `flutter test --exclude-tags heavy,golden --reporter compact` | **4,190 passed, 2 skipped, 0 failed** (3 m 02 s) |

The two skips are upstream corpus tests gated on `GALLEY_USER_EPUBS` and
`GALLEY_PUBLIC_CORPUS`. `heavy` and `golden` are excluded per upstream's
`dart_test.yaml`: goldens are pinned to Linux/Flutter 3.47.5 and heavy tests run
in sharded nightly jobs. The first run had three Windows-only failures (POSIX
path assumptions in a layering test and a temp-file lock in an isolate test);
two test-only patches fixed them, and no engine test was skipped to hide a
failure. A SHA-256 comparison confirmed every `lib/` and `corpus/` file is
byte-identical to the pinned tag.

This is a baseline, not the spike. The five-day protocol in §6 still gates phase
3 with our own 30-book corpus, position and progress checks, and the security
review.

CI shape:

| Job | Runner | Runs |
|-----|--------|------|
| Analyze + unit | Ubuntu (fast), Windows (paths/encoding) | Every push |
| Build | Windows (MSIX), Ubuntu (Linux bundle), macOS (iOS/macOS) | Every push on main, nightly on branches |
| Integration | Windows desktop, Android emulator | Every push on main |
| iOS integration | macOS + simulator | Nightly |
| Corpus + performance | Self-hosted desktop with the 30-book corpus | Nightly, plus release branches |

The corpus is not committed to the repository: it is a manifest of public-domain
and self-made files with SHA-256 hashes, downloaded or mounted in CI. That keeps
the repo small and the license clean.

## 12. Risks

| ID | Risk | Likelihood | Impact | Mitigation | Trigger to act |
|----|------|-----------|--------|------------|----------------|
| R1 | Galley (vendored copy) fails the spike or has layout/position gaps | High | Critical | Adapter; five-day spike runs against the vendored copy; patch budget ~10 engineer-days; fallback ladder keeps patching before replacing | Spike fails 2+ core criteria or the patch set crosses the budget |
| R2 | Galley's progress is layout-dependent | Medium | Critical | Build the word-offset map at import; use Galley progress only as a check | Progress moves > 0.1 pp after a font change |
| R3 | Flutter 3.50 upgrade breaks plugins or Material imports | Medium | High | Phase-0 upgrade branch, pin the SDK, migrate `material_ui` early | Analyze or build failure on a target |
| R4 | SQLite build hook fails on a platform or CI | Medium | High | Phase-0 proof; fallback to `sqlite3_flutter_libs` as dated debt | Hook build error on any target |
| R5 | PDFium size, build time, or memory | Medium | Medium | Benchmark the 200 MB fixture; cap caches; `dart_pdf_editor` fallback | First page > 3 s or > 400 MB |
| R6 | In-book EPUB search misses 500 ms at 1 M words | Medium | Medium | Progressive results, background search, measure early | p95 > 500 ms |
| R7 | Publisher CSS fidelity below the checklist | High | Medium | Diagnostics, reader override, corpus checklist, targeted patches in the vendored copy | < 90% on the checklist |
| R8 | Scope: two formats × four platforms × accessibility | High | High | Phase gates; the Should list is the buffer; one platform beta first | Any phase exit slips a week |
| R9 | Small plugins go stale (`screen_brightness` 34 stars, `windows_single_instance` 16) | Medium | Low | Wrap behind app interfaces; replaceable in a day | No release for 6 months |
| R10 | Font or third-party license gap | Low | Medium | OFL fonts, `NOTICE`, license page, review before release | Missing notice |
| R11 | Data loss on crash, migration, or restore | Low | Critical | Checkpoints, soft delete, verified backup, migration tests | Any lost session or library |
| R12 | Vendored copy diverges; upstream sync becomes expensive or upstream goes quiet | Medium | Medium | Patch policy (small, listed, upstreamed), one commit per patch, quarterly replay; the copy builds without upstream | Patch set > 15% of `lib/` or a sync takes > 2 days |
| R13 | Hostile EPUB input exploits the vendored parser (zip bomb, traversal, entities, network fetch, image bomb) | Medium | High | Security review in P0 with caps and tests; malformed samples in the spike corpus and regression suite | Any crafted file exceeds the memory ceiling or attempts a request |

## 13. Deliberately not used

| Not used | Why |
|----------|-----|
| WebView + epub.js / Readium WebView | No supported WebView on Windows/Linux; worse position, performance, and semantics |
| `epub_view` | Scroll-only, no pagination, no stable position model; relies on `flutter_html` |
| `flutter_readium`, `flureadium` | No Windows/Linux; `flureadium` is LGPL-3.0 |
| `sakura_epub` | WebView, no asserted license, mobile/macOS only |
| `syncfusion_flutter_pdfviewer` | Commercial license for a core capability |
| `pdfx` | No Linux |
| Isar, ObjectBox, Sembast, Hive | No SQL aggregation at 100k sessions; weaker migrations and backup |
| `sqlite3_flutter_libs`, `sqlite3_flutter_libs` via `drift_flutter` | End-of-life; superseded by `sqlite3` build hooks |
| Freezed, `json_serializable` (initially) | Drift generates data classes; Dart 3 sealed classes cover the rest; revisit if hand-written JSON grows |
| Riverpod generator (initially) | Keeps `build_runner` for drift only; manual providers are enough at this size |
| Firebase, analytics, crash reporting, `http` | Violates `FR-DAT-04` and `NFR-PRIV-01`; telemetry is opt-in at most |
| Galley TTS and highlights APIs | Present in the engine, deliberately not wired: TTS and annotations are out of v1 |
| OCR | Scanned PDFs are read as pages (`FR-PDF-12`), not converted |
| Cloud sync, accounts, OPDS | Out of scope; no server in v1 |

## 14. Delivery plan

Estimates assume one experienced Flutter engineer and include testing and
review; they are planning ranges, not commitments.

| Phase | Scope | Exit criteria | Risk retired |
|-------|-------|---------------|--------------|
| **P0 — Foundations** (1–2 weeks) | Upgrade to Flutter 3.50/Dart 3.14; build all four targets; SQLite hook; `pdfrx` smoke test; vendor Galley `v0.2.2` into `packages/galley/` (`VENDORED.md`, license page entry); vendored-copy security review; Galley spike; CI skeleton; `material_ui` decision | A blank reader opens one PDF and one EPUB from the vendored source on Android, iOS, Windows, Linux; vendored tests pass in CI; spike report with go/no-go | R1–R4, R13 |
| **P1 — Import and library** (3–4 weeks) | Schema, metadata pipeline, covers, duplicates, import UI, folder watch, library grid/list, search, sort, filter, detail, collections, tags | 200-book corpus audit meets 90% EPUB / 70% PDF metadata; `NFR-PERF-01/03/04/05`; import and library Must requirements | Metadata coverage, DB performance |
| **P2 — PDF reader** (2–3 weeks) | pdfrx adapter, modes, zoom, outline, thumbnails, search, selection, position, large files, spread | `FR-PDF-*` Must; `NFR-PERF-07/08/13` | PDFium build, memory |
| **P3 — EPUB reader** (3–5 weeks) | Integrate the vendored engine (`packages/galley/`, adapter), typography and themes, TOC, footnotes, images, position map, search, malformed books, RTL, patch policy in effect | `FR-EPUB-*` and `FR-TYP-*` Must; `NFR-PERF-08/09`; spike criteria as regressions; Galley tests + our patch tests green | R1, R2, R7, R12 |
| **P4 — Stats** (2–3 weeks) | Session tracker, progress, dashboard, goals, streaks, heatmap, per-book stats, breakdowns, export | Seven verification scenarios pass; `FR-STA-*` Must; `NFR-PERF-11` | Stats correctness |
| **P5 — Hardening** (2–3 weeks) | Accessibility audit, performance pass, backup/restore, packaging, diagnostics, i18n, release checklist | `NFR-ACC-*`, `NFR-REL-05`, store/MSIX/Linux packages, checklist from `NFR-SUPP-03` | Release risk |

Total: roughly **13–20 weeks**. P2 and P3 are parallelizable with a second
engineer, but P3 still waits for the spike.

## 15. Decisions requested

| ID | Decision | Recommendation | Cost of delaying |
|----|----------|----------------|------------------|
| D1 | Upgrade to Flutter ≥ 3.50 / Dart ≥ 3.14 | Do it now, phase 0 | Nothing resolves; all engine work is blocked |
| D2 | ~~Adopt Galley behind the spike gate~~ → **Decided 2026-12-17:** vendor Galley `v0.2.2` in `packages/galley/`, gated by the spike | Closed — see decision log | — |
| D3 | Use `drift` + `sqlite3` build hooks (C toolchain in CI) | Yes | Data layer and stats queries stay undecided; CI cannot be built |
| D4 | macOS out of v1 (OQ-9) | Out; revisit after v1 | Packaging and testing scope grows by a target |
| D5 | i18n via `gen_l10n` now | Yes; `slang` only if the ARB workflow hurts | Hardcoded strings accumulate and `NFR-I18N-01` fails late |
| D6 | Per-book overrides stored per field / presented as a profile | Yes (supports either answer to OQ-6) | A schema change later, or a surprising all-or-nothing override |
| D7 | Bundled fonts: Literata, Inter, Atkinson Hyperlegible | Yes, pending license review | Typography work starts with system fonts and rework |
| D8 | Confirm TTS and annotations stay out despite Galley support | Yes; do not wire the APIs | Scope creep into two deferred epics |
| D9 | Desktop packaging: MSIX for Windows, AppImage or deb for Linux | MSIX + one Linux format, chosen in phase 0 | File associations and "open with" cannot be tested |

### Decision log

| Date | ID | Decision | Consequence |
|------|----|----------|-------------|
| 2026-12-17 | D2 | Vendor Galley at tag `v0.2.2` (commit `d70ae99f9340d192959bcb8634fe6b9c3764787f`) into `packages/galley/` as source, rather than resolving it from pub. Adapter, five-day spike gate, patch policy, and fallback ladder remain. | The shipped EPUB engine is our code in our repo; the single-maintainer and upstream-churn risks become a tracked maintenance cost (§6 vendoring plan, R12, R13). Requirement docs 01–08 unchanged. |

## Appendix — Evidence

Versions, licenses, and platform declarations were read on 2026-12-15 from the
`pub.flutter-io.cn` package API and each project's GitHub repository. pub.dev's
own API returned HTTP 403 from this network.

| Package | Version | Published | License | Repository |
|---------|---------|-----------|---------|------------|
| `pdfrx` | 3.7.0 | 2026-12-11 | MIT | `espresso3389/pdfrx` |
| `pdfrx_engine` | 0.10.7 | 2026-12-11 | MIT | `espresso3389/pdfrx` |
| `pdfium_flutter` | 0.4.4 | 2026-11-17 | MIT | `espresso3389/pdfrx` |
| `galley` | 0.2.2 | 2026-12-14 | BSD-3 | `EduardoSA8006/galley` |
| `drift` / `drift_dev` | 2.36.0 | 2026-12-09 | MIT | `simolus3/drift` |
| `sqlite3` | 3.9.3 | 2026-12-06 | MIT | `simolus3/sqlite3.dart` |
| `sqlite3_flutter_libs` | 0.6.0+eol | 2026-02-15 | MIT | EOL, `simolus3/sqlite3.dart` |
| `flutter_riverpod` | 3.5.0 | 2026-11-06 | MIT | `rrousselGit/riverpod` |
| `go_router` | 18.2.1 | 2026-12-14 | BSD-3 | `flutter/packages` |
| `file_picker` | 13.6.3 | 2026-12-13 | MIT | `vicajilau/flutter_file_picker` |
| `desktop_drop` | 0.9.2 | 2026-10-20 | MIT | `MixinNetwork/flutter-plugins` |
| `window_manager` | 0.7.2 | 2026-12-01 | MIT | `leanflutter/window_manager` |
| `wakelock_plus` | 1.8.2 | 2026-10-22 | BSD-3 | `fluttercommunity/wakelock_plus` |
| `screen_brightness` | 2.1.12 | 2026-11-26 | MIT | `aaassseee/screen_brightness` |
| `fl_chart` | 1.3.2 | 2026-11-27 | MIT | `imaNNeo/fl_chart` |
| `archive` | 4.7.1 | 2026-11-13 | MIT | `brendan-duncan/archive` |
| `crypto` | 3.0.8 | 2026-10-26 | BSD-3 | `dart-lang/core` |
| `image` | 4.13.1 | 2026-11-14 | MIT | `brendan-duncan/image` |
| `html` | 0.15.8 | 2026-12-10 | BSD-3 | `dart-lang/tools` |
| `uuid` | 4.7.0 | 2026-12-09 | MIT | `Daegalus/dart-uuid` |
| `intl` | 0.20.3 | 2026-06-25 | BSD-3 | `dart-lang/i18n` |
| `clock` | 1.1.3 | 2026-08-28 | BSD-3 | `dart-lang/tools` |
| `watcher` | 1.2.1 | 2026-01-08 | BSD-3 | `dart-lang/tools` |
| `receive_sharing_intent` | 1.9.0 | 2026-06-24 | Apache-2.0 | `KasemJaffer/receive_sharing_intent` |
| `windows_single_instance` | 1.2.0 | 2026-06-16 | MIT | `SongbookPro/flutter_windows_single_instance` |
| `share_plus` | 13.3.1 | 2026-10-01 | BSD-3 | `fluttercommunity/plus_plugins` |
| `path_provider` | 2.1.6 | 2026-06-15 | BSD-3 | `flutter/packages` |
| `package_info_plus` | 10.2.2 | 2026-10-01 | BSD-3 | `fluttercommunity/plus_plugins` |
| `device_info_plus` | 13.3.0 | 2026-10-01 | BSD-3 | `fluttercommunity/plus_plugins` |
| `url_launcher` | 6.3.3 | 2026-10-02 | BSD-3 | `flutter/packages` |
| `logging` | 1.3.0 | 2024-10-17 | BSD-3 | `dart-lang/core` |
| `patrol` | 4.12.0 | 2026-11-24 | Apache-2.0 | `leancodepl/patrol` |
| `alchemist` | 0.15.0 | 2026-11-17 | MIT | `Betterment/alchemist` |
| `mocktail` | 1.0.5 | 2026-04-10 | MIT | `felangel/mocktail` |
| `very_good_analysis` | 11.1.0 | 2026-12-01 | MIT | `VeryGoodOpenSource/very_good_analysis` |
| `build_runner` | 2.17.1 | 2026-10-14 | BSD-3 | `dart-lang/build` |
| `msix` | 3.18.0 | 2026-06-27 | MIT | `YehudaKremer/msix` |
| `material_ui` | 1.14.0 | 2026-12-14 | BSD-3 | `flutter/packages` |

Rejected candidates verified for the comparison: `pdfx` 2.11.1 (MIT; no Linux),
`syncfusion_flutter_pdfviewer` 35.2.17 (commercial), `dart_pdf_editor` 16.4.0
(Apache-2.0, pure Dart), `epub_view` 3.3.0 (MIT), `flutter_readium` 0.10.2
(BSD-3; Android/iOS/Web), `flureadium` 0.19.6 (LGPL-3.0;
Android/iOS/macOS/Web), `sakura_epub` 0.1.3 (license not asserted).

Galley repository facts: created 2026-11-24, BSD-3, 10 open issues (mostly
performance), public API exported from `lib/galley.dart` including
`EpubBook`, `EpubInfo`, `GalleyController`, `GalleyReader`, `GalleySearch`,
`DocumentPosition`, `ReaderState`, `PageChangeOrigin`, `InteractionKind`, and
reader events; documented at `galley.eduardoalves.online`.

Vendoring pin, checked on 2026-12-17 from the GitHub API and the tag tarball:
tag `v0.2.2` resolves to annotated tag object
`3200b0fff89d51c116dd1eec455b9fc1b5c4b0af` and commit
`d70ae99f9340d192959bcb8634fe6b9c3764787f`. The tarball has 1,089 files:
`lib/` 196 files (~3.01 MB), `test/` 289 files (~3.9 MB), `corpus/` 38
files (~103 KB); `example/` 150, `benchmark/` 159, `tool/` 149, `doc/` 43,
`docs/` 35 files; `LICENSE`, `NOTICE`, `CHANGELOG.md`, and `README.md` at the
root; no `flutter:` section in `pubspec.yaml` and no root `assets/` directory.
Dependencies declared: `meta` and `xml ^6.5.0`. Five vendored tests that import
`doc/` or `tool/` (`test/docs/`, `test/tool/`) were dropped.
