# devflow-metrics — local telemetry schema

All telemetry lives in `.devflow-metrics/` at the workspace root. It is local only: hooks append JSONL rows, nothing is sent anywhere, and the folder is gitignored (`devflow.init`, `devflow.setup` and the first hook write add `.devflow-metrics/` to `.gitignore`; `devflow.doctor --fix` repairs a missing entry). Telemetry is written only in DevFlow projects: without `devflow/config.md` in the workspace no hook creates the folder (ADR 0043 in the DevFlow repo; `DEVFLOW_HOOK_SCOPE=global` opts back in).

| Variable | Effect |
| --- | --- |
| `DEVFLOW_METRICS_DIR=<path>` | Relocate the folder (no `.gitignore` entry is added for a custom path) |
| `DEVFLOW_METRICS_DIR=off` | Disable all telemetry |
| `DEVFLOW_METRICS_LOG`, `DEVFLOW_TIMINGS_LOG`, `DEVFLOW_FILTER_STATS`, `DEVFLOW_MODEL_SWITCH_LOG` | Redirect one file (`off` disables it) |
| `DEVFLOW_PRICING_JSON` | Override the USD/MTok table used for cost estimates |

Each file rotates to `<file>.1` past 2 MiB; `metrics.sh` reads both. Root-level logs from before 2.1 (`.devflow-metrics.jsonl`, `.devflow-timings.jsonl`, `.devflow-filter-stats.jsonl`, `.devflow-model-switch.jsonl`) move into the folder on first use.

Privacy: no prompt text, file content or tool output is stored — only sizes, names and counts. `filter-stats.jsonl` keeps the first 60 characters of filtered shell commands.

## Files

| File | Writer (event) | One row per |
| --- | --- | --- |
| `turns.jsonl` | `stop-metrics.sh` (Stop) | model turn with token usage |
| `timings.jsonl` | `stop-metrics.sh`, `post-task-create.sh` | devflow command turn (board timeline) |
| `tools.jsonl` | `observe.sh post` (PostToolUse / PostToolUseFailure) | tool call |
| `context.jsonl` | `lib/emit.sh` `df_context` (any hook) | context injection by a devflow hook |
| `sessions.jsonl` | `metrics-collect.sh` (SessionStart, PreCompact, SessionEnd) | session start, compaction, session end |
| `prompts.jsonl` | `metrics-collect.sh prompt` (UserPromptSubmit) | user prompt |
| `subagents.jsonl` | `metrics-collect.sh subagent-stop` (SubagentStop) | finished subagent |
| `filter-stats.jsonl` | `post-bash-output-filter.sh` | filtered shell output |
| `model-switch.jsonl` | `post-model-switch.sh` | model switch |
| `features.jsonl` | `post-task-create.sh`, `devflow-state.sh` | feature lifecycle (`start`, `complete`, `status_change`, `ship_bump`, `backprop`, `gate`) |
| `checks.jsonl` | `verify-stamp.sh` | stamped check execution (`test`, `lint`, `analyze`, `build`, `e2e`, `format`, `codegen`) |
| `verifications.jsonl` | `devflow-state.sh set plan tested` | AC verification run (`verification.md` counts + attempt) |
| `reviews.jsonl` | `devflow-state.sh review-log` (`devflow.ship`) | ship review synthesis (findings, validator discards, rework target) |
| `runs.jsonl` | `devflow-state.sh run arm\|bump\|disarm` | autonomous run lifecycle (`run_id`, mode, result, duration) |
| `feedback.jsonl` | `devflow-state.sh feedback` (devflow.pr) | workflow feedback note |
| `risk.jsonl` | `pr-risk.sh` (`devflow.pr` Step 5b) | PR risk score snapshot at PR open (`score`, `class`, `core`, `types`, `files`) |
| `handoffs.jsonl` | `devflow-state.sh handoff write\|consume` | session handoff write/consume lifecycle (`event`, `reason`, `lines`, `writer`, `age_s`, `via`) |
| `slices.jsonl` | `devflow-state.sh slice-log` | parallel wave & `slice-implementer` dispatch (`implement.wave`, `implement.slice`, `implement.wave_fix`) |
| `playbook.jsonl` | `playbook.sh query\|add\|seen\|recurrence` | playbook injections, candidate additions, dedup hits, and post-injection recurrences |
| `docs.jsonl` | `docs-packet.sh log`, `docs-drift.sh --log` | doc-keeper updates (`docs.update`) and drift audits (`docs.audit`) |
| `tests.jsonl` | `test-brief.sh log` | test-author runs, arbitration verdicts (`code`, `test`, `spec`), and E2E suite stats |
| `instincts.jsonl` | `session-start-learnings.sh`, `post-edit-instinct-context.sh` | instinct IDs injected into context |
| `.pending/` | `observe.sh pre` | in-flight tool call start (ms), removed by `post`; stale marks swept at session start |

