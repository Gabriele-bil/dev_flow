# Adapter Architecture & Schema

Canonical contract and section checklist for all DevFlow adapters. Use when creating a new adapter or auditing an existing one via `bash templates/devflow/scripts/validate-adapters.sh`.

`[R]` = Required — pipeline skills depend on this section / file  
`[O]` = Optional — include when applicable to the stack

---

## Directory Layout

Each adapter in `templates/devflow/adapters/<adapter>/` must follow the modular structure:

```text
adapters/<adapter>/
├── ADAPTER.md                  # Core metadata (loaded by all steps)
├── deprecated-apis.txt         # Banned APIs: <ERE><TAB><use instead> (checked by validate-adapters.sh)
├── steps/                      # Per-step contract files (loaded only for active step)
│   ├── setup.md                # devflow.setup
│   ├── plan.md                 # devflow.plan
│   ├── implement.md            # devflow.implement
│   ├── beautify.md             # devflow.beautify
│   ├── test.md                 # devflow.test (and devflow.backprop)
│   └── pr.md                   # devflow.pr
├── templates/                  # Scaffolding templates applied by devflow.setup
│   ├── AGENTS.template.md      # Consumer root AGENTS.md template
│   ├── ARCHITECTURE.template.md# System/app architecture overview + Mermaid template
│   ├── REGISTRY.template.md    # Shared patterns and conventions
│   ├── CONSTITUTION.template.md# Architecture & layout baseline
│   ├── UI-GUIDELINES.template.md # [O] Stack UI implementation guidelines (required when ADAPTER.md says **UI adapter:** yes)
│   └── PRODUCT.template.md     # [O] Product status template (fallback in devflow-setup)
├── scripts/                    # [O] Deterministic adapter check scripts (check-<adapter>.sh wrapper, check-*.sh, test-*.sh)
└── skills/                     # Stack-specific technology skills
    └── <stack>-<topic>/SKILL.md  (+ optional scripts/check-*.sh)
```

> **Why modular?** Rather than loading a monolithic `ADAPTER.md` in every prompt, pipeline skills (`devflow-plan`, `devflow-implement`, etc.) load only the core `ADAPTER.md` plus their specific `steps/<step>.md`. This saves tokens and keeps prompt context focused.

---

## 1. Core File: `ADAPTER.md`

Loaded by all pipeline skills immediately after adapter resolution.

| Section / Element | Expected Heading / Key | Type | Consumer Skill | Notes |
| --- | --- | :---: | --- | --- |
| Version line | `**Verified against:** <pkg>@<x.y>, … (YYYY-MM-DD)` under the title | `[R]` | `scripts/check-adapter-versions.sh` | npm names; `pub:<name>` for pub.dev, `sdk:<name>` for SDKs (not checked) |
| UI flag | `**UI adapter:** yes\|no` line under the version line | `[R]` | `scripts/validate-adapters.sh`, `devflow.setup` (Step 7d design context) | Single source of truth for "UI adapter": `yes` makes `templates/UI-GUIDELINES.template.md` required and enables the design context in setup. Do not keep separate lists of UI stacks |
| Technology skills table | `## Technology skills` | `[R]` | All steps | Table mapping feature type / concern → `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/skills/<skill>/SKILL.md` |
| MCP baseline | `## MCP` | `[R]` | `devflow.setup`, `plan`, `implement` | Universal baseline + stack core tools + conditional infrastructure |
| Step files index | `## Step files` | `[R]` | All steps | Table mapping step (`setup`, `plan`, `implement`, `beautify`, `test`, `pr`) → `steps/<step>.md` |
| Caveman response rules | `## Caveman response rules` | `[O]` | All steps | Style reminders: imperative, filler-free, token-lean |

---

## 2. Step Files: `steps/*.md`

Loaded only by the corresponding pipeline skill.

### `steps/setup.md` (Consumer: `devflow.setup`)

