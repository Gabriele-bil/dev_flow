# devflow.auto — entry points

Used by `devflow.auto` Input contract + Step 0. `$ARGUMENTS` first token decides where the chain starts; every later step keeps its own input contract unchanged.

## 1. Classify

`bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-auto/scripts/resolve-entry.sh" "<first argument>" [--beautify]`

| Exit | Meaning | Entry |
| --- | --- | --- |
| 1 | Not a `task.md` / `plan.md` reference | **Idea** — full chain from `task` (default behavior) |
| 0, `mode=task` | `devflow/features/NNN_slug/task.md`, Status `draft`, no `plan.md` yet | **Task** — `from=plan`: plan → implement → [beautify →] test → ship → pr |
| 0, `mode=plan` | `plan.md` given, or `task.md` whose `plan.md` exists | **Plan** — `from` per `plan.md` Status (table below) |
| 2 | Existing feature that auto cannot continue (`reason=` line) | Stop before arming; surface the reason (`devflow.resume`, `devflow.status`, or nothing left to do) |

Accepted references: relative or absolute path, `file://` URL, web link (GitHub/GitLab blob) whose path ends in `devflow/features/NNN_slug/(task|plan).md` — the file must exist in this checkout.

| `plan.md` Status | `from` | Chain |
| --- | --- | --- |
| `ready`, `implementing` | `implement` | implement → [beautify →] test → ship → pr |
| `implemented` | `test` (`beautify` with `--beautify`) | [beautify →] test → ship → pr |
| `beautified` | `test` | test → ship → pr |
| `tested` | `ship` | ship → pr |
| `shipped` | `pr` | pr |
| `pr-opened`, `blocked`, other | — (exit 2) | stop: PR exists / `devflow.resume` |

## 2. Pre-arm checks (task and plan entries)

All asked **before** arming — never after Step 0:

1. **Monorepo app** — `app=` from the files is the app; `--app` given and different → stop (never override the spec). `app=none` on a monorepo feature → stop (`${DEVFLOW_PLUGIN_ROOT}/references/adapter-resolution.md`: missing `**App:**` is a hard stop, never guessed).
2. **Clarification markers** (`markers>0`, task entry) — ask once: `(Recommended) Answer now` (each marker replaced in `task.md` with the user's answer) · `Conservative defaults` (each marker replaced with the most conservative reading + an `[auto-default]` line in `## Assumptions & Risks`, which reaches the PR body) · `Stop`. `devflow-plan` refuses `task.md` with markers, so none may remain at arm time.
3. **Working tree** — `git status --porcelain` lists files outside the feature folder and runtime files → ask: commit / stash / stop. Never carry unrelated changes onto the feature branch.
4. **Branch** — target = `branch=` (`**Branch:**` header). Only on remote (`git ls-remote --exit-code --heads origin <branch>` and no local ref) → `git switch --track origin/<branch>`; otherwise `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" branch <branch>` (switches to the local branch, or creates it from `origin/<base>`). `task.md`/`plan.md` must still exist after the switch (uncommitted on `main` → they move along untracked; committed only on another branch → stop: ask which branch holds the spec).
5. **State** — `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" sync <feature>` so resolution and hooks point at this feature.

## 3. Arm and chain

`bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" run arm --orchestrator devflow.auto --from <from> --until pr --feature <feature>` (idea entry keeps `--from task` without `--feature`).

`devflow-auto` Step 1 skips every item before `from`:

| `from` | First Step 1 item executed |
| --- | --- |
| `plan` | 2 (`devflow-plan` on `devflow/features/<feature>/task.md`) |
| `implement`, `beautify`, `test` | 3, starting at that phase (`devflow-run` chain rules, `--from <from> --until ship`) |
| `ship` | 3, `devflow-ship` only |
| `pr` | 4, `devflow-pr` only |

Plan entry implies the user accepts `plan.md` as approved (`ready` is set only by `devflow.plan` approval). The announce line names the entry: `🤖 devflow.auto: <feature> from <from> → pr (entry: task.md|plan.md)`.
