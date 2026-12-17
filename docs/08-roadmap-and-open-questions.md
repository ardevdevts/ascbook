# 08 — Roadmap and open questions

## Release shape

**v1** is every `Must` requirement in [03](03-functional-requirements.md), plus
the `Should` requirements that fit without weakening the core. A `Should` that
ships half-built is worse than one deferred; when in doubt, cut it and keep the
promise intact.

The two things v1 must be known for: a reading surface that disappears, and
statistics that are honest. Everything else is negotiable.

## After v1

Candidates, in rough order of value to the personas. None of these is committed,
and each has a prerequisite that must be true before it can start.

| Candidate | Why it matters | Prerequisite |
|-----------|----------------|--------------|
| Highlights, notes, annotations | Daniel cites; Priya marks passages | A position model that survives layout changes (v1 EPUB position work) and an export format |
| Text-to-speech | Mira reads while walking; Sam uses it as an accessibility aid | Reader text extraction and a position model that can follow speech |
| Online metadata lookup | Fixes the 10% of EPUBs and 30% of PDFs with bad data | Provenance, field locks, and a proposal-and-accept flow ([05](05-metadata-model.md)) |
| Edition and work grouping | Priya owns two editions of the same book; stats should combine | `work_id` populated, plus a merge and split UI |
| Cloud sync and accounts | Reading across phone and desktop | Conflict rules for position, stats, and metadata; a privacy model; a server |
| Fixed-layout EPUB and comics (CBZ) | Illustrated books and graphic novels | A page-based EPUB path distinct from reflow |
| Dictionary and translation | Daniel reads foreign-language papers | Licensed data or a network service, plus a privacy decision |
| Library sharing and OPDS | Importing from catalogs | Network access and a catalog format decision |
| Reading-year summary | Priya's year in review, shareable | Stats export and image generation |
| Widgets and quick resume | Mira opens straight into her book from the home screen | Platform-specific work; no new data |
| Manual reading-session entry | Readers who read print too | A session model that accepts manual records without corrupting pace |

## Explicitly not doing

| Item | Why |
|------|-----|
| DRM circumvention | Legally and ethically out. Protected books are rejected, not opened |
| Ads or sponsored recommendations | Breaks the "page is the product" principle |
| A store or subscription | Different product with different economics |
| AI summarization or chat over books | Network dependency and a privacy surface the product does not need |
| Social profiles and public progress | No accounts, no server, no audience |
| Web app | Native reading performance and file access matter more |

## Open questions

Each one blocks a decision somewhere in the spec. The "lean" column is the
current working answer, not a decision.

| ID | Question | Why it matters | Lean |
|----|----------|----------------|------|
| OQ-1 | Is a 180-second idle threshold right, or should it be 300? | Too short loses slow reading; too long inflates time. Affects every stat | 180 s, revisit after usability testing |
| OQ-2 | Should a streak require the daily goal, or any reading? | Changes what the streak means and how it is marketed in the UI | Any reading (60 s); goal stays separate |
| OQ-3 | Should EPUB show reference page numbers at all, or only percentage and time left? | Reference pages help readers who think in pages, but they are not real pages and can confuse | Show as optional, off by default |
| OQ-4 | Does import copy files by default, or should linking be an option? | Copying protects the library but doubles storage; linking saves space and breaks on cleanup | Copy by default; linking not in v1 |
| OQ-5 | Do abandoned books count in averages and time-to-finish? | Excluding them flatters the numbers; including them may discourage marking books abandoned | Excluded from finish metrics, included in time totals |
| OQ-6 | Is per-book override all-or-nothing, or per setting? | All-or-nothing is simpler to explain but surprises readers who change one thing | Whole appearance profile, with a visible "modified" state |
| OQ-7 | Is PDF night mode a dim overlay, an invert, or a tint? | Inverting breaks figures and photos; dimming may not be enough in the dark | Dim overlay, with a tint option if testing demands it |
| OQ-8 | Do annotations belong in v1? | Daniel wants them; they add a data model, sync implications, and export rules | No; v1 ships without and reserves the fields |
| OQ-9 | Is macOS in v1? | The codebase can build it, but it is unverified and adds a fourth desktop target | Not committed; decide before beta |
| OQ-10 | Which languages ship in v1? | Localization affects layout, fonts, and stats formatting | English only; architecture ready for more |
| OQ-11 | Should the app ever collect telemetry? | Useful for fixing crashes; conflicts with the local-first promise | Opt-in crash reports only, if at all |
| OQ-12 | How should two editions of the same work be shown before work grouping exists? | Priya's duplicate editions may split stats and confuse series progress | Separate books with a "possible duplicate" hint |

## Before implementation

1. **Audit a corpus.** Run 200 real books (100 EPUB, 100 PDF) through the
   metadata rules in [05](05-metadata-model.md) and measure the coverage targets
   in [01](01-vision-and-scope.md). If EPUB title/author/cover coverage is below
   90%, the fallbacks need work before the reader does.
2. **Test the stats rules on paper.** Walk the seven verification scenarios in
   [06](06-reading-stats.md) with a stopwatch and a real book. Fix definitions
   before they become code.
3. **Resolve OQ-1, OQ-2, OQ-6, OQ-7.** These four change user-visible behavior
   and are cheap to decide now, expensive to change later.
4. **Validate the journeys.** Run J1–J6 in [02](02-personas-and-journeys.md) as
   paper prototypes with five readers, at least one low-vision reader.
5. **Then ticket.** Break the `Must` stories into implementation tickets, one
   epic at a time, starting with import and the EPUB reader — the two paths that
   make the product real.