| Section | Expected Heading / Key | Type | Notes |
| --- | --- | :---: | --- |
| Setup templates | `## Setup: templates` | `[R]` | Relative or `@devflow/...` paths to the adapter templates (`AGENTS`, `ARCHITECTURE`, `REGISTRY`, `CONSTITUTION`, plus `UI-GUIDELINES` for UI adapters) |
| Config commands | `## Setup: config commands` | `[R]` | `\| Key \| Value \|` table with rows `format`, `lint`, `analyze`, `test`, `debug-pattern`, `protected-configs`, `dev-port` (`—` disables a key). `devflow.setup` writes it into `devflow/config.md` → `## Commands`, read by `stop-format-typecheck.sh`, `stop-debug-check.sh`, `pre-config-protect.sh` and `devflow-state.sh config-cmd` |
| Setup dependencies | `## Setup dependencies` | `[O]` | Authoritative runtime and dev dependencies auto-installed or verified |

### `steps/plan.md` (Consumer: `devflow.plan`)

| Section | Expected Heading / Key | Type | Notes |
| --- | --- | :---: | --- |
| Plan extra sections | `## Plan: extra sections and templates` | `[R]` | Stack-specific sections to include in `plan.md` |
| Dependency ordering | `### .*dependency ordering.*` or `### Dependency ordering` | `[R]` | Bottom-up layering / architectural dependency rules |
| State plan | `### State plan` | `[O]` | Structure and constraints when feature introduces state changes |
| Forms plan | `### Forms plan` | `[O]` | Form UX, validation, and submit flow constraints |
| Data model | `### Data model` | `[O]` | Single source of truth mapping entity definitions to DTOs/interfaces |
| Localization | `### Localization` | `[O]` | i18n key conventions and translation requirements |

### `steps/implement.md` (Consumer: `devflow.implement`)

| Section | Expected Heading / Key | Type | Notes |
| --- | --- | :---: | --- |
| Skill load decision matrix | `## Implement: skill load decision matrix` | `[R]` | Table mapping file path glob/pattern → technology skill |
| Commands and checklist | `## Implement: commands and checklist` | `[R]` | Format, lint, analyze, test, and build shell commands |
| Pre-handoff checklist | `### Pre-handoff checklist (implement)` | `[R]` | Mandatory quality gates before advancing to `devflow.beautify` |
| CLI conventions | `### CLI conventions` | `[O]` | Generation commands, dependency installation conventions |
| Codegen triggers | `### Codegen` or within commands | `[O]` | Triggers for stacks with code generators (e.g. `build_runner`) |

### `steps/beautify.md` (Consumer: `devflow.beautify`)

| Section | Expected Heading / Key | Type | Notes |
| --- | --- | :---: | --- |
| Beautify commands | `## Beautify: commands` | `[R]` | Format/lint/typecheck commands executed during beautify |
| Stack-specific review axes | `### Beautify: .*review axes` | `[R]` | Stack review dimensions (theme-first, reactive scope, state purity) |
| Accessibility checks | `### Beautify: .*accessibility.*` | `[R]` | WCAG AA / ARIA rules (UI stacks) or API-consumer accessibility (backend stacks) |
| Performance profiling trigger | `### Beautify: performance profiling trigger` | `[R]` | Profiling conditions, DevTools triggers, and cost heuristics |
| Web interface guidelines | `### Beautify: web interface guidelines` | `[O]` | Required for UI-heavy web stacks (`common-web-interface-guidelines`) |

### `steps/test.md` (Consumer: `devflow.test`, `devflow.backprop`)

| Section | Expected Heading / Key | Type | Notes |
| --- | --- | :---: | --- |
| Coverage threshold | `### Coverage threshold` | `[R]` | Must contain numeric threshold line (e.g. `test-coverage-threshold: 80`) |
| Test placement | `### Placement` | `[R]` | File layout for unit and integration tests |
| Test commands | `### Commands` | `[R]` | Exact shell commands to execute test suites |
| Required test focus | `### Required test focus` | `[O]` | Explicit test targets per architectural layer |
| Runtime verify target | `### Verify (runtime)` | `[O]` | Level-4 runtime verification command (`devflow.test` Step 6b) |

