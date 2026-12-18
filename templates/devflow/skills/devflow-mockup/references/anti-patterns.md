# devflow-mockup — anti-patterns and rationalizations

## Anti-Patterns

| Anti-Pattern | Problem | Fix |
| --- | --- | --- |
| Fake handler without `MOCK(P-NN.AN)` | Survives into production unnoticed | Marker on every fake handler; `mock-ledger.sh check` |
| Writing `DESIGN.md` / `PRODUCT.md` from here | Breaks ownership (ADR 0030) | Direction lives in `spec.md`; setup/init own design files |
| Real backend calls, auth or persistence in the mockup | Not a mockup anymore; skips task/plan gates | Fixtures + in-memory or `localStorage` state only |
| Building pages before `spec.md` lists their actions | Screens drift from the agreed behaviour; spec written after the fact describes the code, not the product | Step 3 before Step 4, always |
| Fixtures inline in components | Replacement misses some; shape drifts from the domain model | One fixtures module typed by `## Domain model` |
| Inert buttons or `href="#"` | Review misses whole flows | Fake handler or real navigation for every control |
| Only the happy path viewable | Loading/empty/error never reviewed, then invented during implementation | State switch (`references/fake-actions.md` §5) |
| Fake that diverges silently from the real logic (e.g. no validation) | Reviewer approves behaviour the real code will not have | Real client rules in the fake; differences written in the details `Mock` line |
| Editing `devflow/design/pages.md` | `pages.md` is the init-owned screen contract | List new pages in spec `## pages.md delta` |
| Writing `task.md` from the spec here | Skips task's INVEST, BDD and review gates | Hand off to `devflow.task` |
| Running `/impeccable critique`, `audit`, `polish`, `live` from the skill | User-triggered commands (`design-skill.md`) | Suggest them in the handoff |

## Common Rationalizations

| Thought | Reality |
| --- | --- |
| "It's a mockup, logic can be described later" | Later nobody remembers what the fake toast stood for; the spec is the deliverable as much as the screens |
| "Button can stay inert, nobody clicks it in a demo" | Inert controls hide missing flows; every control gets a fake handler or a real navigation |
| "Hardcode data in the component, faster" | Scattered fixtures are never all found; one fixtures module + markers is what makes replacement complete |
| "Pick the business rule that seems obvious" | Obvious to the model is an invented rule; mark `assumed` or ask |
| "impeccable is missing, so skip the craft passes" | Passes are a checklist, not a tool; fallback applies them directly |
| "Ledger check is bureaucracy for a demo" | It is the only proof that real implementation can find every fake |
