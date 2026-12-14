---
name: learn
description: "Manages local/team instincts (.devflow-instincts*.yaml) and the AI anti-pattern playbook (devflow/playbook.md): logs, searches, lists, checks, prunes, boosts, promotes and reviews playbook entries. Use when logging findings, searching learnings, running rigor checks, managing instincts, or reviewing anti-pattern playbook rules."
argument-hint: "[log, search <query>, list, check [--promote-enforced], prune [--stale], boost <id>, promote <id> [--force] [--registry|--no-registry] [--playbook] [--rule], playbook [add|list|review|enforce|retire], rule <id|text>, review-noise]"
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.learn

**Arguments:** `$ARGUMENTS` — empty → run `list`.

## Purpose

Read, write, and maintain persistent instincts across local and team stores:

- **Local instincts** (`.devflow-instincts.yaml`, gitignored): machine-specific learnings and auto-detected churn signals.
- **Shared team instincts** (`.devflow-instincts.shared.yaml`, committed): shared architectural gotchas and conventions for the whole team.
- **Conventions registry** (`devflow/context/registry.md`): human-readable architectural patterns and reusable components.
- **AI Playbook** (`devflow/playbook.md`, committed): project anti-patterns (`AP-NNN`) and verified fixes injected deterministically into `plan`, `implement`, `ship`, and post-edit context (`${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh`).
- **Host note (Antigravity):** Antigravity's built-in `/learn` writes `.agents/rules/` or `.agents/skills/`; `devflow.learn` manages `.devflow-instincts*.yaml`, `devflow/context/registry.md`, and Rigor `check_cmd` ratchets.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- Pipeline step execution — use `devflow.task`, `devflow.plan`, etc. instead
- First-time project setup — use `devflow.setup` instead

## Guards

`scripts/instincts.sh` checks `yq` and `jq` automatically on every call and exits 2 with install instructions if missing.

## Workflow

Identify the sub-command from user message or argument, then execute it.

---

### Sub-command: log

Record a manual instinct in `.devflow-instincts.yaml` (local store).

#### Step 0 — Discoverability diagnosis (check existing rules first)

Grep `devflow/context/constitution.md`, `devflow/context/registry.md`, `.devflow-instincts.shared.yaml`, `.devflow-instincts.yaml`, and `devflow/playbook.md` (or run `playbook.sh match`) for trigger/domain keywords before logging. Rule already exists and failed to steer → **discoverability gap is the lesson**: diagnose why it missed (buried in prose, wrong file/section, narrow trigger, `candidate` not yet promoted, or no deterministic `check_cmd`) and tighten/move that rule instead of duplicating.

#### Step 1 — Collect information (if not provided)

Ask per entry-quality and schema rules in `references/instinct-schema.md`:

1. Trigger: "When does this instinct fire?" (e.g. "when choosing a state management library")
2. Action: "Action to take" (one imperative sentence; concrete mechanism, 1–3 sentences, never generic advice)
3. Domain: file type or area (`flutter`, `typescript`, `devflow`, `general`)
4. Confidence: 0.0–1.0 (default `0.75` manual; `0.5` auto-captured at feature close)
5. Optional Rigor fields: `cause_key` (`test:<file>`, `rule:<id>`, `layer:<name>`), `check_cmd` (shell command returning violation count or exit status), `ratchet_max` (integer cap; `0` = zero tolerance). A `check_cmd` on a local instinct is stored for review only — `check` gates on the team store, so it becomes enforced when the instinct is `promote`d.

#### Step 2 — Derive id and check dedup

Compute `ID` from lowercase trigger (`s/[^a-z0-9]/-/g`, max 50 chars). Compare lowercase alphanumeric word tokens of `<TRIGGER>` against existing triggers in `.devflow-instincts.yaml` and `.devflow-instincts.shared.yaml`: when Jaccard token overlap ≥ `0.6`, **merge** into the existing entry (update action/evidence, keep max confidence) instead of creating a duplicate.

#### Step 3 — Ensure local store & write instinct

