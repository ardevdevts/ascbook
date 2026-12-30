# Issue tracker: Linear

Issues for this repo live in Linear. Reference issues by their Linear
identifier (e.g. `ASC-123`) and URL, not by GitHub issue numbers.

## Conventions

- **Create an issue**: create a Linear issue in the repo's team/project
  with a clear title and a markdown description. _(Fill in: workspace,
  team key/name, and default project if any — edit this file once known.)_
- **Read an issue**: fetch the issue by identifier or URL, including its
  description, comments, labels, state, and relations.
- **List issues**: query Linear for open issues, filtered by team,
  project, label, or state as needed.
- **Sub-issues / parent**: use Linear sub-issues under a parent issue;
  where unavailable, put `Part of <parent-id>` at the top of the child.
- **Blocking**: use Linear's blocked-by relations where available; where
  unavailable, put `Blocked by: <id>, <id>` at the top of the child body.
  A ticket is unblocked when every blocker is closed/cancelled.
- **Comment**: add a comment to the issue.
- **Apply / remove labels**: set the issue's labels in Linear (see
  `docs/agents/triage-labels.md` for the triage vocabulary).
- **Close**: comment with the explanation, then move the issue to a
  terminal state (Done, or Canceled if it will not be actioned).
- **ADRs**: architecture decision records for this repo are Linear
  issues, not files under `docs/adr/`. See `docs/agents/domain.md` for
  when an ADR is warranted and what it should contain.

## Pull requests as a triage surface

**PRs as a request surface: no.** Pull requests live in GitHub, but they
are not triaged as feature requests here; issues live in Linear.

## When a skill says "publish to the issue tracker"

Create a Linear issue.

## When a skill says "fetch the relevant ticket"

Read the Linear issue by the identifier or URL given.

## Wayfinding operations

Used by `/wayfinder`. The **map** is a single Linear issue holding the
Notes / Decisions-so-far / Fog body, with child issues as tickets.

- **Map**: a single issue labelled `wayfinder:map`.
- **Child ticket**: a sub-issue of the map (or listed in the map body
  with `Part of <map-id>`). Labels: `wayfinder:<type>`
  (`research`/`prototype`/`grilling`/`task`).
- **Blocking**: as in **Blocking** above.
- **Frontier query**: the map's open child issues with no assignee and
  no open blocker, in map order; the first wins.
- **Claim**: assign the issue to yourself — the session's first write.
- **Resolve**: comment with `<answer>`, close the issue, then add a
  context pointer under the map's `## Decisions so far` heading.
