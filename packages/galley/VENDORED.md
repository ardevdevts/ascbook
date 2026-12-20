# Vendored dependency: `galley`

This directory is a pinned copy of upstream Galley plus the small local patches
listed below. It is part of AscBook's source tree; it is not fetched from pub.dev.
Imports remain `package:galley/galley.dart`.

## Provenance

| Item | Value |
|------|-------|
| Upstream | `https://github.com/EduardoSA8006/galley` |
| Tag | `v0.2.2` |
| Commit | `d70ae99f9340d192959bcb8634fe6b9c3764787f` |
| Annotated tag object | `3200b0fff89d51c116dd1eec455b9fc1b5c4b0af` |
| Vendored on | 2026-12-17 |
| License | BSD-3-Clause; `LICENSE` and `NOTICE` copied verbatim |

## What is here

| Path | Files | Note |
|------|-------|------|
| `lib/` | 196 | Engine source, byte-for-byte from the tag |
| `test/` | 284 | Upstream suite minus two governance-only directories (see patches) |
| `corpus/` | 38 | Test corpus, byte-for-byte from the tag |
| root | 7 | `pubspec.yaml`, `analysis_options.yaml`, `dart_test.yaml`, `LICENSE`, `NOTICE`, `CHANGELOG.md`, `README.md` |

Not copied: `example/` (150 files), `benchmark/` (159), `tool/` (149), `doc/`
(43), `docs/` (35), `.github/`, and upstream's other packaging/documentation
files.

**Fidelity check:** a SHA-256 comparison against the tag tarball found all 196
`lib/` files and all 38 `corpus/` files byte-identical. In `test/`, exactly five
files were removed and two patched (both listed below).

## Local patches

1. `pubspec.yaml`: version changed to `0.2.2+ascbook.1`, `publish_to: none`
   added. No dependency or API change.
2. Removed `test/docs/` and `test/tool/` (5 files). They test the upstream
   repository itself (documentation-tree parity, README links, tool generators)
   and import the excluded `doc/` and `tool/` trees. Every engine test remains.
3. `test/architecture/layering_test.dart`: normalize Windows `\` paths to
   POSIX `/` before matching. Upstream assumes `/`; on Windows every
   Flutter-importing file was reported as a layering violation.
4. `test/features/reader/data/isolate_chapter_source_test.dart`: make the temp
   directory cleanup best-effort with retries. A Windows isolate keeps the file
   handle until process exit, so unconditional deletion failed in `finally`.
5. This `VENDORED.md` added.
6. `lib/src/features/reading/domain/reading_text.dart`: no per-node note-mark
   scan in `_roles` when the document has no note-related `epub:type` token or
   `role` attribute, and no language attribute lookup when it has no
   `lang`/`xml:lang`; same output, less work per chapter.
7. `lib/src/features/reader/data/chapter_pipeline.dart`: transient 16 MiB cache
   of chapters loaded by `stats()` and not yet requested by layout (cleared on
   `restyle` and `close`), so the first pagination does not read, parse, match
   and style the same chapters again.
8. `lib/src/features/style/domain/text_run.dart`, `reader_preferences.dart`,
   `preference_pass.dart`: new `overridePublisherLayout` preference; when set,
   inline-only `blockquote` paragraphs lose their horizontal margins, so
   Calibre-converted books that wrap every paragraph in a `<blockquote>` do not
   shift the text column right. The app enables it for reflowable books.

The packaging and test patches (1–4) fix Windows portability and provenance;
patches 6 and 7 are small engine performance fixes, candidates to offer
upstream.

## Patch policy

- One local patch per commit, with a reason recorded here. Keep the diff against
  upstream small: it is what makes the next sync expensive.
- Fixes useful to every Galley user go upstream as a PR and leave our patch list
  once a tag containing them is imported.
- Fixes specific to AscBook (progress hooks, diagnostics, API additions) stay
  here and are listed above.
- No drive-by refactors or formatting passes.

## Upstream sync

Import a new tag as one commit, then replay the patch list. Sync quarterly, or
immediately for a correctness or security fix. If upstream disappears, this copy
builds on its own. If the license changes or the API is rewritten, we are already
forked and can stop syncing.

The app's license page must keep listing Galley, the hyphenation patterns, and
the Unicode data attributions from `NOTICE`.

## Verification

Run from `packages/galley` with Flutter 3.50.3 / Dart 3.14.3:

- `flutter pub get` — resolved (`meta`, `xml ^6.5.0`, `flutter_lints`).
- `flutter analyze` — `No issues found!`
- `flutter test --exclude-tags heavy,golden --reporter compact` —
  **4,190 tests passed, 2 skipped, 0 failed** (3 m 02 s). The two skips are
  upstream corpus tests that require `GALLEY_USER_EPUBS` / `GALLEY_PUBLIC_CORPUS`
  environment variables. `heavy` and `golden` tags are excluded per upstream's
  `dart_test.yaml`: goldens are pinned to Linux/Flutter 3.47.5, heavy tests run
  in sharded nightly jobs.

The first full run had three failures, all Windows-specific: two in
`test/architecture/layering_test.dart` (POSIX path assumptions) and one in
`test/features/reader/data/isolate_chapter_source_test.dart` (a temp-directory
file lock). They are fixed by patches 3 and 4 above; the final run is green. No
engine test was skipped to hide a failure.

The phase-0 baseline and the engine choice are described in
`docs/02-architecture.md` and `docs/04-readers.md`.
