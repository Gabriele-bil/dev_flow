# 0026 — Antigravity plugin paths are resolved at runtime, one build for every scope

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** build
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `scripts/builders/build-antigravity.sh` lines 31 and 235–240 (`@devflow/…` and `${CLAUDE_PLUGIN_ROOT}` rewritten to `$HOME/.gemini/config/plugins/devflow`); install with `--scope workspace` places the plugin in `.agents/plugins/devflow`; analysis F9
- **Enforced by:** pending: builder test that the agy output contains no absolute `$HOME/.gemini/config/plugins` path; install smoke test for both scopes

## Context

The Antigravity build hardcodes the user-scope install path into skills and hooks. A workspace-scope install lives elsewhere, so every plugin path in that install points to a location that may not exist or may hold a different version.

## Options considered

1. **Resolve the plugin root at runtime** — hooks compute it from their own location (`$(dirname "$0")/..`); skills use one placeholder that the host or a session-start hint resolves. One build serves both scopes.
2. **Build once per scope** — two `dist` outputs and two install paths to keep in sync. Rejected.
3. **Drop workspace scope** — simplest, but removes a supported install mode. Rejected.

## Decision

The builder stops writing absolute paths. Hooks and scripts derive the plugin root from their own path. Skills reference plugin files through a single root token; `session-start.sh` on Antigravity injects the resolved root once per session so the agent can expand it.

## Consequences

- Install location no longer matters; copying the plugin elsewhere keeps working.
- Skills on Antigravity depend on the session-start hint: if hooks are disabled, paths in skills are not resolved. `devflow.doctor` checks the hint is present.

## Implementation

- `scripts/builders/build-antigravity.sh`: replace the absolute rewrite with the root token; keep `${CLAUDE_PLUGIN_ROOT}` handling for hooks via self-location.
- `templates/devflow/hooks/session-start.sh` (agy branch): inject the resolved root.
- `scripts/doctor.sh`: check for agy.
- `bash scripts/build-plugin.sh`, `agy plugin validate --strict`, install test for user and workspace scope.
