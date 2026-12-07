# 0001 — Markdown + bash/jq only, no external runtime

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** foundation
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/architecture.md` (Design constraints); `templates/devflow/CONTRIBUTING.md`; `scripts/build-plugin.sh`; `templates/devflow/scripts/*.sh`; `templates/devflow/hooks/*.sh`
- **Enforced by:** `templates/devflow/scripts/run-hook-tests.sh`; `templates/devflow/scripts/validate-skills.sh`; `scripts/build-plugin.sh`

## Context

DevFlow runs inside user repositories across heterogeneous stacks (Flutter, Angular, Next.js, NestJS) on both Claude Code and Antigravity CLI. Requiring Node.js, Python, or a compiled binary inside the plugin would break installs, complicate distribution, and couple plugin hooks to consumer toolchains.

## Options considered

1. **Markdown prompts + POSIX/bash scripts + `jq` (with `yq` optional for YAML)** — zero compilation, inspectable text, identical execution across developer machines and CI once `jq` is installed. Limitation: complex JSON/YAML transformations and floating-point arithmetic rely on `jq`/`awk`.
2. **TypeScript/Node.js plugin runtime** — richer types and libraries, but requires bundling, a matching Node version in every consumer repo, and build artifacts for every platform. Rejected.
3. **Python helper package** — standard on macOS/Linux, but creates virtualenv/interpreter version drift (`python3` differences) across consumer environments. Rejected.

## Decision

Every skill, agent, and reference is plain Markdown; every hook, validator, state script, and builder is a shell script using core POSIX utilities and `jq` (with `yq` required only for optional instinct distillation).

## Consequences

- Consumer projects need no DevFlow package installation or compile step — only `git` and `jq` (`devflow-state.sh` even degrades cleanly to Markdown-only mode when `jq` is absent).
- All script logic must remain POSIX/bash-compatible (macOS BSD `sed`/`awk` safe, `LC_ALL=C` for floats) and covered by `run-hook-tests.sh`.
- Skills stay readable, diffable, and directly editable in `templates/devflow/`.
