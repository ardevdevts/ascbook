# Agent Notes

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
- Run relevant non-GUI checks and report their results; state clearly when app-level verification remains for the user.
