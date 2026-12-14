# Build Discipline & Parallel Leaf Execution (`devflow.implement` Step 4)

## Build discipline (lazy ladder)

Best code = code never written. Before writing any code, stop at the first rung that holds:

1. Needs to exist at all? Speculative need → skip (YAGNI).
2. Already in codebase? Reuse helper/util/type/pattern (`devflow/context/registry.md` + shared folder — Step 1 pre-check).
3. Stdlib covers it? Use stdlib.
4. Native platform feature covers it? CSS over JS, DB constraint over app code.
5. Already-installed dependency solves it? Never add a dependency for what a few lines do.
6. Can be one line? One line.
7. Only then: minimum code that works.

Supporting rules:
- Bug fix = root cause, not symptom. Check callers of touched function; fix shared path once.
- Complex requirement → ship lazy version + flag bigger question in same response. Never stall.
- Deliberate simplification with known ceiling → one `ceiling:` comment naming ceiling + upgrade path.
- **Never lazy about:** understanding the code, trust-boundary validation, data-loss error handling, security, accessibility, anything an AC explicitly requires.

## Parallel leaf files (`[P]`)

After the contracts slice (`Slice 1`) is `[done]`, File List entries marked `[P]` in the same batch are independent leaves:

- **Interactive session:** slice-level wave parallelism (`references/orchestration.md`) takes priority; `[P]` leaves inside a single-slice wave dispatch together only within remaining fan-out capacity — Claude Code: Agent (general-purpose; `model` from `[route:]` per `${DEVFLOW_PLUGIN_ROOT}/references/model-selection.md`, default `sonnet`); Antigravity: `invoke_subagent` with `Workspace: 'inherit'` and `Model` from `[route:]` (`light`→`flash_lite`, `strong`→`pro`, default `inherit`). Prompt = 4-part brief (`Change`, `Contract`, `Test`, `Out of scope`), allowed files, test command, and `"reply <path>: done or <path>: failed — <reason>"`. Wait for all, run Step 6 checks once for the batch, retry any failed entry here.
- **Run mode / no subagents:** implement `[P]` entries inline, in order.

## Regression-first (`fix/` features)

For `fix/` features where `### 001.` is the regression test, enforce observe-fail → fix → observe-pass: run `### 001.` before editing production code — between `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" red on --test <path>` and `red off` so the expected failure is not counted as a tool error — and confirm it fails **on its assertion** (compile/import/fixture errors do not count; if it passes or cannot fail on the assertion, stop before applying any fix).