Run `scripts/instincts.sh` (initializes from `assets/instincts.yaml` if missing, applies Jaccard ≥ `0.6` dedup/merge, writes YAML):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh" log \
  --trigger "<TRIGGER>" --action "<ACTION>" --domain "<DOMAIN>" \
  --confidence "<CONFIDENCE>" --evidence "<EVIDENCE|manual>"
```

Pass `--cause-key`, `--check-cmd`, `--ratchet-max` when Rigor fields are supplied. Confirm: "Instinct `<ID>` logged locally (confidence `<CONFIDENCE>`)."

---

### Sub-command: search

Find instincts matching a keyword across trigger, action, and domain in both shared and local stores:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh" search "<QUERY>"
```

If >5 results, group by domain.

---

### Sub-command: list

Show all instincts (shared team + local), sorted by confidence descending:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh" list
```

`⚠` indicates a **contested** instinct (churn signal followed by revert/reset; confidence decayed automatically). Re-verify before boosting or promoting.

---

### Sub-command: promote

Promote a high-confidence local instinct to `.devflow-instincts.shared.yaml` (committed) and optionally `devflow/context/registry.md` (following `assets/registry-pattern.md`; requires `devflow/config.md` `**Layout version:** 3` — obsolete layout → stop, `/devflow:setup`).

- If confidence < `0.85` and `--force` not supplied: confirm with the user before passing `--force`.
- **Verified-tree guard:** `instincts.sh promote` detects `plan.md` Status `tested` or `shipped` and appends to `plan.md` `## Registry promotions` instead of modifying `devflow/context/registry.md` (`devflow.pr` Step 6 applies it after push).

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh" promote "<ID>" [--force] [--registry|--no-registry]
```

**Optional `--playbook`:** instead of (or in addition to) `registry.md`, convert the instinct into an `active` `devflow/playbook.md` rule via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" add --status active ...` (must include a concrete `Scope` glob and concrete `Fix` path/`` `symbol` ``; run `playbook.sh lint` after writing).

**Optional `--rule` (Antigravity glob rule):** when a promoted domain instinct targets specific file types, also write `.agents/rules/<ID>.md` with `trigger: glob`, a **comma-separated string** for `globs` (never a YAML array — e.g. `globs: "**/*.dart, lib/**/*.dart"`), `description`, and `<ACTION>`.

---

### Sub-command: prune

Remove local instincts with `confidence < 0.3` (shared team instincts are protected):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh" prune
```

**`prune --stale`:** run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh" prune --stale` (local instincts injected ≥20 times in `.devflow-metrics/instincts.jsonl` with zero `[instinct:<id>]` citations in `devflow/features/*/plan.md`) AND `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" prune --stale` (active/enforced `devflow/playbook.md` rules queried ≥20 times in `.devflow-metrics/playbook.jsonl` with zero `[playbook:AP-NNN]` citations, or `Scope` globs matching zero files on disk); offer `playbook.sh status <ID> retired` after user confirmation.

---

### Sub-command: boost

Manually increase an instinct's confidence by +0.1 (cap 0.95):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh" boost "<ID>"
```

---

### Sub-command: check (Rigor Ratchet Gate)

Run executable `check_cmd` rules defined in `.devflow-instincts.shared.yaml` (team gate; local `check_cmd` entries stay inert until promoted) against `ratchet_max` (ratchet semantics in `references/rigor-ratchet.md`), run `Detect:` rules on `Status: active`/`enforced` entries in `devflow/playbook.md`, and validate playbook format:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh" check
[ -f devflow/playbook.md ] && bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" check && bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" lint
```

Pass `--promote-enforced` to `playbook.sh check` (or run `playbook enforce`) to promote passing `active` entries with `Detect:` to `Status: enforced`.

---

### Sub-command: playbook

Manage project AI anti-patterns in `devflow/playbook.md` (seeded from `${CLAUDE_PLUGIN_ROOT}/assets/PLAYBOOK.template.md` if missing):

