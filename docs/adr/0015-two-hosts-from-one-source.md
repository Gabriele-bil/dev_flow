# 0015 — Two hosts from one source

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** hosts
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `scripts/build-plugin.sh`; `scripts/builders/build-claude.sh`; `scripts/builders/build-antigravity.sh`; `templates/devflow/hooks/lib/payload.sh`
- **Enforced by:** `scripts/build-plugin.sh` (`agy plugin validate --strict`); `templates/devflow/hooks/tests/test-antigravity-build.sh`; `templates/devflow/hooks/tests/test-host-payloads.sh`

## Context

DevFlow targets both Claude Code and Antigravity CLI, which differ in plugin root tokens, slash-command separators (`/devflow:step` vs `/devflow-step`), tool names (`AskUserQuestion` vs `ask_question`, `Agent` vs `invoke_subagent`), hook event schemas, and model tiers. Maintaining two separate skill trees would immediately drift.

## Options considered

1. **Single canonical source in `templates/devflow/` compiled by `scripts/build-plugin.sh` into `dist/devflow/` (Claude Code) and `dist/devflow-antigravity/` (Antigravity CLI), paired with a host-normalizing hook library (`hooks/lib/payload.sh` + `emit.sh`)** — zero source duplication, deterministic host translation, validated on every build. Limitation: skills must keep body size under Antigravity's 24,000-byte cap (`validate-skills.sh --strict`).
2. **Maintain parallel `templates/claude/` and `templates/antigravity/` trees** — doubles every edit and invites drift across 60+ skills. Rejected.
3. **Runtime prompt conditionals inside skills** — wastes context tokens on host-specific instructions irrelevant to the active host. Rejected.

## Decision

All skills, agents, adapters, references, and hooks are authored once in `templates/devflow/` using host-neutral tokens (`@devflow/...`, `/devflow.<step>`) and compiled by `scripts/build-plugin.sh` into host-native plugins under `dist/devflow/` and `dist/devflow-antigravity/`, while hooks normalize stdin/stdout via `hooks/lib/{payload,emit}.sh`.

## Consequences

- Editing `dist/` directly is forbidden (`AGENTS.md`); every source change requires running `bash scripts/build-plugin.sh`.
- `validate-skills.sh --strict` enforces the 24,000-byte Antigravity body limit on every `SKILL.md`.
- Hook behavioral tests (`test-host-payloads.sh`) verify identical guard and telemetry behavior against real fixtures from both hosts.
