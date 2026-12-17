# Integration & E2E Tests (`devflow.test` Step 3–6, item 4)

Smoke E2E gate (ADR 0033). Follow `plan.md` `## Test plan`, Slice 1 selector/API contracts, and `[e2e]`/`[api]` AC tags per active adapter `steps/test.md`.

## Depth

- `quick`: smoke E2E optional.
- `standard`: **≥1 smoke E2E spec** covering primary user flow (`UC-1`).
- `thorough`: **1 smoke E2E spec per active Use Case** (`UC-1..N`).

## Stack targets

- Web (`nextjs`, `angular`): Playwright spec (`e2e/*.spec.ts`) using `data-testid` / accessible roles.
- 3D web (`threejs`): Playwright spec (`e2e/*.spec.ts`) waiting for the app's scene-ready flag, then `toHaveScreenshot()` of the canvas + overlay assertions by accessible roles (`${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/test.md`).
- Backend (`nestjs`): Supertest (`test/*.e2e-spec.ts`).
- Mobile (`flutter`): Maestro (`.maestro/`) or `integration_test`.

Individual `[e2e]`/`[api]` ACs without a dedicated spec or runnable target degrade to `PARTIAL` (`L4a/L4b: N/A`), never `FAIL`.

## E2E run policy (ADR 0033 amended)

- Run each E2E spec **once**, keyed on its own files: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/verify-stamp.sh" run e2e:<scope> --input <spec> [--input <page-object/fixture>] -- <cmd>` — passing spec not re-run until one of those files changes.
- On failure: fix root cause (never `retry(N)`), re-run once; at most **3 fix attempts** per spec.
- Still failing after 3rd fix → append `- <path> | <last failure, one line> | <YYYY-MM-DD> | <NNN>` to `devflow/test-quarantine.md`, mark covered `[e2e]`/`[api]` ACs `PARTIAL` (`L4b: quarantined`) in `verification.md`, move on — no Escalation Ladder for quarantined E2E specs.
- Unit tests keep the failure handling in `references/failure-handling.md`.
