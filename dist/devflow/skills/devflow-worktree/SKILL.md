---
name: worktree
description: "Creates, lists, or removes isolated git worktrees for parallel feature development, with automatic dev-server port-offset assignment and overlap detection. Use when the user asks to work on a feature in a separate worktree, run two features in parallel, or run devflow.worktree."
argument-hint: "[create|remove|list] [feature-name]"
disable-model-invocation: true
effort: low
allowed-tools: "Bash(git worktree*) Bash(git branch*) Bash(git status*) Bash(git rev-parse*) Bash(bash *devflow-worktree/scripts/worktree.sh *) Bash(bash *scripts/devflow-state.sh resolve*) Bash(bash *scripts/devflow-state.sh config-cmd*)"
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.worktree

**Arguments:** `$ARGUMENTS` — empty → run `create` for the active feature.

## Purpose

Create, list, or remove isolated git worktrees for parallel feature development. Each worktree gets its own checkout, branch, and dev-server port offset — no manual port juggling, no colliding on the same files across parallel sessions.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- Only one feature in flight — a normal branch checkout is enough, worktree adds overhead with no benefit
- Uncommitted changes must move into the new worktree unchanged — worktrees check out refs, not working-tree state; commit or stash first
- Adapter has no dev-server command (e.g. a library with no `dev`/`serve` script) — worktree creation still works; skip the port-offset step

## Input contract

- [ ] Inside a git repository with at least one commit (`git rev-parse --git-dir` succeeds)
- [ ] `create`: feature name given or resolvable from the current `devflow/features/[NNN]_[feature-name]/` directory
- [ ] `remove`: target worktree is listed in `.devflow-worktrees.json`
- [ ] `create`: no uncommitted changes on the branch being worktree'd from (`git status --porcelain` empty) — or user explicitly accepts branching from current `HEAD` only

Any item fails → stop, report which check failed.

---

## Workflow

### Step 1 - Parse arguments

Parse `$ARGUMENTS` as `[create|remove|list] [feature-name]`. Default subcommand: `create`. `feature-name` omitted → feature resolved with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve`.

### Step 2 - List (early exit)

`list` subcommand: run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-worktree/scripts/worktree.sh" list` and stop here.

### Step 3 - Remove (early exit)

`remove` subcommand: confirm with user (worktree removal discards its checkout if it has uncommitted work), then run:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-worktree/scripts/worktree.sh" remove "<feature-name>" --force
```

### Step 4 - Create worktree (overlap check + port offset)

`scripts/worktree.sh create` checks `.devflow-worktrees.json` (`assets/worktree-entry.json` schema) and `git worktree list` for duplicate feature/branch, warns on `plan.md` File List overlap against active worktrees, computes the next free port offset (`+10`) over `devflow/config.md` `dev-port` (or adapter base port: nextjs `3000`, angular `4200`, nestjs `3000`, flutter `8080`, threejs `5173`), creates the sibling worktree `../<repo>-worktrees/<feature>`, and updates `.devflow-worktrees.json`:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-worktree/scripts/worktree.sh" create "<feature-name>"
```

Notify with the created path, branch, and assigned port using `assets/notify-template.md`.

---

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Creating a worktree without checking `.devflow-worktrees.json` for overlap | Step 4 overlap detection is mandatory, not optional |
| Leaving a stale entry in `.devflow-worktrees.json` after manual `git worktree remove` | `remove` subcommand must update both git and the state file together |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `.devflow-worktrees.json`, `devflow/config.md` (`## Commands` `dev-port` via `devflow-state.sh config-cmd`), `assets/worktree-entry.json`, `assets/notify-template.md` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-worktree/scripts/worktree.sh` (`create`, `list`, `remove`), `devflow-state.sh` (`resolve`, `config-cmd`) |
| Writes | `.devflow-worktrees.json` (add/remove entry) |
| Next step | `devflow.implement` inside the new worktree (separate Claude Code session) |
| Related | `devflow-pr` (base-branch resolution applies the same in a worktree) |
