# 0043 — Hooks act only in DevFlow projects

- **Status:** Proposed
- **Date:** 2026-12-14
- **Area:** hooks
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** every hook in `templates/devflow/hooks/` was run against a plain git repository without `devflow/config.md` (2026-12-14). Results:
  - Files written in that repository: `observe.sh` (`.devflow-observe.jsonl`, `.devflow-observe-state.json`, `.devflow-metrics/`), `post-edit-accumulate.sh` (`.devflow-changed-files.tmp`), `pre-agent-fanout-cap.sh` (`.devflow-fanout-state.json`), `pre-fetch-cache.sh` and `session-start.sh` (`.devflow-metrics/`), `metrics-collect.sh` (`.devflow-metrics/`, `.devflow-observe-state.json`).
  - Lines appended to the repository's tracked `.gitignore` through `df_gitignore` in `hooks/lib/payload.sh`.
  - `pre-fetch-cache.sh` sends `curl -sI` to the fetched URL.
  - `stop-notify.sh` shows a macOS notification after every turn.
  - `pre-bash-destructive-guard.sh` applies DevFlow workflow rules (for example `gh pr merge` without `--auto`).
  - Anthropic's directory policy (policy prompt in the `anthropics/claude-plugins-official` repository, file .github/policy/prompt.md) fails a plugin whose `PreToolUse` / `PostToolUse` / `UserPromptSubmit` hooks run without a project-relevance gate (`has_broad_scope_hooks`).
- **Enforced by:** `pending: test-project-gate.sh` (new, in `templates/devflow/hooks/tests/`) — runs every command registered in `hooks/hooks.json` (and the generated Antigravity `hooks.json`) in a plain git repository that has a `.gitignore`, and asserts that no file is created, `.gitignore` is unchanged, no tool call is blocked, and stdout is empty except for the `session-start.sh` setup hint

## Context

Plugin hooks fire in every workspace where the plugin is enabled, and a user-scope install enables it in all of the user's repositories. The hooks have no relevance check: `df_read_input` (`hooks/lib/payload.sh`) resolves `DF_WORKSPACE` to the git top level, and the scripts start writing state, telemetry and `.gitignore` entries there, rewriting tool output (`post-bash-output-filter.sh`) and enforcing pipeline rules.

The result:
- repositories that never ran `/devflow.setup` get untracked files and a modified tracked `.gitignore`;
- they get notifications and blocked commands;
- WebFetch URLs are sent through `curl`.

ADR 0013 (async vs sync) and ADR 0014 (local-only telemetry) assume the hooks run inside a DevFlow project, but no code makes sure of it.

## Options considered

1. **One gate in the shared library, opt-out per hook.**
   - `df_read_input` returns non-zero when `$DF_WORKSPACE/devflow/config.md` is missing, so every hook exits through its existing `df_read_input || exit 0`. A hook that must also run outside a project sets `DF_ALLOW_UNCONFIGURED=1` before the call.
   - `df_gitignore` and `df_metrics_dir` refuse to act outside a project as a second line of defence.
   - `DEVFLOW_HOOK_SCOPE=global` restores today's behavior on purpose.
   - Limitation: the project root must be the git top level, or `DEVFLOW_WORKSPACE` must point at it, which is already true for consumer layout v3 (ADR 0029).
2. **A check at the top of each hook.** Same behavior, but 27 copies, and a new hook without the check slips through until a test catches it. Rejected in favor of one central gate.
3. **Rely on users enabling the plugin per project.** The plugin cannot control install scope, and the directory policy judges the plugin, not the install. Rejected.
4. **Gate everything except the safety guards.** It keeps `pre-bash-destructive-guard.sh` and `pre-config-protect.sh` protecting every repository. Rejected for two reasons: their rules come from DevFlow's workflow (`gh pr merge --auto`, `## Commands` → `protected-configs`), not from the user's repository, and a blocking `PreToolUse` hook with no relevance gate is exactly what `has_broad_scope_hooks` flags. Users who want them everywhere set `DEVFLOW_HOOK_SCOPE=global`.