**Envelope v2 common fields** (injected by `df_metric` / `df_envelope_json`; rows without `schema` are v1): `schema` (`2`), `ts` (UTC ISO-8601), `plugin_version`, `host` (`claude` / `antigravity`), `run_id` (when `.devflow-run.json` is armed), `feature`, `feature_source` (`branch` from `feat/NNN_*`, `artifact` from `devflow-state.sh`, or `state` from `.devflow-state.json`), `pricing_version` (`2026-12-04` on cost rows), `session`, `command`, `step`, and `next_step`. In `turns`, `timings`, `tools` and `subagents` rows `step` is `devflow.<command>` — the step that ran — and `next_step` is the `.devflow-state.json` pointer. Rows written by plugin 2.2.0 or earlier carry no `schema` field and the pointer in `step`.

### turns.jsonl

`input_tokens`, `output_tokens`, `cache_creation_tokens`, `cache_read_tokens` (tokens read from the prompt cache), `thinking_tokens`, `api_calls`, `context_tokens` (prompt size of the turn's last model call — the context window in use), `peak_context_tokens`, `tool_calls` (`{name: count}`), `skills` (Skill tool inputs), `slash_commands`, `compactions`, `web_searches`, `model`, `estimated_cost_usd`, `duration_ms` / `duration_sec`, `started_at`, `ended_at`, `plugin_version`. Usage counts only transcript lines appended since the previous Stop of the same transcript (one offset per transcript, so interleaved sessions — Antigravity orchestrator and workers — do not re-read each other's history), so rows sum without double counting. Antigravity rows written by plugin 2.2.0 or earlier can be cumulative within a session.

Duration source, first available: UserPromptSubmit mark → first tool call of the turn (devflow projects) → first transcript timestamp of the turn (≤ 6 h).

### tools.jsonl

`tool`, `kind` (`shell`, `write`, `edit`, `read`, `explore`, `ask`, `fetch`, `subagent`, `other`), `duration_ms` (pre→post, matched by `tool_use_id`; Antigravity: `conversationId-stepIdx`), `is_error`, `output_chars` / `output_tokens_est` (tool output returned to the model, before the bash filter), `skill`, `subagent_type`, `mcp_server`, `agent_type` (set when a subagent made the call). When `is_error` is true: `exit_code` (if available), `error_category` (`command_not_found`, `timeout`, `syntax_error`, `type_error`, `permission_denied`, `not_found`, `test_failure`, `shell_error`, `tool_error`), `error_msg` (sanitized, truncated to 120 chars).

### features.jsonl

`feature`, `event` (`start`, `complete`, `status_change`, `ship_bump`, `backprop`, `gate`), `status` (`started`, `pr-opened`, `done`, `blocked`), `from`, `to`, `iteration`, `ac_id`, `gap`, `gate`, `verdict`, `findings`, `branch`, `planned_files`, `touched_files`, `loc_added`, `loc_deleted`, `loc_test_added`.

### checks.jsonl

`check` (`test`, `lint`, `analyze`, `build`, `e2e`, `format`, `codegen`), `name` (full stamp name incl. `:<scope>` / `@<app>`), `status` (`pass`, `fail`, `stalled`, `timeout`), `exit_code`, `duration_ms`, `stalled`, `passed`, `failed`, `skipped`, `tree`.

### verifications.jsonl

`feature`, `result` (`PASS`, `PARTIAL`), `ac_total`, `pass`, `partial`, `fail`, `levels_run[]`, `attempt`.

### reviews.jsonl

`feature`, `reviewers[]`, `critical`, `required`, `optional`, `discarded_by_validator`, `rework_target` (`none`, `implement`, `plan`, `spec`), `iteration`, optional `by_reviewer` (`{<agent>: {reported, confirmed}}`, blocking findings before and after `finding-validator`) `discarded_categories[]` (review axis of each discarded finding), and `proven` / `suspected` (ADR 0044: confirmed correctness findings whose test failed on its assertion / did not). `metrics.sh` aggregates them into `quality.outcomes.reviews.by_reviewer[]` (`precision_pct` = confirmed / reported, lowest first), `discarded_categories[]` and `do_not_flag_candidates[]` (categories discarded ≥ 3 times).

### runs.jsonl

`run_id`, `event` (`arm`, `bump`, `disarm`), `mode` (`run`, `auto`), `feature`, `from`, `until`, `iteration`, `result` (`complete`, `human`, `stopped`), `steps[]`, `duration_ms`.

### feedback.jsonl

`feature`, `feedback` (user experience rating or note logged via `devflow-state.sh feedback`).

### risk.jsonl

`pr`, `feature`, `score`, `class` (`low`, `normal`, `high`), `adjusted_by_agent`, `primary_type`, `types[]`, `core` (boolean), `automerge` (`off`, `eligible`, `vetoed`), `labels_enabled` (boolean), `files[]` (for join with git reverts, 14-day hotfixes, and `backprop` events in `metrics.sh`).

### handoffs.jsonl

