# Consumer Project Layout (v3.0)

Single source of truth for consumer repository file layout, frontmatter, recursive directory indexes, ownership, and legacy path mapping. Referenced by skills, hooks, scripts, and `validate-consumer-paths.sh`.

**Current layout version:** `3` (recorded as `**Layout version:** 3` in `devflow/config.md`). Legacy 2.x paths are **not supported** at runtime — skills fail fast and direct the user to `/devflow-setup`.

---

## Root Allowlist (D1)

Only these Markdown files are permitted in consumer repository root:

| File | Owner | Reason in root |
| --- | --- | --- |
| `AGENTS.md` | DevFlow (managed blocks) + User | Single agent context file (read by Claude Code and Antigravity; replaces `CLAUDE.md` and `GEMINI.md`) |
| `README.md`, `CHANGELOG.md`, `LICENSE`, `CONTRIBUTING.md` | User | Standard repository, package registry, and release-tool conventions |
| `DESIGN.md`, `PRODUCT.md` | `impeccable` (preferred) or `devflow` fallback | `impeccable` reads/writes them at project root (and per UI app root in monorepo) |
| `ARCHITECTURE.md` | `devflow` | System architecture overview visible at repository entry |

Platform files inside `.github/` (e.g. `.github/SECURITY.md`, issue/PR templates) stay where GitHub requires them. `CLAUDE.local.md` (local personal overrides) is untouched and never migrated or deleted.

---

## Directory Tree

### Single-app repository

```text
<project-root>/
├── AGENTS.md
├── README.md, CHANGELOG.md, LICENSE, CONTRIBUTING.md
├── DESIGN.md, PRODUCT.md            ← UI adapters only (owner: impeccable | devflow)
├── ARCHITECTURE.md                  ← DevFlow (verified Mermaid + system map)
└── devflow/
    ├── README.md                    ← root index: one row per section
    ├── config.md                    ← includes **Layout version:** 3
    ├── playbook.md                  ← AI anti-pattern playbook (ADR 0036; queried via playbook.sh)
    ├── follow-ups.md                ← deferred work registry: what / why / why deferred, one FU-NNN per entry (ADR 0049; follow-ups.sh)
    ├── rules/                       ← optional project guard rules, one per file (event bash|edit, pattern, action warn|block; read by the Bash/Edit guard hooks; `devflow.learn rule`)
    ├── docs-audit.md                ← generated doc-drift report (ADR 0035; devflow.docs audit)
    ├── test-quarantine.md           ← E2E specs failing after 3 fixes + pre-existing flakes (path | reason | date | feature)
    ├── context/
    │   ├── README.md
    │   ├── constitution.md          ← non-negotiable engineering rules
    │   ├── registry.md              ← reusable patterns, components, shared services
    │   └── product.md               ← product domain, features, status (distinct from PRODUCT.md)
    ├── architecture/
    │   └── README.md                ← index pointing to /ARCHITECTURE.md
    ├── design/
    │   ├── README.md                ← index pointing to /DESIGN.md, /PRODUCT.md, ui-guidelines.md
    │   └── ui-guidelines.md         ← stack-specific UI implementation rules (UI adapters)
    ├── adr/
    │   ├── README.md                ← ADR index table (ADR, Title, Status, Date, Scope, ~Tokens)
    │   └── ADR-NNN-<slug>.md
    ├── docs/                        ← user/project Markdown docs; recursive README.md per subdir (D9)
    │   ├── README.md
    │   └── <subdir>/README.md …
    ├── ideas/
    │   ├── README.md
    │   └── <slug>.md
    ├── mockups/                     ← devflow.mockup (optional)
    │   ├── README.md
    │   └── <slug>/
    │       ├── README.md
    │       ├── spec.md              ← per-page behaviour spec: actions, real logic, MOCK(P-NN.AN) ledger
    │       └── site/                ← html target only: static mockup (code, not indexed)
    ├── plans/
    │   ├── README.md
    │   └── *-blueprint.md
    ├── features/
    │   ├── README.md                ← generated from .devflow-state.json + task.md/plan.md headers
    │   └── NNN_<slug>/
    │       ├── task.md
    │       ├── plan.md
    │       └── verification.md
    └── board/                       ← generated static HTML board (excluded from doc indexing)
```

