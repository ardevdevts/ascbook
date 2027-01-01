# 07 — Backup and restore

Backups are user-initiated local zip archives. The layout mirrors Readest's
backup format, so Mestiora can restore a Readest backup and Readest can read
the files Mestiora writes.

Archives are written to `<library root>/backups/` with the name
`mestiora-backup-<UTC timestamp>.zip`.

## Archive layout

| Entry | Contents |
|-------|----------|
| `library.json` | One object per book in Readest's shape, plus a full Mestiora snapshot under `ascbook` (including book settings and saved soundtrack plans) |
| `statistics.json` | Books and their reading events, keyed by Readest MD5 |
| `settings.json` | App and reader theme modes, reader themes, typography, library view, reading preferences, speech settings, soundtrack preferences (without the API key), daily goal and its history |
| `<md5>/<file>` | The book file (optional) |
| `<md5>/cover.<ext>` | Cover file |
| `<md5>/config.json` | Reading progress, position, status, dates, and non-deleted book notes |

A backup can exclude book and cover files; metadata, positions, notes,
statistics, and settings are always included. Book files are stored without
recompression.

### Readest identifiers

Readest keys books by a partial MD5 of the file, not by the full content hash.
Mestiora computes the same value: the first 1 KiB plus 1 KiB blocks at offsets
`1024 << (2 × i)` for `i = −1…10`. This MD5 is stored on the book row so later
backups do not recompute it, with a fallback derived from the Mestiora
fingerprint when the file is unavailable.

A meta hash is also written from title, authors, and identifiers, as Readest
expects.

## Creating a backup

1. Each active book gets or reuses its Readest MD5.
2. `library.json` is built from the current metadata and reading state.
3. `statistics.json` streams the reading events through a callback so a large
   history is not held in memory.
4. `settings.json` is written from the settings controller's snapshot.
5. For each book, the file and cover are copied into its MD5 directory and
   `config.json` is written.
6. The zip is streamed to a temporary file and renamed when complete.

The Settings screen shows progress per item and reports the book count and the
saved path.

## Inspecting a backup

Before restoring, the app opens the archive and shows a preview:

- Whether it is a Mestiora or Readest backup.
- Book and event counts.
- Whether settings and book files are included.

Malformed JSON, archives with none of the three top-level JSON files, and zip
entries with absolute paths or `..` segments are rejected.

## Restoring

Restore runs in two modes:

- **Merge** — adds new books and updates matching ones. Existing reading state,
  tags, collections, and notes are merged.
- **Replace** — deletes all library data first, then restores the archive's
  books, notes, and statistics. Settings are kept and then overwritten by the
  archive's settings.

Books are matched by content fingerprint, then Readest MD5, then id. Staged
files are copied to a temporary directory, the database work runs in one
transaction, and files are moved into place after the commit. Replace mode also
removes old book files that are not in the restored set.

Metadata is replaced when the book is new, in replace mode, or when the
archive's `metadataUpdatedAt` is at least as new as the local book. Reading
state, progress, tags, collections, and notes merge. In replace mode notes
replace rather than merge.

Statistics are re-imported from `statistics.json`; derived aggregates are
recomputed.

Restoring a Mestiora backup reports books added, books updated, events
imported, and whether settings were restored.

Saved soundtrack plans ride inside each book's `ascbook` snapshot. When the
snapshot contains `soundtrackPlans`, restore replaces that book's plans and
keeps only plans whose tracks are available on the restoring device: bundled
works, installed downloaded catalog tracks, or imported custom tracks. A plan
referencing a track missing on the new device is dropped so the chapter can be
planned again; the audio files themselves are never restored.

### Readest backups

When `library.json` has no `ascbook` snapshot, the entry is treated as a
Readest book:

- Title, author(s), tags, publisher, description, series, index, subjects,
  language, and publication date are converted.
- Progress comes from the Mestiora extras when present, otherwise from
  Readest's progress pair or fraction.
- `booknotes` in `config.json` become notes and bookmarks.
- Entries without a hash are skipped.

Readest import does not bring identifiers, collections, word count, or page
count.

## What backup does not include

- Imported font files. Fonts are registered from device-local paths and are
  not portable; the settings snapshot intentionally omits them.
- The reader status-bar item selection.
- Installed dictionaries and the dictionary catalog.
- The sleep-timer selection during read-aloud (it is not persisted at all).
- The soundtrack API key. The portable settings include the soundtrack switch,
  provider, endpoint, model, and volume, but the key stays on the device that
  entered it; restoring keeps the current device's key.
- Soundtrack audio: downloaded catalog MP3s under
  `.ascbook/soundtracks/catalog/`, imported My music files under
  `.ascbook/soundtracks/custom/`, and their registry rows. The app's six
  bundled excerpts are part of the app, not the archive. Book snapshots keep
  soundtrack plans, but restore drops plans whose tracks are missing on the
  restoring device; readers can re-download catalog tracks or re-import their
  own files, then re-plan those chapters.
- Anything on a server: backups are local files. Restoring on another machine
  requires copying the archive.

Replace mode keeps app settings and does not delete dictionaries or imported
fonts.

## Related behavior

- Deleting a book asks whether to keep its statistics. Kept statistics are not
  automatically reattached by fingerprint on a later import.
- Deleting all data removes the database and the library folder, resets
  settings, and is not recoverable except from a backup.