- `handoff.write`: `feature`, `step_from`, `step_to`, `reason` (`planned-boundary`, `slice-boundary`, `context-pressure`, `user-pause`, `blocked`, `auto-fallback`), `lines`, `bytes`, `writer` (`model`, `script-fallback`)
- `handoff.consume`: `feature`, `age_s`, `via` (`resume`, `step`, `session-start`)

### slices.jsonl

- `implement.wave`: `feature`, `wave`, `slices[]`, `duration_ms`
- `implement.slice`: `feature`, `slice`, `route`, `model`, `result`, `files`, `escalations`, `duration_ms`
- `implement.wave_fix`: `feature`, `wave`, `attributed`, `unattributed`, `duration_ms`

### playbook.jsonl

- `playbook.query`: `step`, `ids[]`, `paths_count`, `feature`
- `playbook.add`: `id`, `source` (`ship`, `backprop`, `ladder`, `manual`), `status` (`candidate`, `active`), `feature`
- `playbook.seen`: `id`, `seen`, `source`, `feature`
- `playbook.recurrence`: `id`, `feature`

### docs.jsonl

- `docs.update`: `feature`, `docs_updated`, `docs_proposed`, `duration_ms`
- `docs.audit`: `stale_docs`, `broken_refs`, `broken_cmds`, `env_drift`, `product_drift`, `freshness_score`

### tests.jsonl

- `test.author`: `feature`, `phase` (`acceptance`, `detail`), `tests_written`, `e2e_written`, `barrier_reads`, `duration_ms`
- `test.arbitration`: `feature`, `test`, `verdict` (`code`, `test`, `spec`), `rounds`
- `test.e2e`: `feature`, `specs`, `runs`, `flaky_detected`, `duration_ms`

### instincts.jsonl

`ts`, `hook` (`session-start-learnings` | `post-edit-instinct-context`), `session`, `ids` (array of injected instinct IDs). Used by `devflow.learn prune --stale`.

### context.jsonl

`hook` (script name), `event`, `chars`, `est_tokens` (chars / 4). Covers every `df_context` call: session orientation, instincts, post-edit instinct hints, soft warnings.

### sessions.jsonl

- `session_start`: `source` (`startup`, `resume`, `clear`, `compact`), `model`, `plugin_version`, `adapter`, `devflow_active`
- `compact`: `trigger` (`auto` / `manual`), `context_tokens` at compaction, `tool_calls_in_session`
- `session_end`: `reason`

### prompts.jsonl

`chars`, `est_tokens`, `slash_command` (first word when the prompt starts with `/`), `command` (devflow step when the slash command is a devflow one).

### subagents.jsonl

`agent_type`, `agent_id`, `model`, `api_calls`, token fields as in `turns.jsonl`, `peak_context_tokens`, `tool_calls`, `duration_ms`, `estimated_cost_usd`, `command` active in the parent session. Subagent usage lives in its own transcript, so these tokens are not part of `turns.jsonl`.

### hooks.jsonl (opt-in via `DEVFLOW_HOOK_PROFILE=1`)

Emitted on hook exit by `hooks/lib/payload.sh` only when `DEVFLOW_HOOK_PROFILE=1` (zero overhead by default): `ts`, `hook` (script filename), `event` (`PreToolUse`, `PostToolUse`, `Stop`, ...), `duration_ms`, `sync` (`true` for synchronous guards/hooks, `false` for async hooks).

### fetch-cache.jsonl

Sanitized `WebFetch` cache telemetry emitted by `hooks/pre-fetch-cache.sh` (zero URLs or content stored, P5): `ts`, `hit` (`true`/`false`), `status` (`"304"`, `"miss"`, `"no_validator"`, HTTP status), `age_sec` (cache entry age in seconds, `0` on miss). Note: `tools.jsonl` also extracts `mcp_tool` alongside `mcp_server` when calling MCP tools.

## Host coverage

| Signal | Claude Code | Antigravity CLI |
| --- | --- | --- |
| Turn tokens, cost | yes | tokens + cost estimate (Gemini pricing in `hooks/lib/payload.sh`) |
| Context per turn, thinking, tool mix, skills | yes | context + tool mix |
| Tool rows with duration | yes | yes (no output size: payload carries none) |
| Context injected by hooks | yes | yes |
| Session start | yes | yes |
| Prompts, compactions, session end, subagents | yes | no (events not available) |

### .devflow-observe.jsonl (workspace root, written by `observe.sh`)

One row per tool call event (`pre` / `post` / `stop`): `ts`, `event`, `tool`, `kind` (`shell`, `write`, `edit`, `read`, `explore`, `ask`, …), `session`, `step`, `feature`, `file` (written/edited path — churn learning), `read` (read path, relative to the workspace — re-read counting), `cmd` (shell command, first 300 chars), `is_error` (`post`). `metrics.sh` derives `quality.duplicate_reads` (reads of a file already read in the same session), `quality.unstamped_checks` (test/lint/analyze/format/e2e/build commands run outside `verify-stamp.sh`) and `quality.calls_by_step`.