### Monorepo differences (D2, D3)

```text
<project-root>/
├── DESIGN.md, PRODUCT.md            ← shared brand, tone, and cross-app tokens
├── ARCHITECTURE.md                  ← system-wide topology and cross-app communication
├── <ui-app-path>/                   ← e.g. apps/web/ (UI adapter)
│   ├── ARCHITECTURE.md              ← app-internal architecture
│   ├── DESIGN.md                    ← app visual system (Extends: ../../DESIGN.md)
│   └── PRODUCT.md                   ← app design brief (Extends: ../../PRODUCT.md)
├── <api-app-path>/                  ← e.g. apps/api/ (non-UI adapter)
│   └── ARCHITECTURE.md              ← app-internal architecture only (no DESIGN.md/PRODUCT.md)
└── devflow/
    ├── architecture/
    │   └── README.md                ← indexes /ARCHITECTURE.md + every app's ARCHITECTURE.md
    └── design/
        ├── README.md                ← indexes root + every UI app's DESIGN.md / PRODUCT.md + guidelines
        ├── ui-guidelines.md         ← shared UI implementation guidelines
        └── apps/
            ├── README.md
            └── <app>.md             ← per-app UI implementation guidelines
```

Note on product files: `PRODUCT.md` (root or `<app>/PRODUCT.md`, written by `impeccable` or DevFlow fallback) is the **design brief** (brand, audience, platform). `devflow/context/product.md` is the **DevFlow product spec** (domain, features, status). Indexes and `AGENTS.md` always distinguish them in one line.

---

## Frontmatter & Backlink Contract (D8)

Every Markdown document inside `devflow/` — **except** `devflow/config.md`, `devflow/docs-audit.md`, `devflow/test-quarantine.md`, `**/README.md`, `devflow/features/NNN_*/*`, and `devflow/board/**` — must start with YAML frontmatter and a backlink to its folder index:

```markdown
---
summary: Stack-specific UI implementation rules (code token paths, component library, states, a11y).
read_when: Before writing or modifying UI files ([ui] in plan.md).
updated: 2026-12-05
owner: devflow
---
> Index: [design/README.md](README.md)
```

| Field | Required | Values / Format |
| --- | --- | --- |
| `summary` | Yes | One concise sentence describing file content |
| `read_when` | Yes | Short trigger rule for index-first selection |
| `updated` | Yes | `YYYY-MM-DD` |
| `owner` | Optional | `devflow` \| `impeccable` \| `user` |

Files outside `devflow/` (`ARCHITECTURE.md`, and DevFlow-written `DESIGN.md` / `PRODUCT.md`) carry the YAML frontmatter (`summary`, `read_when`, `updated`, `owner: devflow`) **without** a backlink line. Files written by `impeccable` (`owner: impeccable`, no DevFlow frontmatter) are **never modified** by DevFlow; `devflow/design/README.md` describes them via entries derived from `devflow/config.md`.

---

## Index Contract (`README.md`) (D9, D11)

Every directory under `devflow/` (at any depth, excluding `features/NNN_*` and `board/`) has a generated `README.md` with a managed block:

```markdown
<!-- devflow-managed:start:index -->
# <Section> — Index

| File | Summary | Read when | ~Tokens |
| --- | --- | --- | --- |
| [constitution.md](constitution.md) | Non-negotiable engineering rules | Before planning or reviewing architecture | 450 |
<!-- devflow-managed:end:index -->
```

Rules:
1. **Generated, never hand-edited:** `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/docs-index.sh"` generates/updates managed blocks recursively while preserving user notes outside the markers. `docs-index.sh --check` fails (exit 1) on missing frontmatter, missing backlink, missing subdirectory `README.md`, stale index, or missing expected app files.
2. **Token estimate:** `words * 1.33` rounded to integer.
3. **Subdirectories:** listed in parent `README.md` as `[<subdir>/README.md](<subdir>/README.md)`.
4. **Special indexes:**
   - `devflow/architecture/README.md` and `devflow/design/README.md` read `devflow/config.md` (`## Apps` in monorepo mode) to list root and per-app files outside `devflow/`.
   - `devflow/features/README.md` is generated from `.devflow-state.json` and `task.md`/`plan.md` headers (no `README.md` inside `features/NNN_*`).
   - `devflow/adr/README.md` uses the extended ADR table (`| ADR | Title | Status | Date | Scope | ~Tokens |`) inside its managed index block.
