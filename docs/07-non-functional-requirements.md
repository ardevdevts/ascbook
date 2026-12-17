# 07 — Non-functional requirements

Targets, not aspirations. Each one is measurable, and each one has a device
class attached, because "fast" means nothing without a reference point.

Reference devices: a mid-range Android phone from 2022 (4 GB RAM, 90 Hz),
an iPhone 12, a 4-core / 16 GB Windows laptop, and a 4-core Linux desktop.
Where a target is not met on the weakest reference device, the feature is not
done.

## Performance (NFR-PERF)

| ID | Target | Measured on |
|----|--------|-------------|
| NFR-PERF-01 | Cold start to an interactive library: under 2.0 s with 2,000 books | All reference devices |
| NFR-PERF-02 | Warm start to the last book's position: under 800 ms | Mobile |
| NFR-PERF-03 | Library scrolling at 60 fps with covers loaded; no visible stutter while scrolling 2,000 items | All |
| NFR-PERF-04 | Search-as-you-type results in under 100 ms at 2,000 books | Desktop and mobile |
| NFR-PERF-05 | Sort or filter change reflected in under 150 ms at 2,000 books | All |
| NFR-PERF-06 | Import a 10 MB EPUB in under 1 s; a 200 MB PDF in under 10 s, excluding copy time, with progress shown throughout | Desktop |
| NFR-PERF-07 | Open an EPUB to first page in under 1.5 s; open a 200 MB, 300-page PDF to first page in under 3 s | All |
| NFR-PERF-08 | Page turn perceived as instant: under 100 ms for PDF, under 150 ms for EPUB reflow | All |
| NFR-PERF-09 | Typography change applies in under 200 ms with no position loss | All |
| NFR-PERF-10 | In-book search returns first results in under 500 ms for a 100,000-word EPUB | Mobile |
| NFR-PERF-11 | Stats dashboard renders in under 500 ms with 50,000 sessions | Desktop and mobile |
| NFR-PERF-12 | Window resize reflows without visible stutter and settles in under 100 ms | Desktop |
| NFR-PERF-13 | Memory while reading a 200 MB PDF stays under 400 MB; library browsing stays under 250 MB | Mobile |
| NFR-PERF-14 | No background CPU use when the reader is idle and the app is not visible | All |

## Scale (NFR-SCALE)

| ID | Target |
|----|--------|
| NFR-SCALE-01 | 5,000 books in one library; performance budgets measured at 2,000 and verified at 5,000 |
| NFR-SCALE-02 | 100,000 sessions and five years of history without query or dashboard degradation |
| NFR-SCALE-03 | A single PDF up to 500 MB and an EPUB up to 200 MB |
| NFR-SCALE-04 | A single EPUB up to 2 million words |

## Reliability and data integrity (NFR-REL)

| ID | Target |
|----|--------|
| NFR-REL-01 | Position saved such that a crash loses at most the current page |
| NFR-REL-02 | Stats checkpointed every 30 s, so a crash loses at most 30 s of reading |
| NFR-REL-03 | Imports are atomic: a crash mid-import leaves no partial book and no orphaned file |
| NFR-REL-04 | A corrupt library index is detected at launch and rebuilt from book files without losing positions or stats where recoverable |
| NFR-REL-05 | Backup verifies the archive before restore; a failed restore leaves the existing library untouched |
| NFR-REL-06 | No operation that can fail silently: every failure surfaces a message the reader can act on |
| NFR-REL-07 | Zero data loss across 1,000 close/reopen cycles, including forced kills, font changes, and library moves |

## Accessibility (NFR-ACC)

