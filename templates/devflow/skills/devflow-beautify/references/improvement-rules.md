# Improvement Rules (`devflow.beautify` Step 4)

## Severity labels

| Prefix | Meaning | Action |
| --- | --- | --- |
| **Critical:** | Security risk, wrong behavior vs plan, data loss risk | Must fix before treating beautify as done |
| *(none)* | Required | Fix before merge / next pipeline step |
| **Nit:** | Minor style preference | Optional |
| **Optional:** / **Consider:** | Suggestion | Worth doing; not required |
| **FYI:** | Context only | No code change required |

## Certain improvements (apply directly)

- Deterministic low-risk style fixes defined by `devflow/context/constitution.md` / adapter conventions
- Hardcoded visual styles with a design-system equivalent (`DESIGN.md` or tokens)
- Imports violating repo import conventions; naming violations against project conventions
- Obvious logic leaking into presentation layer
- **Silent catch (`silent-catch`):** empty/swallowed `catch` or `.catch()` without rethrow, typed error return, or subject-specific log
- **Critical** issues uncovered in correctness or security (fix immediately)

## Opinable improvements

- **Run mode** (`.devflow-run.json` present): never propose, never apply. Log each candidate in `plan.md` `## Decision flags` per `@devflow/references/run-mode.md` (`decision: "not applied"`).
- **Interactive mode:** collect every opinable proposal first (structural refactors, provider scope changes, subjective naming, public API signature changes, non-obvious simplifications), then ask **once** with `AskUserQuestion` / `ask_question` (`multiSelect: true`, up to 4 questions in one call; each option `[file] — change — why the code is as it is today` Chesterton rationale). Apply only selected options; run tests if feasible.

## Dead code (scope-limited)

Check **only** implement-touched files for unused imports, unreachable branches, or orphaned symbols:
- Remove directly when obviously safe (unused import, dead branch after deterministic refactor).
- If removal affects callers outside summary, list explicitly and ask: `Dead code candidates: … — remove now?`
- **Barrel file exception:** never auto-remove imports from barrel/re-export files (`index.ts`, `_domain.dart`, `_data.dart`, `*_*.dart`, `*.barrel.ts`); list as candidates and ask.
