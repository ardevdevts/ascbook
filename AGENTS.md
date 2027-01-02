# Agent Notes


### VERY IMPROTANT DO NOT BUILD THE APP IF YOU ARE NOT THE REVIEWER, YOU ARE ONLY ALLOWED TO TEST AND ANALYZE

## Commits

Use Conventional Commits for every commit.

- Format: `<type>(optional scope): <short summary>`
- Types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`.
- Keep the summary short and in the imperative mood.
- Do not add a paragraph body or AI attribution footers.
- Make small, focused commits instead of one large commit. Split related work into separate commits, each with a single purpose, and do not bundle unrelated changes together.
- Example: `feat(library): add search, filters, sorting, and view modes`

## App verification

- Leave app launches and visual/UI checks to the user. Do not use Open Computer Use to launch, inspect, or interact with the app for verification.
- Do not run `flutter build`, `flutter install`, or other builds that share build outputs while the user has a running app process (such as `flutter run` / hot reload). Let the user rebuild or hot reload.
- Run relevant non-GUI checks and report their results; state clearly when app-level verification remains for the user.

## Agent skills

### Issue tracker

Issues are tracked in Linear. See `docs/agents/issue-tracker.md`.

### Triage labels

Default triage labels — `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context — one `GLOSSARY.md` at the repo root; ADRs are Linear issues, not `docs/adr/` files. See `docs/agents/domain.md`.
