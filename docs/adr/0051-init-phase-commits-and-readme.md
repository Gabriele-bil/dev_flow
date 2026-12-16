# 0051 — devflow.init commits in phases and writes the project README

- **Status:** Accepted
- **Date:** 2026-12-16
- **Area:** foundation
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `devflow.init` left the whole bootstrap (generator output, DevFlow context, roadmap) uncommitted on `main`, so the first human commit mixed CLI boilerplate with specs and sometimes runtime files; stack generators (create-nx-workspace) made their own `Initial commit` and could push to GitHub; no root `README.md` described the project. `templates/devflow/skills/devflow-init/references/commit-plan.md`, `templates/devflow/skills/devflow-init/assets/README-template.md`.
- **Enforced by:** `templates/devflow/skills/devflow-init/scripts/init-commit.sh` (tests: `test-init-commit.sh`)

## Context

A greenfield repository's first commits are what every reviewer reads first. They have to separate tool-generated files from human-reviewed specs, never include runtime state (`.devflow-state.json`, `.devflow-*.tmp`) or files that were in the folder before `devflow.init` ran, and stay on `main` without pushing. The skill runs on two hosts, so staging rules cannot live in prose the model re-derives each time.

## Options considered

1. **`templates/devflow/skills/devflow-init/scripts/init-commit.sh` with fixed phases on `main`.** `snapshot` records pre-existing paths; `scaffold`, `tooling`, `context`, `roadmap` each stage only their path set (runtime files and the snapshot excluded, `.gitignore` taken by whichever phase finds it dirty), refuse another branch or a pre-staged index, never use `--no-verify`, skip empty phases; `leftovers` lists anything no phase committed. Generators run with git disabled. Limitation: a file outside the known path sets lands in `scaffold`, or in `leftovers` when it appears later.
2. **One commit at the end of init.** Simple, but mixes generated and authored content and loses the step at which a failure happened. Rejected.
3. **Leave everything uncommitted (previous behaviour).** The user's first commit has no structure and often sweeps runtime files. Rejected.

## Decision

`devflow.init` commits on `main` after Step 2 (scaffold, then Makefile), after Step 3 (context, ADR-001, architecture, design, README) and after Step 4 (blueprint, tasks, feature table, indexes), through `init-commit.sh`, and writes the root `README.md` from `templates/devflow/skills/devflow-init/assets/README-template.md`, with DevFlow's part inside a `readme` managed block.

## Consequences

- New consumer artifact owned in part by DevFlow: root `README.md` (`references/project-layout.md`); a README that existed before init keeps its user content outside the managed block.
- Stack generators are called with their git options off (`--skip-git`, `--disable-git`, Nx `--skipGit --skipGitHubPush`); a generator commit would duplicate history.
- A failing pre-commit hook stops the phase with exit 1; the fix is in the code, never `--no-verify`.
- Pushing and creating a remote stay with the user.