### `steps/pr.md` (Consumer: `devflow.pr`)

| Section | Expected Heading / Key | Type | Notes |
| --- | --- | :---: | --- |
| PR verification commands | `## PR: verification` | `[R]` | Final pre-push checks (lint, test, build) |
| PR body checklist | `### PR body checklist` | `[R]` | Copy-paste markdown checklist items for the PR description |

---

## 3. Scaffolding Templates: `templates/`

Applied by `devflow.setup` during consumer project initialization.

| Template | Type | Purpose |
| --- | :---: | --- |
| `AGENTS.template.md` | `[R]` | Operating rules, required MCP baseline, and active technology skill pointers |
| `ARCHITECTURE.template.md` | `[R]` | Technical architecture overview, Mermaid component diagram (~20 nodes max), and boundaries |
| `REGISTRY.template.md` | `[R]` | Stack-specific shared patterns, architecture rules, and folder conventions |
| `CONSTITUTION.template.md` | `[R]` | Core stack declarations, architecture layers, and non-negotiable principles |
| `UI-GUIDELINES.template.md` | `[O]` | Required when `ADAPTER.md` declares `**UI adapter:** yes` (today `angular`, `flutter`, `nextjs`, `threejs`) — token-to-code mapping, shared library, states, a11y |
| `PRODUCT.template.md` | `[O]` | Initial product status and feature registry template |
| `Makefile.template` | `[O]` | Project task runner rendered by an adapter script (`scripts/render-makefile.sh`) at `devflow.init` scaffolding; documented in `steps/setup.md` (today `flutter`) |

---

## 4. Technology Skills: `skills/`

Each adapter must provide focused technology skills referenced in its `ADAPTER.md` skills table and `steps/implement.md` decision matrix.

- Every skill must reside in `adapters/<adapter>/skills/<skill-name>/SKILL.md`.
- Every skill must be named by a row of `steps/implement.md` → skill load decision matrix (the only trigger source); otherwise it is never loaded and `validate-adapters.sh` fails.
- Skills must pass `validate-skills.sh` validation (valid YAML frontmatter with `name` and `description`, plus `## Purpose`, `## When NOT to Use` — naming the decision matrix — and `## I/O Reference`).
- Every path referenced in `ADAPTER.md` must resolve to an existing file on disk (no dead links).

---

## 5. Adapter scripts: `scripts/` `[O]`

Optional deterministic checks for the stack, run by agents and skills, never by the pipeline contract itself:

- `scripts/check-<adapter>.sh` — wrapper running all the adapter's checks; supports `--rule <skill>` and `--warn` (exit 0 even on findings).
- `scripts/check-*.sh` — single checks (e.g. `check-boundaries.sh`). Exit codes: `0` clean, `1` violations, `2` usage error.
- `scripts/test-*.sh` — positive/negative fixtures for the scripts above; run by `templates/devflow/scripts/run-hook-tests.sh` and stripped from the build.

Skill-level checks live in `skills/<skill>/scripts/check-*.sh` and are named in that skill's `SKILL.md`. `validate-adapters.sh` does not require any of these.

---

## Completeness & Validation

When adding a new adapter or modifying an existing one, run the adapter validator:

```bash
# Validate all adapters against this schema
bash templates/devflow/scripts/validate-adapters.sh

# Strict mode: adds WARNINGS only (exit code unchanged) — numeric
# 'test-coverage-threshold: NN', '{{mcp-baseline}}' in AGENTS.template.md,
# no empty ```bash blocks in implement/test/pr step files
bash templates/devflow/scripts/validate-adapters.sh --strict
```
