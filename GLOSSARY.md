# Mestiora

Mestiora is a local-first library and reader for EPUB, PDF, and text books, with each format read in a surface built for it. Its domain is keeping a reader's books, places, notes, and reading history together locally, and getting the reader back to the text.

## Library and metadata

**Managed Library**:
The reader-owned local collection of **Library Books** and their data. Books are copied into it, so the original file can move or be deleted without breaking anything.
_Avoid_: shelf (the library UI is not the library itself)

**Book**:
A single EPUB, PDF, or text work opened in Mestiora, whether imported into the **Managed Library** or opened in place as a **Transient Book**.

**Library Book**:
A **Book** imported into the **Managed Library**. Import is by content: a file whose content is already in the library is a duplicate and is skipped, never kept twice or replaced.

**Transient Book**:
A **Book** opened in place through the OS "open with" path. It is never copied into, or added to, the **Managed Library**.

**Book Format**:
One of EPUB, PDF, or Text. EPUB reflows; PDF is fixed-layout; Text covers plain text and Markdown, where Markdown is the same **Book Format** with a rendered preview, not a fourth format.

**Metadata**:
The bibliographic and file facts recorded for a **Book** — title, authors, publisher, date, language, description, series, identifiers, **Subjects**, and **Cover**. **Tags** are not metadata: they belong to the reader, not the file.

**Author**:
A credited entity linked to a **Book** with a role (author, editor, translator, illustrator, contributor) and an order. Authors can be renamed or merged library-wide.

**Series**:
A named sequence a **Book** belongs to, with a numeric position that may be fractional and a display label for non-numeric positions.

**Subject**:
A classification taken from the book file itself.
_Avoid_: tag

**Tag**:
A free-form label the reader puts on a **Book**; renaming a **Tag** onto an existing name merges them.
_Avoid_: subject

**Collection**:
A reader-created, ordered shelf of **Library Books**. A book can be in many **Collections**.
_Avoid_: folder, EPUB collection

**EPUB Collection**:
A **Collection** declared in an EPUB package's own metadata and attached to the book when detected.

**Identifier**:
A scheme-qualified ID for a **Book**, such as an ISBN, DOI, or URI. Identifiers are unique per scheme and normalized value.

**Cover**:
A **Book**'s cover image: embedded in an EPUB, rendered from a PDF's first page, or a generated placeholder when neither exists.

**Provenance**:
The recorded source of an individual **Metadata** field, shown per field. Reader edits are recorded as reader-sourced.

**Metadata Lock**:
Protection on a reader-edited field, so automatic or file-derived changes cannot overwrite it until it is unlocked, individually or all at once.

**Reading Status**:
A **Library Book**'s lifecycle state: `unread`, `reading`, `finished`, or `abandoned`. It follows **Progress** automatically — non-zero progress marks `reading`, full progress marks `finished`, and a `reading` book becomes `abandoned` after 7 days without reading — but the reader can still set it manually.
_Avoid_: progress

## Reading

**Reading Position**:
A **Book**'s saved place, expressed in its format's own terms: a text location for EPUB, a page for PDF, an offset for Text. Changing font, layout, theme, or window does not lose an EPUB place.

**Progress**:
The fraction of a **Book** at its most recent **Reading Position**. Going back to an earlier part lowers it; there is no furthest-position record.
_Avoid_: furthest progress, highest page reached

**Reader Chrome**:
The docked bars and panels around the page that fade away while reading and return on a tap or key.

**Table of Contents**:
An EPUB **Book**'s nested contents list, with the current entry marked. A book with no table of contents falls back to a list derived from its spine.
_Avoid_: outline

**Outline**:
A PDF document's built-in bookmark tree, used for navigation and page jumps.
_Avoid_: table of contents

**Library Search**:
Search over the **Managed Library** as a collection — title, subtitle, authors, series, tags, and identifiers — narrowing the books shown.
_Avoid_: search (unqualified), in-book search

**In-Book Search**:
Search inside the text of the one **Book** currently open. Only the EPUB reader has it.
_Avoid_: library search

**Book Note**:
The umbrella for a saved item attached to a place in a **Book**: a **Bookmark** or an **Annotation**. Always qualify which kind is meant.
_Avoid_: note (unqualified)

**Bookmark**:
A **Book Note** marking a **Reading Position** (EPUB) or page (PDF) to return to, deduplicated by position or page.

**Highlight**:
A marked span of EPUB text, shown in a color and possibly carrying note text.
_Avoid_: annotation, for a **Highlight** with no note body

**Annotation**:
A **Highlight** that carries a note body.
_Avoid_: highlight, for a **Highlight** with a body

**Read-Aloud**:
Listening to the open **Book** spoken by the device's speech engine from the visible position, fully offline. EPUB highlights and follows the spoken sentence; PDF and Text follow without highlighting.
_Avoid_: text-to-speech (the engine, not the activity)

**Reader Theme**:
The page background and text colors of a reader surface — built-in (Default, Sepia, Black, Dynamic) or custom. A **Reader Theme** is not the app's own light/dark appearance.
_Avoid_: app theme, theme (unqualified)

