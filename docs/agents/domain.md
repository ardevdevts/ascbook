# Domain Docs

How the engineering skills should consume this repo's domain documentation when exploring the codebase.

## Before exploring, read these

- **`GLOSSARY.md`** at the repo root, or
- **`GLOSSARY-MAP.md`** at the repo root if it exists: it points at one `GLOSSARY.md` per context. Read each one relevant to the topic.
- **ADRs in Linear**: ADRs for this repo live as Linear issues, not as files — there is no `docs/adr/` directory to read. Read the ADR issues that touch the area you're about to work in, and reference them by their Linear identifier and title. See `docs/agents/issue-tracker.md` for how issues work here.

**ADRs are Linear issues.** When a decision warrants an ADR, publish it as a Linear issue (title stating the decision, body in the ADR format: context, decision, why) instead of creating a markdown file under `docs/adr/`. Do not create ADR files in the repo. When code later moves on from an ADR, write a new superseding ADR issue rather than silently editing the old one's decision.

If any of these files don't exist, **proceed silently**. Don't flag their absence; don't suggest creating them upfront. The `/domain-modeling` skill (reached via `/grill-with-docs` and `/improve-codebase-architecture`) creates `GLOSSARY.md` lazily when terms get resolved, and creates ADRs as Linear issues when a decision actually gets made.

## File structure

Single-context repo (this repo):

```
/
├── GLOSSARY.md
├── docs/agents/
│   └── domain.md        ← this file; ADRs are Linear issues, not docs/adr/*.md files
└── src/
```

Multi-context repo (presence of `GLOSSARY-MAP.md` at the root; generic template only — this repo is single-context, and its ADRs are Linear issues in either case):

```
/
└── GLOSSARY-MAP.md    ← points to one GLOSSARY.md per context; ADRs are Linear issues, not files
```

## Use the glossary's vocabulary

When your output names a domain concept (in an issue title, a refactor proposal, a hypothesis, a test name), use the term as defined in `GLOSSARY.md`. Don't drift to synonyms the glossary explicitly avoids.

If the concept you need isn't in the glossary yet, that's a signal: either you're inventing language the project doesn't use (reconsider) or there's a real gap (note it for `/domain-modeling`).

## Flag ADR conflicts

If your output contradicts an existing ADR (a Linear issue — cite its identifier and title), surface it explicitly rather than silently overriding:

> _Contradicts ADR \<id\> "<title>" in Linear, but worth reopening because…_