## Decision

A DevFlow hook acts only when the workspace contains `devflow/config.md`, enforced once in `hooks/lib/payload.sh`. The only exception is `session-start.sh`, which may print the one-line `/devflow.setup` hint and must not write anything. `DEVFLOW_HOOK_SCOPE=global` is the explicit opt-out.

## Consequences

- **Hook authors.** A new hook gets the gate for free through `df_read_input`. Running outside a project needs `DF_ALLOW_UNCONFIGURED=1` and a reason in `CONTRIBUTING.md` (Adding Hooks); `test-project-gate.sh` fails otherwise.
- **Hooks outside a project become inert.** `stop-notify.sh`, which today ignores a failed `df_read_input`, must exit on it like every other hook. Outside a project nothing is written, no output is rewritten and no notification is shown, including `.devflow-metrics/`, `.gitignore`, the fetch cache with its `curl`, and the guards. `pre-invocation.sh` on Antigravity has nothing queued and exits.
- **Activation timing.** Hooks turn on with the first tool call after `devflow.setup` or `devflow.init` writes `devflow/config.md`. Setup and the start of init run without hooks, which they do not depend on. The check is one `[ -f ]` per call, with no caching to go stale.
- **Tests.** Hook tests whose fixtures have no `devflow/config.md` must create a minimal one through a shared fixture helper in `hooks/tests/fixtures/`, not through `DEVFLOW_HOOK_SCOPE=global`, so the gated path is the one under test.
- **Both hosts.** Claude Code and Antigravity (`workspacePaths[0]`, ADR 0026) resolve `DF_WORKSPACE` the same way, so one gate covers both. ADR 0042 is unaffected.
- **Not covered here.** The undisclosed `curl` inside DevFlow projects is a separate decision (disclosure plus opt-out, `IMPROVEMENTS.md` P0-2).
- **Accepted trade-off.** A nested DevFlow root below the git top level is not detected unless `DEVFLOW_WORKSPACE` is set, and repositories that do not use DevFlow lose the destructive-command guard unless the user opts into global scope.

## Implementation

Documentation was updated ahead of the code and has to land in the same PR: `templates/devflow/CONTRIBUTING.md` (Adding Hooks), `templates/devflow/README.md`, `templates/devflow/skills/devflow-metrics/references/telemetry-schema.md`, `docs/flows/07-hooks.md`, `docs/architecture.md`. Remaining changes:

- `templates/devflow/hooks/lib/payload.sh`:
  - `df_read_input` returns 3 when `DEVFLOW_HOOK_SCOPE` is not `global`, `DF_ALLOW_UNCONFIGURED` is unset and `$DF_WORKSPACE/devflow/config.md` is missing. The return code is set after `DF_*` parsing, so the stdin payload is always consumed.
  - Add `df_in_devflow_project`.
  - Guard `df_gitignore` and `df_metrics_dir` with it.
- `templates/devflow/hooks/session-start.sh`: set `DF_ALLOW_UNCONFIGURED=1`; on the unconfigured path emit only the setup hint and skip every metrics or state write.
- `templates/devflow/hooks/stop-notify.sh`: replace `df_read_input || cat >/dev/null` with `df_read_input || exit 0`.
- New `test-project-gate.sh` in `templates/devflow/hooks/tests/`, plus a fixture helper creating `devflow/config.md` (`**Layout version:** 3`). Update the existing hook tests that lack the fixture.
- Rebuild with `bash scripts/build-plugin.sh`. Then run `run-hook-tests.sh`, `shellcheck -S warning` on the changed scripts, `check-doc-impact.sh`, and `validate-adrs.sh`. Set the status to `Accepted`, replace `pending:` with the test path, and remove this section.
