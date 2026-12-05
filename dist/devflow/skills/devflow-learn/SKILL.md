---
name: learn
description: Manage local and team instincts (.devflow-instincts.yaml, .devflow-instincts.shared.yaml) — log, search, list, check, prune, boost, or promote instincts (with optional Rigor check_cmd + ratchet_max) to team store and REGISTRY.md. Use when user asks to log a finding, search learnings, run rigor checks, manage instincts, or promote team patterns.
argument-hint: "[log, search <query>, list, check, prune [--stale], boost <id>, promote <id>]"
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.learn

**Arguments:** `$ARGUMENTS` — empty → run `list`.

## Purpose

Read, write, and maintain persistent instincts across local and team stores:

- **Local instincts** (`.devflow-instincts.yaml`, gitignored): machine-specific learnings and auto-detected churn signals.
- **Shared team instincts** (`.devflow-instincts.shared.yaml`, committed): shared architectural gotchas and conventions for the whole team.
- **Conventions registry** (`REGISTRY.md`): human-readable architectural patterns and reusable components.
- **Host note (Antigravity):** Antigravity's built-in `/learn` writes `.agents/rules/` or `.agents/skills/`; `devflow.learn` manages `.devflow-instincts*.yaml`, `REGISTRY.md`, and Rigor `check_cmd` ratchets.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- Pipeline step execution — use `devflow.task`, `devflow.plan`, etc. instead
- First-time project setup — use `devflow.setup` instead

## Guards

Before running any sub-command, verify:

```bash
command -v yq >/dev/null 2>&1 || echo "ERROR: yq not installed. Run: brew install yq"
command -v jq >/dev/null 2>&1 || echo "ERROR: jq not installed. Run: brew install jq"
```

If `yq` or `jq` is missing, tell the user and stop.

## Workflow

Identify the sub-command from user message or argument, then execute it.

---

### Sub-command: log

Record a manual instinct in `.devflow-instincts.yaml` (local store).

#### Step 0 — Discoverability diagnosis (check existing rules first)

Grep `constitution.md`, `REGISTRY.md`, `.devflow-instincts.shared.yaml`, and `.devflow-instincts.yaml` for trigger/domain keywords before logging. Rule already exists and failed to steer → **discoverability gap is the lesson**: diagnose why it missed (buried in prose, wrong file/section, narrow trigger, or no deterministic `check_cmd`) and tighten/move that rule or attach `check_cmd` instead of duplicating.

#### Step 1 — Collect information (if not provided)

Ask (entry quality: reusable, specific with module/function names, conclusion-first, 1–3 sentences):

1. Trigger: "When does this instinct fire?" (e.g. "when choosing a state management library")
2. Action: "Action to take" (one imperative sentence; concrete mechanism, 1–3 sentences, never generic advice)
3. Domain: file type or area (`flutter`, `typescript`, `devflow`, `general`)
4. Confidence: 0.0–1.0 (default `0.75` manual; `0.5` auto-captured at feature close)
5. Optional Rigor fields: `cause_key` (`test:<file>`, `rule:<id>`, `layer:<name>`), `check_cmd` (shell command returning violation count or exit status), `ratchet_max` (integer cap; `0` = zero tolerance).

#### Step 2 — Derive id and check dedup

Compute `ID` from lowercase trigger (`s/[^a-z0-9]/-/g`, max 50 chars). Compare lowercase alphanumeric word tokens of `<TRIGGER>` against existing triggers in `.devflow-instincts.yaml` and `.devflow-instincts.shared.yaml`: when Jaccard token overlap ≥ `0.6`, **merge** into the existing entry (update action/evidence, keep max confidence) instead of creating a duplicate.

#### Step 3 — Ensure local store & write instinct

```bash
[ -f .devflow-instincts.yaml ] || printf '%s\n' "# DevFlow project instincts (local)" "instincts: []" > .devflow-instincts.yaml
TS=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
yq -i ".instincts += [{\"id\": \"$ID\", \"trigger\": \"<TRIGGER>\", \"confidence\": <CONFIDENCE>, \"domain\": \"<DOMAIN>\", \"scope\": \"local\", \"action\": \"<ACTION>\", \"evidence\": \"<EVIDENCE|manual>\", \"ts\": \"$TS\"}]" \
  .devflow-instincts.yaml
```