5. **Versioned in git (D11):** All Markdown files under `devflow/`, generated `README.md` indexes, `ARCHITECTURE.md`, `DESIGN.md`, `PRODUCT.md`, and `.impeccable/design.json` are tracked in git (never gitignored).

---

## Path Ownership & Legacy Mapping (v2 → v3)

| Artifact | v3 Path | Legacy v2 Path (removed) | Owner | Read by |
| --- | --- | --- | --- | --- |
| Project README | `README.md` (DevFlow part in `readme` managed block) | *(none)* | `devflow.init` (Step 3) | Humans, new contributors |
| Agent instructions | `AGENTS.md` | `CLAUDE.md`, `GEMINI.md` | `devflow.setup`, `devflow.init` | Host (always loaded) |
| Configuration | `devflow/config.md` | `.devflow/config.md` | `devflow.setup`, `devflow.init` | All pipeline skills, hooks, scripts |
| Constitution | `devflow/context/constitution.md` | `constitution.md` | `devflow.setup`, `devflow.init` | `plan`, `discover`, `blueprint`, `plan-reviewer` |
| Pattern registry | `devflow/context/registry.md` | `REGISTRY.md` | `devflow.setup`, `implement`, `ship`, `learn` | `task`, `plan`, `implement`, `beautify`, `ship`, `code-reviewer` |
| Product spec | `devflow/context/product.md` | `docs/product.md` | `devflow.setup`, `devflow.init` | `task`, `brainstorm`, `blueprint`, `discover`, reviewers |
| System architecture | `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`) | *(none)* | `init`, `setup`, `discover`, `ship` | `plan`, `plan-reviewer`, `blueprint`, `doctor` |
| Design system | `DESIGN.md` (+ `<ui-app>/DESIGN.md`) | `docs/design.md` *(removed)* | `impeccable`, fallback `devflow` | `plan`, `implement`, `beautify`, `doctor` |
| Design brief | `PRODUCT.md` (+ `<ui-app>/PRODUCT.md`) | — | `impeccable`, fallback `devflow` | `impeccable`, `plan`, `implement`, `beautify` |
| UI implementation rules | `devflow/design/ui-guidelines.md` (+ `apps/<app>.md`) | *(none)* | `devflow.setup`, `devflow.init` + UI adapters | `plan` (`[ui]`), `implement` (`[ui]`), `beautify` |
| Page inventory | `devflow/design/pages.md` | *(none)* | `devflow.init` (Phase A2, UI adapters) | `devflow.init` Step 4 (UC/AC + page coverage), `plan` Step 4e (`P-NN` cited in `task.md`) |
| ADRs | `devflow/adr/ADR-NNN-*.md` | `docs/adr/ADR-NNN-*.md` | `devflow.discover`, `devflow.init` | `task`, `plan`, `board`, `doctor` |
| Project docs | `devflow/docs/**` | `docs/**`, extra root `*.md` | User + `devflow.setup` migration | Index-first (`devflow/docs/README.md`) |
| Ideas & blueprints | `devflow/ideas/*.md`, `devflow/plans/*.md` | `devflow/ideas/*.md`, `devflow/plans/*.md` | `brainstorm`, `blueprint` | Index-first, `task`, `board` |
| Mockup behaviour specs | `devflow/mockups/<slug>/spec.md` (+ `site/` html target) | *(none)* | `devflow.mockup` | `task` (source file: UCs cite `P-NN.AN`), `mock-ledger.sh` |
| Features | `devflow/features/NNN_*/` | `devflow/features/NNN_*/` | `task`, `plan`, `implement`, `test`, `ship`, `pr` | Pipeline skills, `board`, `devflow-state.sh` |