**Per-Book Override**:
Reader appearance and behavior (typography, **Reader Theme**, dim, keep-awake, auto-hide, orientation, margin) set for one **Book** instead of the global defaults. An override is visible while reading and resets to the defaults in one action.

**Reader Gesture**:
A configurable tap, horizontal page swipe, or edge slide on a reading surface that runs an action such as page navigation, brightness, volume, or **Quick Actions**.

**Quick Actions**:
The brightness and volume sliders and common reader actions reached through an edge gesture, a bound gesture, or the reader's Quick Actions entry without opening the main settings.

**Reading Soundtrack**:
An optional, off-by-default EPUB feature that sends chapter text to a reader-configured decision backend — the free Jev test model through OpenCode Zen by default, or an OpenAI-compatible model — to choose a few sparse **Soundtrack Cues**, then plays sparse instrumental loops from the optional downloadable catalog (or the reader's own imported music) only while the reading position is inside those cues. It is not continuous background music.
_Avoid_: ambient mode, background music (it is not always on)

**Soundtrack Cue**:
A planned section of one EPUB chapter, stored as passage numbers and character offsets, with a track id from the plannable catalog, volume, and reader-facing reason. A chapter has no fixed cue count, and no cue or set of cues may cover most of the chapter. A cue only plays while the reading position is within its range.

**Full-Book Index**:
The saved soundtrack plans for every spine item of one EPUB, created chapter by chapter by **Index full book** or accumulated during reading. Plans live in `soundtrack_plans` with a chapter fingerprint, cues, provider, model, and timestamp; they are validated on reopen, included in backups, and reused without planner calls while the chapter text is unchanged.

**Catalog Track**:
One of 30 downloadable sparse 1–2-instrument tracks built from public-domain, CC0, or CC BY recordings and listed in `assets/soundtrack/catalog.json` with artist, mood, instrumentation, loop length, license, attribution, and source URL. Tracks are downloaded on demand from the `soundtrack-catalog-v1` release and selected by the model through **Soundtrack Cues**; the app ships no bundled audio.

## Dictionary

**Dictionary**:
An installed StarDict package of headwords and definitions, imported locally and looked up offline.

**Active Dictionary**:
The single installed **Dictionary** used for lookup. There is at most one; removing it leaves none until another is selected.

**Dictionary Catalog**:
The browsable remote list of downloadable **Dictionary** packages (FreeDict and a bundled English source). Browsing and downloading are the only networked dictionary activity; lookup never uses the network.
_Avoid_: installed dictionary

## Reading statistics

**Reading Event**:
A flushed slice of active reading time for a **Book**, at the page reached when it was recorded. Statistics are built from events, not from guessed reading speed.
_Avoid_: session

**Reading Session**:
A continuous run of foreground reading activity, kept across page changes and ended by pausing, backgrounding, an idle gap, or leaving the reader.
_Avoid_: reading event

**Synthetic Page**:
A statistics-only page unit for EPUB and Text books, at 300 words per page. It exists for counting and pace; the reader never displays it. A PDF page is a real page, not a **Synthetic Page**.

**Pace**:
A **Book**'s measured reading speed — words per hour for EPUB and Text, pages per hour for PDF — estimated from recent **Reading Events**. Without enough data a labelled fallback estimate is used instead.
_Avoid_: stored pace (pace is derived, not recorded)

**Time Left**:
The estimated remaining reading time for a **Book**, derived from what remains unread divided by its **Pace**.

**Daily Goal**:
A minutes-per-day reading target, with date-aware history: a past day is judged against the goal that was in effect on that day, so raising the goal today does not rewrite yesterday. There is no pages-based goal.
_Avoid_: streak (a **Daily Goal** is not required for a **Streak**)

**Qualifying Day**:
A calendar day with at least one minute of active reading. It counts toward reading days and **Streaks** whether or not the **Daily Goal** was met.

**Streak**:
A run of consecutive **Qualifying Days**.

## Backup and sync

**Backup**:
A user-initiated local archive of the **Managed Library** — books, metadata, positions, notes, statistics, and settings — in a layout compatible with Readest, so each can restore the other's backups.
_Avoid_: sync

**Merge Restore**:
Restoring a **Backup** by adding new books and updating matching ones, merging reading state, tags, **Collections**, and notes into what is already there.

**Replace Restore**:
Restoring a **Backup** by first deleting all library data, then restoring the archive's books, notes, and statistics; settings are then overwritten by the archive's.

**Drive Sync**:
Opt-in replication through Google Drive of the books the reader selected for sync, and their library changes, between devices. Unselected books do not **Drive Sync**.
_Avoid_: backup, cloud library (unqualified)

**Cloud-Only Book**:
A **Library Book** known through **Drive Sync** whose file has not been downloaded on this device yet. It appears in the library without using local storage until opened.

**Sync Pass**:
One run of **Drive Sync** on a device, which pushes its local changes and merges the changes other devices pushed.