Confirm: "Instinct `<ID>` logged locally (confidence `<CONFIDENCE>`)."

---

### Sub-command: search

Find instincts matching a keyword across trigger, action, and domain in both shared and local stores.

#### Step 1 — Run search

```bash
for f in .devflow-instincts.shared.yaml .devflow-instincts.yaml; do
  [ -f "$f" ] || continue
  SCOPE="🏠 local"
  [ "$f" = ".devflow-instincts.shared.yaml" ] && SCOPE="👥 team"
  yq -r \
    ".instincts[] | select((.trigger + \" \" + .action + \" \" + (.domain // \"\")) | test(\"<QUERY>\"; \"i\")) | (if .contested then \"⚠ \" else \"• \" end) + \"[\" + (.confidence | tostring) + \" \" + (.domain // \"general\") + \" $SCOPE] \" + .trigger + \" → \" + .action" \
    "$f" 2>/dev/null
done
```

#### Step 2 — Display results

If no output: "No instincts matching `<QUERY>`."
Otherwise show results. If >5 results, group by domain.

---

### Sub-command: list

Show all instincts (shared team + local), sorted by confidence descending.

```bash
SHARED_JSON=$(yq -o=json '.instincts // [] | map(.scope = "team")' .devflow-instincts.shared.yaml 2>/dev/null || echo "[]")
LOCAL_JSON=$(yq -o=json '.instincts // [] | map(.scope = "local")' .devflow-instincts.yaml 2>/dev/null || echo "[]")

jq -r --argjson shared "$SHARED_JSON" --argjson local "$LOCAL_JSON" '
  ($shared + $local)
  | group_by(.id) | map(.[0])
  | sort_by(.confidence) | reverse
  | .[]
  | (if .contested then "⚠ " else "• " end)
    + "[" + (.confidence | tostring) + " " + (.domain // "general")
    + (if .scope == "team" then " 👥 team" else " 🏠 local" end)
    + "] " + .trigger + " → " + .action
    + (if .scope == "local" and .confidence >= 0.85 then " (⭐ eligible: /devflow:learn promote " + .id + ")" else "" end)
' 2>/dev/null
```

If both files missing or empty: "No instincts recorded yet for this project."

`⚠` indicates a **contested** instinct (churn signal followed by revert/reset; confidence decayed automatically). Re-verify before boosting or promoting.

---

### Sub-command: promote

Promote a high-confidence local instinct to `.devflow-instincts.shared.yaml` (committed) and optionally `REGISTRY.md`.

#### Step 1 — Verify local instinct exists

```bash
ENTRY=$(yq -o=json ".instincts[] | select(.id == \"<ID>\")" .devflow-instincts.yaml 2>/dev/null)
```

If empty: "No local instinct with id `<ID>`. Use `/devflow:learn list`."

#### Step 2 — Verify confidence threshold

```bash
CONF=$(echo "$ENTRY" | jq -r '.confidence // 0')
```

If confidence < 0.85 and `--force` not supplied: warn user that recommended threshold is ≥ 0.85 (tested across ≥5 sessions). Confirm before proceeding.

#### Step 3 — Ensure shared file exists

```bash
if [ ! -f .devflow-instincts.shared.yaml ]; then
  printf '%s\n' "# DevFlow shared team instincts (committed to git)" "instincts: []" > .devflow-instincts.shared.yaml
fi
```

#### Step 4 — Move to shared instincts

```bash
TS=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
PROMOTED_ENTRY=$(echo "$ENTRY" | jq --arg ts "$TS" '.scope = "team" | .promoted_at = $ts')
yq -i ".instincts = ([.instincts[] | select(.id != \"<ID>\")] + [$PROMOTED_ENTRY])" .devflow-instincts.shared.yaml
yq -i ".instincts = [.instincts[] | select(.id != \"<ID>\")]" .devflow-instincts.yaml
```

#### Step 5 — Sync to REGISTRY.md (if --registry or confidence ≥ 0.85)

**Verified-tree guard:** active feature `plan.md` Status `tested` or `shipped` (or called from `devflow.ship` Step 5) → do not write `REGISTRY.md`: it is part of the verified tree and the edit would make `set plan shipped` / `check-shipped` refuse. Append `- <ID>: <TRIGGER>` under that `plan.md`'s `## Registry promotions` instead; `devflow.pr` Step 6 writes the entry after the PR is pushed.

