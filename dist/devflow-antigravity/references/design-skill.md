# Design Skill — impeccable

Sole owner of how DevFlow coordinates UI design artifacts with [impeccable](https://github.com/pbakaus/impeccable) (Apache-2.0, external — never vendored) and enforces DevFlow fallbacks (ADR 0030). Skills touching UI (`devflow.setup`, `devflow.init`, `devflow.mockup`, `devflow.plan`, `devflow.implement`, `devflow.beautify`, `devflow.ship`) follow this contract.

## Availability

- **Available:** skill `impeccable` listed among host's available skills (Claude Code: `impeccable` or `impeccable:impeccable`; Antigravity: `impeccable`).
- **UI adapter:** any adapter whose `ADAPTER.md` declares `**UI adapter:** yes` (today `angular`, `nextjs`, `flutter`, `threejs`; impeccable covers web + native iOS/Android). `**UI adapter:** no` (e.g. `nestjs`) → never applies.
- Not available mid-pipeline → never install mid-pipeline; only `devflow.setup` installs (**Install** below). Missing `DESIGN.md`/`PRODUCT.md` on a UI app stops `devflow.plan` and fails `devflow.doctor` (run `/devflow-setup`).

## Install (devflow.setup, UI adapter only)

Automatic, no question — UI adapter chosen = consent. Once per repo (monorepo: repo root, never per app), project scope so teammates get it from git:

| Route | When | Command (repo root) |
| --- | --- | --- |
| npx | `node` on PATH | `npx -y impeccable install --yes --providers=<claude\|antigravity> --scope=project` → `.claude/skills/impeccable/` or `.agents/skills/impeccable/` |
| plugin CLI | Claude Code, no `node` | `claude plugin marketplace add pbakaus/impeccable --scope project` then `claude plugin install impeccable@impeccable --scope project` → `.claude/settings.json` |
| none | Antigravity, no `node` | No install — hint `npx impeccable install` in notify block; write DevFlow fallback files |

- Exit ≠ 0 → no retry loop: report command + error line and fall back to DevFlow templates (`owner: devflow`).
- Success → notify files to commit + `.impeccable/` runtime entries in `.gitignore` + opt-out note.

## Guaranteed Design Context Files (D2, D4, ADR 0030)

Every UI project (and every declared UI app in a monorepo) **always** has `PRODUCT.md`, `DESIGN.md`, and stack UI guidelines:

| File | Preferred Writer | Fallback Writer (`owner: devflow`) | Holds |
| --- | --- | --- | --- |
| `PRODUCT.md` (root; `<app>/PRODUCT.md` in monorepo) | `/impeccable init` | `devflow.setup` / `init` (`assets/DESIGN-PRODUCT.template.md`) | Design brief: platform, audience, brand commitments |
| `DESIGN.md` (root; `<app>/DESIGN.md` in monorepo) + `.impeccable/design.json` | `/impeccable document` | `devflow.setup` / `init` (`assets/DESIGN.template.md`) | Visual system: colors, typography, spacing, components |
| `devflow/design/ui-guidelines.md` (monorepo: `devflow/design/apps/<app>.md`) | DevFlow + UI adapter (`UI-GUIDELINES.template.md`) | `devflow.setup` / `init` | Stack binding: theme location, shared libs, async states, a11y, i18n |
| `devflow/design/pages.md` (optional; one file, `App` column in monorepo) | `devflow.init` Phase A2 | — | Screen contract: per page `P-NN` information, states, actions, permissions, owning tasks (ADR 0050) |

**Ownership rule (ADR 0030):**
- DevFlow writes `DESIGN.md` / `PRODUCT.md` **only when they do not exist and `impeccable` cannot** (unavailable, Antigravity without Node, user declines, greenfield `devflow.init`, or `.devflow-run.json` run mode).
- Files written by DevFlow carry `owner: devflow` in frontmatter using exact Stitch / `impeccable:product-schema 1` layout so `impeccable` reads and later replaces them cleanly.
- DevFlow **never** overwrites a `DESIGN.md` or `PRODUCT.md` lacking `owner: devflow` (owned by `impeccable`).
- `PRODUCT.md` (design brief) ≠ `devflow/context/product.md` (DevFlow feature/domain roadmap): never merge or derive one from the other.

## Monorepo Per-App Resolution (Verified D17)

- Root holds shared `PRODUCT.md` and `DESIGN.md`; each declared UI app holds `<app-path>/PRODUCT.md` and `<app-path>/DESIGN.md` (starting with `> Extends: [../../PRODUCT.md](../../PRODUCT.md)` / `> Extends: [../../DESIGN.md](../../DESIGN.md)`), plus `devflow/design/apps/<app>.md`.
- Invoke `impeccable` **inside each `<app-path>` working directory** (or pass `--target <app-path>/...`): `impeccable context` natively resolves child overrides separately from repo root.
- Downstream UI reads for feature `**App:** <app>` load root `DESIGN.md` + `<app-path>/DESIGN.md` + `devflow/design/apps/<app>.md`.

## Routing by step

| Step | When | Action |
| --- | --- | --- |
| `devflow.setup` Step 7d | UI adapter (`ADAPTER.md` → `**UI adapter:** yes`) | Install `impeccable` if absent. Interactive + UI code exists + `impeccable` available → run `/impeccable init` + `/impeccable document` (root + each UI app cwd). Otherwise or declined → write missing `PRODUCT.md` / `DESIGN.md` (`owner: devflow`, extracting code tokens if present). Always write `devflow/design/ui-guidelines.md` (or `apps/<app>.md`) and refresh `devflow/` indexes. |
| `devflow.init` Step 3 | UI stack chosen | If `impeccable` interactive → run `/impeccable init` (`PRODUCT.md`) and write `DESIGN.md` (`owner: devflow`) from Phase A/C answers. Otherwise write both `PRODUCT.md` and `DESIGN.md` (`owner: devflow`), plus `ui-guidelines.md`. Always write `devflow/design/pages.md` from the Phase A2 page inventory. |
| `devflow.mockup` Step 4 | Mockup screens (`html` or `app` target) | Invoke `impeccable` (bare request) per batch of ≤3 pages with the mockup brief (spec sections, mock layer paths, craft passes); never write `DESIGN.md` / `PRODUCT.md` — absent → direction lives in `devflow/mockups/[slug]/spec.md`. Unavailable → build from `DESIGN.md` or the spec direction, `design_skill: fallback`. Suggest `critique` / `polish` in the handoff. |
| `devflow.plan` Step 4e | Feature has UI files | `DESIGN.md` or `ui-guidelines.md` missing → stop, require `/devflow-setup`. Otherwise tag UI File List entries `[ui]`, add `ui-guidelines.md` (`apps/<app>.md`) to reads, and note design source in **Architecture decisions**. |
| `devflow.implement` | Batch with `[ui]` entries | Include `devflow/design/ui-guidelines.md` (`apps/<app>.md`) constraints in the **Implement brief** to `impeccable` (monorepo: work in `<app-path>` cwd) or read directly with `DESIGN.md` when `impeccable` absent. |
| `devflow.beautify` | Features with `[ui]` entries | Check UI consistency against `DESIGN.md` (root + app) tokens AND `ui-guidelines.md` (states, a11y, i18n, banned hardcoded values). |
| `devflow.ship` Step 5 | New UI components promoted in `registry.md` | Suggest `/impeccable init` + `/impeccable document` when `owner: devflow` and `impeccable` available, or `/impeccable document` when already impeccable-owned. |

Commands never run from DevFlow: `live`, `generate` (browser loop), `shape` (plan already decided scope), `critique` / `audit` / `polish` (user-triggered).

## Implement brief

Invoke skill `impeccable` (bare request, no sub-command) with:

- Target: `[ui]` File List entries of current batch (exact paths) + app working directory (monorepo) + one-line goal from `plan.md`
- Constraints: UI acceptance criteria, `devflow/context/constitution.md` layering, `devflow/context/registry.md` shared components to reuse, `devflow/design/ui-guidelines.md` (`apps/<app>.md` in monorepo) rules
- Boundary: write only listed paths; no new dependencies; no files outside File List

Ownership split:
- **impeccable** — visual decisions: layout, hierarchy, typography, color, spacing, motion, states, anti-slop. Reads `DESIGN.md` itself (do not duplicate its tokens in prompt).
- **DevFlow** — scope (File List), architecture, stack rules (`ui-guidelines.md`), tests, verify stamps. Conflict → DevFlow wins.

## Run mode (`.devflow-run.json` present)

`impeccable init` / `document` / `shape` are interactive and never run in run mode. Therefore:
- In `devflow.setup` / `devflow.init`: write missing `PRODUCT.md`, `DESIGN.md` (`owner: devflow`), and `ui-guidelines.md` directly via DevFlow templates; log `## Decision flags` if during `init`.
- In `devflow.implement`: if `PRODUCT.md` lacks `impeccable` setup or `impeccable` unavailable → use `DESIGN.md` + `ui-guidelines.md` fallback and log `design-skill: fallback` in `## Decision flags` per `${DEVFLOW_PLUGIN_ROOT}/references/run-mode.md`.
