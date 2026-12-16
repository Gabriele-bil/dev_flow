# 0047 — Format/typecheck Stop hook wakes Claude asynchronously

- **Status:** Accepted
- **Date:** 2026-12-14
- **Area:** hooks
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `stop-format-typecheck.sh` was the one deliberately synchronous heavy hook (up to 90 s at the end of every turn with changed files), and its report reached only the user as a `systemMessage`, so Claude never fixed what it found. Claude Code's `asyncRewake` hook field (used by `security-guidance` in `anthropics/claude-plugins-official`) runs a hook in the background and wakes the model only when the hook exits 2, delivering its stderr. Verified with Claude Code 2.1.332 (`claude plugin validate`).
- **Enforced by:** `templates/devflow/hooks/tests/test-stop-format-typecheck.sh` (T-rewake: exit 2 + report on stderr on issues, Antigravity path exits 0); `templates/devflow/hooks/tests/test-antigravity-build.sh` (generated Antigravity `hooks.json` carries only `command`/`timeout`)

## Context

ADR 0013 keeps I/O-heavy hooks async and allowed one exception: the format/typecheck Stop hook stayed synchronous so its report could appear at the end of the same turn. That cost every turn its wait, and the report was advice to the user rather than work for the agent.

## Options considered

1. **`asyncRewake` on the hook, `df_rewake` in `templates/devflow/hooks/lib/emit.sh`.** Clean run: silent, no wait. Issues: the report goes to stderr and the hook exits 2, so Claude Code wakes the model with the report (the model-visible body is stderr, or stdout when stderr is empty — `rewakeMessage` / `rewakeSummary` are user-facing, so `df_rewake` appends the "continue with the user's original request" instruction to the body itself); stdout also carries `decision: block` + `reason` for the synchronous fallback (single-shot `claude -p`). Limitation: Claude Code only — the Antigravity build registers the hook synchronously and keeps the user notice.
2. **Plain `async: true`.** No wait, but an async hook's output reaches nobody. Rejected.
3. **`if:` filters on the Bash `PreToolUse` guards** (same proposal). Rejected for now: project rules (ADR 0046) must see every command, the stamp guard matches too many command shapes for `if` globs, and the destructive guard's fast path already cuts most of its cost (T8 measurements).

## Decision

`stop-format-typecheck.sh` is registered with `asyncRewake: true`, a `rewakeMessage` and a `rewakeSummary`; on issues it emits through `df_rewake` and exits 2. The Antigravity build drops the Claude-only fields and keeps the hook synchronous with `df_notify`. `stop-learn-distill.sh` stays `async`: it has nothing to tell the model.

## Consequences

- Turns end without waiting for format/lint/analyze; Claude fixes reported issues on its own (or says why not), instead of the user reading a notice.
- Claude Code versions without `asyncRewake` run the hook synchronously; exit 2 from a Stop hook still hands the stderr report to the model, so behavior degrades to "sync and fix", not to silence.
- A new hook that needs to speak to the model after the turn uses `df_rewake` + `asyncRewake`, never `async` alone.
