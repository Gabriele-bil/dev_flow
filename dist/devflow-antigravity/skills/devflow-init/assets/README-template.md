# README Template (`devflow.init` → project root `README.md`)

Rules (`references/commit-plan.md` §3): no YAML frontmatter (GitHub renders it); DevFlow content inside `<!-- devflow-managed:start:readme -->` / `<!-- devflow-managed:end:readme -->`; a README the user had before init keeps its own content outside the markers; a stack-generator boilerplate README created in this run is replaced. Fill every `[…]` from interview answers and files on disk — commands only from `devflow/config.md` `## Commands`, `package.json` scripts and the rendered `Makefile`, never invented. Drop sections that do not apply (Makefile, Apps, Supabase).

```markdown
<!-- devflow-managed:start:readme -->
# [Project Name]

[1–2 sentences: domain + primary outcome (QA.1). Who it is for (QA.2 personas).]

## Features

| # | Feature | Status |
|---|---------|--------|
| 001 | [Foundation & auth] | planned |

Full roadmap: [`devflow/plans/project-blueprint.md`](devflow/plans/project-blueprint.md) · product spec: [`devflow/context/product.md`](devflow/context/product.md)

## Stack

| App | Path | Stack | Key choices |
|-----|------|-------|-------------|
| [app or —] | `[.]` | [Flutter 3.x / Dart 3.x] | [Riverpod 3 · freezed · slang · Supabase] |

## Architecture

[2–4 lines from Phase B2: pattern (AR.1), state (AR.2), data/auth (AR.3), routing (AR.4), boundaries (AR.5).]
Details: [`ARCHITECTURE.md`](ARCHITECTURE.md) · decision: [`devflow/adr/ADR-001-initial-architecture.md`](devflow/adr/ADR-001-initial-architecture.md)[ · pages: [`devflow/design/pages.md`](devflow/design/pages.md)]

## Prerequisites

- [Flutter SDK ≥ x.y (`flutter --version`) | Node ≥ x + pnpm ≥ y]
- [Supabase CLI + Docker (local stack) — Supabase projects only]
- [Environment: copy `.env.example` → `.env`; never commit secrets]

## Getting started

```bash
git clone [repo-url] && cd [project-slug]
[make setup | pnpm install]
[make run | pnpm dev]
```

## Commands

| Task | Command |
|------|---------|
| Format | `[make format | pnpm format]` |
| Lint / analyze | `[make lint | pnpm lint]` |
| Test | `[make test | pnpm test]` |
| Coverage | `[make coverage | pnpm test -- --coverage]` |
| Build | `[make build-apk / build-ipa / build-web | pnpm build]` |

[`make help` lists every Makefile target.]

## Development workflow (DevFlow)

Spec-driven pipeline, one feature at a time (`devflow/features/NNN_<slug>/`):

1. `/devflow-plan` — plans the next unblocked task (starts with `001`)
2. `/devflow-implement` → `/devflow-test` → `/devflow-ship` → `/devflow-pr`
3. Unattended to PR: `/devflow-auto devflow/features/NNN_<slug>/task.md` (or its `plan.md`, or a new idea)
4. New idea: `/devflow-task <idea>`; status: `/devflow-status`

Agent rules: [`AGENTS.md`](AGENTS.md) · docs index: [`devflow/README.md`](devflow/README.md)
<!-- devflow-managed:end:readme -->
```
