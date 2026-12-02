# devflow-metrics — local telemetry schema

All telemetry lives in `.devflow-metrics/` at the workspace root. It is local only: hooks append JSONL rows, nothing is sent anywhere, and the folder is gitignored (`devflow.init`, `devflow.setup` and the first hook write add `.devflow-metrics/` to `.gitignore`; `devflow.doctor --fix` repairs a missing entry).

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
| `features.jsonl` | `post-task-create.sh`, `devflow-state.sh` | feature lifecycle (start, complete, diff & LOC stats) |
| `feedback.jsonl` | `devflow-state.sh feedback` (devflow.pr) | workflow feedback note |
| `instincts.jsonl` | `session-start-learnings.sh`, `post-edit-instinct-context.sh` | instinct IDs injected into context |
| `.pending/` | `observe.sh pre` | in-flight tool call start (ms), removed by `post`; stale marks swept at session start |

Common fields: `ts` (UTC ISO-8601), `session`, `host` (`claude` / `antigravity`), `feature`, `command` (devflow command the turn belongs to: from the typed `/devflow.<step>`, the Skill tool loading `devflow-<step>`, or the artefact being written; last resort the state's `next_step`), `step` and `next_step`. In `turns`, `timings`, `tools` and `subagents` rows `step` is `devflow.<command>` — the step that ran — and `next_step` is the `.devflow-state.json` pointer (the pipeline's next step, one ahead at every transition). In every other file `step` is still that pointer. Rows written by plugin 2.2.0 or earlier carry the pointer in `step`.

### turns.jsonl

`input_tokens`, `output_tokens`, `cache_creation_tokens`, `cache_read_tokens` (tokens read from the prompt cache), `thinking_tokens`, `api_calls`, `context_tokens` (prompt size of the turn's last model call — the context window in use), `peak_context_tokens`, `tool_calls` (`{name: count}`), `skills` (Skill tool inputs), `slash_commands`, `compactions`, `web_searches`, `model`, `estimated_cost_usd`, `duration_ms` / `duration_sec`, `started_at`, `ended_at`, `plugin_version`. Usage counts only transcript lines appended since the previous Stop of the same transcript (one offset per transcript, so interleaved sessions — Antigravity orchestrator and workers — do not re-read each other's history), so rows sum without double counting. Antigravity rows written by plugin 2.2.0 or earlier can be cumulative within a session.

Duration source, first available: UserPromptSubmit mark → first tool call of the turn (devflow projects) → first transcript timestamp of the turn (≤ 6 h).

### tools.jsonl

`tool`, `kind` (`shell`, `write`, `edit`, `read`, `fetch`, `subagent`, `other`), `duration_ms` (pre→post, matched by `tool_use_id`; Antigravity: `conversationId-stepIdx`), `is_error`, `output_chars` / `output_tokens_est` (tool output returned to the model, before the bash filter), `skill`, `subagent_type`, `mcp_server`, `agent_type` (set when a subagent made the call). When `is_error` is true: `exit_code` (if available), `error_category` (`command_not_found`, `timeout`, `syntax_error`, `type_error`, `permission_denied`, `not_found`, `test_failure`, `shell_error`, `tool_error`), `error_msg` (sanitized, truncated to 120 chars).

### features.jsonl

`feature`, `event` (`start`, `complete`, `status_change`, `ship_bump`), `status` (`started`, `pr-opened`, `done`, `blocked`), `from`, `to`, `iteration`, `branch`, `planned_files`, `touched_files`, `loc_added`, `loc_deleted`, `loc_test_added`.

### feedback.jsonl

`feature`, `feedback` (user experience rating or note logged via `devflow-state.sh feedback`).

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

## Host coverage

| Signal | Claude Code | Antigravity CLI |
| --- | --- | --- |
| Turn tokens, cost | yes | tokens (no price table → cost omitted) |
| Context per turn, thinking, tool mix, skills | yes | context + tool mix |
| Tool rows with duration | yes | yes (no output size: payload carries none) |
| Context injected by hooks | yes | yes |
| Session start | yes | yes |
| Prompts, compactions, session end, subagents | yes | no (events not available) |

### .devflow-observe.jsonl (workspace root, written by `observe.sh`)

One row per tool call event (`pre` / `post` / `stop`): `ts`, `event`, `tool`, `kind` (`shell`, `write`, `edit`, `read`, …), `session`, `step`, `feature`, `file` (written/edited path — churn learning), `read` (read path, relative to the workspace — re-read counting), `cmd` (shell command, first 300 chars), `is_error` (`post`). `metrics.sh` derives `quality.duplicate_reads` (reads of a file already read in the same session), `quality.unstamped_checks` (test/lint/analyze/format/e2e/build commands run outside `verify-stamp.sh`) and `quality.calls_by_step`.
