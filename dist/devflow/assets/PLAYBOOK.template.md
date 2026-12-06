---
summary: Project AI anti-pattern playbook with verified fixes
read_when: Before planning, implementing, or reviewing code in touched paths (via playbook.sh query)
updated: {{date}}
owner: devflow
---
> Index: [devflow/README.md](README.md)

# AI Playbook

<!-- devflow-managed:start:playbook-intro -->
Anti-patterns introduced by AI in this project and their verified fixes.
Queried deterministically by `devflow.plan`, `devflow.implement`, and `devflow.ship` (`playbook.sh query`) for touched paths — never load this file whole into prompt context.
One entry = one real incident with a concrete source. Add manually via `/devflow:learn playbook add` or review `candidate` entries from `devflow.ship` / `devflow.backprop` / escalation ladder.
<!-- devflow-managed:end:playbook-intro -->

<!-- Example entry (commented):
### AP-001 — New HTTP client instead of ApiClient
- **Status:** active
- **Scope:** `src/features/**/*.service.ts` · steps: plan, implement · domain: typescript
- **Seen:** 2 — 004_pet-profile (ship R2), 007_orders (ship R1)
- **Anti-pattern:** Local fetch wrapper inside the feature folder.
- **Why wrong:** Bypasses auth interceptor and retry logic; expired token yields unhandled 401.
- **Fix:** Inject `ApiClient` from `src/shared/http/api-client.ts`; extend instead of duplicating.
- **Detect:** `grep -rln "fetch(" src/features | wc -l` · ratchet 0
-->

## Entries
