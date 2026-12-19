# AscBook — Requirements & User Stories

Status: Draft v0.5 · Last updated 2026-12-19

AscBook is a local-first reader for PDF and EPUB. It aims at two things: a
reading surface that disappears behind the text, and reading statistics that
hold up when you look at them closely. Documents 01–08 are the product
specification for v1: what the app must do and why. Document 09 is the
technology proposal: with what, and where the risk is.

## Read in this order

| # | Document | What it answers |
|---|----------|-----------------|
| 01 | [Vision and scope](01-vision-and-scope.md) | Why this product exists, the principles behind it, which platforms v1 targets, what is in and out |
| 02 | [Personas and journeys](02-personas-and-journeys.md) | Who we build for, and the end-to-end paths they take through the app |
| 03 | [Functional requirements](03-functional-requirements.md) | Numbered, prioritized requirements by area — the v1 contract |
| 04 | [User stories](04-user-stories.md) | Stories with acceptance criteria, traced back to requirements |
| 05 | [Metadata model](05-metadata-model.md) | The complete book metadata schema, its sources, and its rules |
| 06 | [Reading stats](06-reading-stats.md) | Definitions, formulas, and edge cases that make the numbers trustworthy |
| 07 | [Non-functional requirements](07-non-functional-requirements.md) | Performance, accessibility, privacy, compatibility targets |
| 08 | [Roadmap and open questions](08-roadmap-and-open-questions.md) | Deferred scope, future candidates, decisions still to make |
| 09 | [Technology proposal](09-technology-proposal.md) | How v1 would be built: engines, data layer, architecture, packages, risks. A companion, not part of the product contract |
| 10 | [Text-to-speech](10-text-to-speech.md) | Post-v1 feature spec: offline reading aloud with the device speech engine, reader controls, settings, and technical design |

Document 09 answers "with what" and may change without changing a requirement.
Documents 01–08 answer "what" and "why", and are the contract.

## Conventions

**Identifiers.** Requirements are `FR-<AREA>-<NN>`, user stories are
`US-<AREA>-<NN>`, non-functional requirements are `NFR-<AREA>-<NN>`, and open
questions are `OQ-<NN>`. IDs are stable: never renumber, retire instead.

| Area | Meaning |
|------|---------|
| IMP | Import and file handling |
| LIB | Library and organization |
| PDF | PDF reading |
| EPUB | EPUB reading |
| TYP | Typography and appearance |
| NAV | Navigation and reading flow |
| STA | Reading statistics |
| MET | Metadata |
| SET | Settings |
| DAT | Data, backup, privacy |
| ACC | Accessibility |
| TTS | Text-to-speech |

**Priorities.**

| Priority | Meaning |
|----------|---------|
| Must | v1 cannot ship without it. A gap here is a release blocker. |
| Should | Committed to v1, but droppable under schedule pressure without breaking the product promise. |
| Could | Backlog. Listed so it is not lost, not promised. |

**Traceability.** Every Must and Should requirement is covered by at least one
user story. Every story lists the requirements it covers. A requirement with no
story is either underspecified or unnecessary — fix one or the other.

**Acceptance criteria are normative.** Prose explains intent; the criteria in
the stories are what "done" means. Where a rule is quantitative — session
length, streak, pace — the definition lives in
[06-reading-stats.md](06-reading-stats.md) and is referenced, not restated.

**No technical detail in 01–08.** No packages, schemas, or file formats beyond
what a reader must know (EPUB reflows, PDF does not). Metadata fields are named
because they are product-visible; how they are stored is not decided there.
Document 09 carries the technical choices and is allowed to change without
changing a requirement.

## Status of this draft

Everything here is `Proposed`. Nothing is agreed or implemented yet. Open
questions that block a decision are collected in
[08-roadmap-and-open-questions.md](08-roadmap-and-open-questions.md) rather than
scattered through the requirements.

| Version | Date | Change |
|---------|------|--------|
| 0.1 | 2026-12-15 | First draft: scope, personas, 128 requirements, 79 stories, metadata and stats definitions |
| 0.2 | 2026-12-15 | Technology proposal added; requirements and stories unchanged |
| 0.3 | 2026-12-17 | Technology proposal (09): EPUB engine decision — vendor Galley v0.2.2 at a pinned commit, spike still gates; requirements and stories unchanged |
| 0.4 | 2026-12-17 | Phase-0 vendoring executed at `packages/galley/`; proposal records the baseline verification. Requirements, stories, and stats rules unchanged |
| 0.5 | 2026-12-19 | Document 10 added: offline text-to-speech feature spec (device engine, configurations, technical design) |
