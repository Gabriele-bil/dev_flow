# Commit Plan & README (`devflow.init`)

Used by `devflow.init` Steps 0, 2, 3, 4 and 5 — `devflow.init` leaves `main` as a short, ordered history instead of one uncommitted tree. Mechanics live in `scripts/init-commit.sh` (ADR 0051); this file says when to call it and what each commit holds.

## Contents

1. [Rules](#1-rules)
2. [Commit sequence](#2-commit-sequence)
3. [README.md](#3-readmemd)

---

## 1. Rules

- **Branch `main` only.** `init-commit.sh` refuses any other branch (exit 2). Existing repo on another branch → ask: switch to `main` or stop.
- **Identity.** `git config user.email` empty → ask the user before the first commit; never invent one.
- **Snapshot first.** Right after `scaffolding-matrix.md` §2 (`git init`), before any generator: `bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-init/scripts/init-commit.sh" snapshot` — paths already dirty or untracked (current-directory mode) are never staged by init. Nx: the workspace generator creates the root, nothing pre-existed → no snapshot (running it after Nx would exclude the whole workspace).
- **No generator commits.** Stack CLIs run with git disabled (`--skip-git`, `--disable-git`, Nx `--skipGit --skipGitHubPush`) so the first commit is init's own and nothing is pushed.
- **Explicit staging only.** Never `git add .` / `-A` by hand, never `--no-verify`. Pre-commit hook fails (exit 1) → fix the reported problem, re-run the same phase; still failing → stop, report command + output, keep files on disk.
- **Runtime never committed.** `.devflow-state.json`, `.devflow-run.json`, `.devflow-init-*.tmp` and every `.devflow-*` / `*.tmp` stay out (ignored per `scaffolding-matrix.md` §2; the script skips them even if `.gitignore` was edited).
- **Empty phase → no commit** (`nothing to commit (<phase>)`), e.g. `scaffold` / `tooling` in DevFlow-only mode.
- **No push, no remote.** Pushing and creating a remote stay with the user.

---

## 2. Commit sequence

| # | When | Command | Holds | Default message |
| --- | --- | --- | --- | --- |
| 1 | End of Step 2 (after §4 installs + analysis gate pass) | `init-commit.sh scaffold --project <slug> --stack "<stacks>"` | Generator output, lockfiles, configs (`pubspec.yaml`, `package.json`, `analysis_options.yaml`, `tsconfig*.json`, `eslint.config.mjs`, `nx.json`), layer folders + barrels, `.gitignore` | `chore(init): scaffold <slug> workspace (<stacks>)` |
| 1b | Right after 1, when an adapter rendered a `Makefile` | `init-commit.sh tooling` | `Makefile` (+ `<app>/Makefile`) | `build(init): add project Makefile` |
| 2 | End of Step 3 (after README, design context, indexes) | `init-commit.sh context` | `AGENTS.md`, `README.md`, `ARCHITECTURE.md` / `DESIGN.md` / `PRODUCT.md` (+ per app), `.impeccable/`, `.mcp.json` (`--mcp`), `devflow/config.md`, `devflow/context/*`, `devflow/adr/*` (ADR-001), `devflow/design/*`, `devflow/playbook.md`, `devflow/docs/**`, their indexes | `docs(init): add DevFlow context, ADR-001, architecture and README` |
| 3 | End of Step 4 (after `devflow-state.sh sync 001` + `docs-index.sh`) | `init-commit.sh roadmap` | `devflow/plans/project-blueprint.md`, `devflow/features/[NNN]_*/task.md`, `devflow/context/product.md` (feature table), `devflow/design/pages.md` (`Tasks` column), `devflow/**/README.md` | `docs(init): add project blueprint and task roadmap` |

Then `init-commit.sh leftovers` → exit 0 expected; exit 1 lists stray paths: show them, ask (commit as `chore(init): …` with `--message`, or leave for the user) — never stage silently. Step 5 report lists each commit (`git log --oneline -<n>`).

`--message` overrides a default (e.g. `chore(init): scaffold acme workspace (nextjs, nestjs via nx)`); keep Conventional Commits and the `(init)` scope.

---

## 3. README.md

Written in Step 3 (before commit 2) from `assets/README-template.md`; describes the project, not DevFlow alone.

- **Sources:** QA.1–QA.3 (description, personas, features), Phase B2 records (architecture lines), scaffolded tree (structure, prerequisites with the versions resolved in Step 2), `devflow/config.md` `## Commands`, `package.json` scripts, `Makefile` targets (`make help` output) — a command not found in one of these is not listed.
- **Existing file:** created by a stack generator in this run (in no snapshot, boilerplate) → replace whole file. Existed before init (in the snapshot or tracked before init) → keep the user's content, insert/replace only the `readme` managed block: markers present → replace exactly that region; DevFlow-looking content without markers → ask; never a second copy.
- **Monorepo:** root `README.md` lists every app (`App | Path | Stack`); per-app READMEs from generators stay untouched.
- **DevFlow workflow section** always present: `devflow.plan` next step, pipeline order, `devflow.auto <task.md|plan.md|idea>`, links to `AGENTS.md`, `devflow/README.md`, `project-blueprint.md`.