| ID | Target |
|----|--------|
| NFR-ACC-01 | WCAG 2.2 AA for the app interface: contrast, focus, labels, target size, motion |
| NFR-ACC-02 | Every interactive target at least 44 × 44 dp (touch) and clearly focusable (pointer) |
| NFR-ACC-03 | Full function at 200% display scaling and 200% text scaling with no clipping or unreachable controls |
| NFR-ACC-04 | Complete keyboard operation with visible focus and no traps outside modals |
| NFR-ACC-05 | Screen-reader support verified with TalkBack, VoiceOver, NVDA or Narrator, and Orca |
| NFR-ACC-06 | Reduce-motion honored: no page-turn animation, no chrome fades, no parallax |
| NFR-ACC-07 | EPUB text exposed in reading order; reading position announced on navigation |
| NFR-ACC-08 | Contrast warnings for custom colors, with a suggested accessible alternative |

## Internationalization (NFR-I18N)

| ID | Target |
|----|--------|
| NFR-I18N-01 | Every user-visible string externalized; no hardcoded text in the interface |
| NFR-I18N-02 | Locale-aware dates, numbers, and relative times |
| NFR-I18N-03 | Week start and month names follow the locale in stats |
| NFR-I18N-04 | Pluralization handled per language, not by string concatenation |
| NFR-I18N-05 | UI direction is not hardcoded; full RTL mirroring is supported |
| NFR-I18N-06 | Book language drives hyphenation, article stripping, and reading direction |
| NFR-I18N-07 | v1 ships in English; adding a language requires no code change |

## Privacy and security (NFR-PRIV)

| ID | Target |
|----|--------|
| NFR-PRIV-01 | No account, no server, no network request for import, reading, search, metadata, or stats |
| NFR-PRIV-02 | No telemetry by default; any future telemetry is opt-in, described in plain language, and off until enabled |
| NFR-PRIV-03 | Book content, positions, and stats never leave the device except through an explicit export or backup |
| NFR-PRIV-04 | PDF passwords are held in memory for the session only, never written to disk or logs |
| NFR-PRIV-05 | Logs and diagnostics exclude book text; file paths are redacted to the library root |
| NFR-PRIV-06 | Exports warn that they contain the reader's library and reading history |

## Compatibility (NFR-COMPAT)

| ID | Target |
|----|--------|
| NFR-COMPAT-01 | EPUB 2.0.1 and EPUB 3.0–3.3, reflowable; DRM-protected books rejected |
| NFR-COMPAT-02 | PDF 1.4–2.0, including linearized files and password-protected files; no JavaScript execution, no form filling |
| NFR-COMPAT-03 | Fonts: TTF and OTF for custom fonts; embedded EPUB fonts honored when publisher styling is on |
| NFR-COMPAT-04 | Android 10 (API 29) and newer |
| NFR-COMPAT-05 | iOS and iPadOS 16 and newer |
| NFR-COMPAT-06 | Windows 10 21H2 and newer |
| NFR-COMPAT-07 | Linux: Ubuntu 22.04, Fedora 38 and newer, X11 and Wayland |
| NFR-COMPAT-08 | Layout from 320 dp phones to 4K desktop windows, including split-screen and resizable windows |
| NFR-COMPAT-09 | Files imported from external storage, cloud-synced folders, and "open with" share intents |

## Storage and battery (NFR-RES)

| ID | Target |
|----|--------|
| NFR-RES-01 | Stats storage under 100 MB for 100,000 sessions |
| NFR-RES-02 | Thumbnail and render cache capped at 500 MB with automatic eviction and a visible size |
| NFR-RES-03 | Reading for one hour uses less than 5% battery on the reference phone at medium brightness |
| NFR-RES-04 | No wake locks left behind after leaving the reader; keep-awake is released on background |
| NFR-RES-05 | Library storage growth reported after import, with the copy cost shown before a large import |

## Supportability (NFR-SUPP)

| ID | Target |
|----|--------|
| NFR-SUPP-01 | A diagnostics export with app version, OS, library counts, and recent logs, containing no book text |
| NFR-SUPP-02 | Error messages name the failed action and the next step; no bare error codes |
| NFR-SUPP-03 | Every requirement in this spec has a verifiable acceptance path, used as the release checklist |
