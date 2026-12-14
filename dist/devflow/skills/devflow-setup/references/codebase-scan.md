# Codebase Scan (`devflow.setup` Step 3b)

Run after questionnaire. Grounds `devflow/context/registry.md` in real patterns. Scan root = `.` (monorepo: once per declared app, scan root = app Path — see `monorepo.md` § Step 3b).

1. `Glob` adapter's primary feature directory relative to scan root (e.g. `lib/features/*/` Flutter, `src/app/*/` Angular, `app/*/` or `src/app/*/` Next.js) to enumerate existing feature/page folders.
2. Sample 2-3 existing file names per folder to infer naming conventions in use.
3. Per observed pattern extract: name, trigger condition (`when`), example file path.

Pre-fill `pattern-1`, `pattern-2` (optionally `pattern-3`) in the placeholder map before rendering — replacing questionnaire `[TODO: fill]` pattern values with real repo examples.

Sample 5-10 existing source files under scan root to infer `naming-conventions`:

- file naming pattern (snake_case.dart, kebab-case.ts, PascalCase.tsx, etc.)
- class and top-level function naming from file headers
- consistent pattern → pre-fill `naming-conventions`; else leave `[TODO: fill]`

Feature directory missing or empty → skip feature scan; use questionnaire values or adapter defaults for all constitution fields.