Otherwise, if `REGISTRY.md` exists and user provided `--registry` or confirmed:
Append entry under `## Conventions & Patterns`:

```markdown
### Pattern: <TRIGGER>
- **Domain**: `<DOMAIN>` | **Confidence**: `<CONFIDENCE>`
- **Action**: `<ACTION>`
- **Source**: Promoted instinct `<ID>`
```

Confirm: "✅ Promoted instinct `<ID>` to `.devflow-instincts.shared.yaml` (scope: team). Commit this file to git."

**Optional `--rule` (Antigravity glob rule):** when a promoted domain instinct targets specific file types, also write `.agents/rules/<ID>.md` with `trigger: glob`, a **comma-separated string** for `globs` (never a YAML array — e.g. `globs: "**/*.dart, lib/**/*.dart"`), `description`, and `<ACTION>`.

---

### Sub-command: prune

Remove local instincts with `confidence < 0.3` (shared team instincts are protected).

```bash
BEFORE=$(yq '.instincts | length' .devflow-instincts.yaml 2>/dev/null || echo 0)
yq -i '.instincts = [.instincts[] | select(.confidence >= 0.3)]' .devflow-instincts.yaml
AFTER=$(yq '.instincts | length' .devflow-instincts.yaml 2>/dev/null || echo 0)
echo "Pruned $((BEFORE - AFTER)) local instincts. $AFTER remain."
```

**`prune --stale`:** propose, without deleting, local instincts injected ≥20 times in `.devflow-metrics/instincts.jsonl` (`ids[]`) and never cited (`[instinct:<id>]`) in `devflow/features/*/plan.md` (`## Deviations` / `## Decision flags`). List each candidate (`id`, `injected_count`, `confidence`, `trigger`) and ask before removing.

---

### Sub-command: boost

Manually increase an instinct's confidence by +0.1 (cap 0.95).

```bash
TARGET=".devflow-instincts.yaml"
if ! yq -e ".instincts[] | select(.id == \"<ID>\")" "$TARGET" >/dev/null 2>&1; then
  TARGET=".devflow-instincts.shared.yaml"
fi
CURRENT=$(yq -r ".instincts[] | select(.id == \"<ID>\") | .confidence" "$TARGET")
NEW=$(awk "BEGIN {v=$CURRENT+0.1; if(v>0.95) v=0.95; printf \"%.2f\", v}")
yq -i "(.instincts[] | select(.id == \"<ID>\") | .confidence) = $NEW" "$TARGET"
echo "Instinct <ID> confidence: $CURRENT → $NEW ($TARGET)."
```

---

### Sub-command: check (Rigor Ratchet Gate)

Run executable `check_cmd` rules defined in `.devflow-instincts.shared.yaml`. Compare numeric violation count against `ratchet_max` (`count > ratchet_max` → FAIL; `count < ratchet_max` → PASS and suggest tightening `ratchet_max` to `count`):

```bash
yq -r '.instincts[]? | select(.check_cmd != null and .check_cmd != "") | [.id, .check_cmd, (.ratchet_max // "")] | @tsv' .devflow-instincts.shared.yaml | while IFS=$'\t' read -r id cmd max; do
  if [ -n "$max" ]; then n=$(eval "$cmd" | tr -dc '0-9'); [ "${n:-0}" -le "$max" ] || { echo "FAIL $id ($n > $max)"; exit 1; }; else eval "$cmd" || { echo "FAIL $id"; exit 1; }; fi
done
```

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
| Reads | `constitution.md`, `REGISTRY.md`, `.devflow-instincts.yaml`, `.devflow-instincts.shared.yaml`, `.devflow-metrics/instincts.jsonl` (`prune --stale`), `devflow/features/*/plan.md` (`prune --stale`) |
| Writes | `.devflow-instincts.yaml`, `.devflow-instincts.shared.yaml`, `REGISTRY.md` (or, under the verified-tree guard, `plan.md` `## Registry promotions`), `.agents/rules/<id>.md` (with `--rule`) |
| Related | `stop-learn-distill` hook (auto-detects churn), `session-start-learnings` hook (injects instincts) |