- **`playbook add`**: collect `--title`, `--scope` (path glob + `steps` + `domain`), `--anti-pattern`, `--fix` (concrete file path or `` `symbol` ``), optional `--why`/`--detect`; run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" add --status active --source manual ... && bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" lint`.
- **`playbook list`**: run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" stats` and print active/candidate entries.
- **`playbook review`**: list every `Status: candidate` entry and confirm each with the user — promote (`status <AP-NNN> active`), edit fields + `lint`, or retire (`status <AP-NNN> retired --reason "<reason>"`).
- **`playbook enforce <AP-NNN> --detect "<cmd>" [--ratchet <N>]`**: attach/verify `Detect:` (recommended when `Seen >= 3` or post-injection recurrence > 0) and promote `Status: enforced` via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" enforce "<AP-NNN>" --detect "<cmd>" [--ratchet <N>]`.
- **`playbook retire <AP-NNN> [--reason <R>]`**: run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" status "<AP-NNN>" retired [--reason "<R>"]`.

### Sub-command: rule

Promote a learning into a deterministic guard: `rule <instinct-id | description>` drafts `devflow/rules/<slug>.md` — frontmatter `event: bash` (shell command) or `edit` (workspace-relative path), `pattern:` (POSIX ERE, quoted), `action: warn | block`, optional `enabled: false`; body = why, and what to do instead (≤ 5 lines). Test the pattern against two examples it must match and one it must not (`printf '%s' "<example>" | grep -qE '<pattern>'`), show them to the user, write only after confirmation. `block` is for commands or paths that must never be touched; everything advisory is `warn`. The Bash and Edit guard hooks read the folder on every call (`hooks/lib/rules.sh`).

### Sub-command: review-noise

Turn repeatedly discarded review findings into reviewer guidance. Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/metrics.sh" --json | jq '.quality.outcomes.reviews | {by_reviewer, discarded_categories, do_not_flag_candidates}'`. For each category in `do_not_flag_candidates` (discarded by `finding-validator` ≥ 3 times), read the discarded findings' evidence in recent ship reports, draft one rule — what not to flag and when it IS still a finding (e.g. "readability: do not flag naming that follows `devflow/context/constitution.md`; flag only names that contradict it") — and ask the user. Confirmed rules go under `## Review: do NOT flag` in `devflow/context/constitution.md` (create the section if missing); reviewers read them from the merge-base, so they apply from the next branch. Report reviewer precision (`by_reviewer`) alongside, lowest first.

---

## Anti-Patterns

| Anti-Pattern | Problem | Fix |
| --- | --- | --- |
| Promoting low-confidence or unverified local instincts | Pollutes team shared context with premature rules | Require confidence ≥ 0.85 and multi-session validation |
| Git-ignoring `.devflow-instincts.shared.yaml` | Team loses architectural gotchas discovered in earlier sessions | Keep shared file tracked in git; only local file is ignored |
| Logging external docs or tutorials as instincts | Bloats prompt context with non-codebase knowledge | Only log codebase-specific behaviors observed during sessions |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `metrics.sh --json` → `quality.outcomes.reviews` (`review-noise`), `devflow/context/constitution.md`, `devflow/context/registry.md`, `devflow/playbook.md`, `.devflow-instincts.yaml`, `.devflow-instincts.shared.yaml`, `.devflow-metrics/{instincts,playbook}.jsonl` (`prune --stale`), `devflow/features/*/plan.md` (`prune --stale`), `references/instinct-schema.md`, `references/rigor-ratchet.md`, `assets/{instincts.yaml,registry-pattern.md}`, `${CLAUDE_PLUGIN_ROOT}/assets/PLAYBOOK.template.md` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh` (`init`, `log`, `search`, `list`, `promote`, `prune`, `boost`, `check`), `${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh` (`add`, `match`, `status`, `enforce`, `check`, `prune`, `stats`, `lint`, `query`) |
| Writes | `.devflow-instincts.yaml`, `.devflow-instincts.shared.yaml`, `devflow/playbook.md`, `devflow/context/constitution.md` `## Review: do NOT flag` (`review-noise`, user-confirmed), `devflow/rules/<slug>.md` (`rule`, user-confirmed), `devflow/context/registry.md` (or, under the verified-tree guard, `plan.md` `## Registry promotions`), `.agents/rules/<id>.md` (with `--rule`) |
| Related | `stop-learn-distill` hook (auto-detects churn), `session-start-learnings` hook (injects instincts) |
