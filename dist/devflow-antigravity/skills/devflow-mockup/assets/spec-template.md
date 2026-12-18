# Mockup Spec Template (`devflow.mockup` Step 3 → `devflow/mockups/[slug]/spec.md`)

Filled per `references/behaviour-spec.md`. Every `fake` row needs a `MOCK(<ID>)` marker in code and a `### <ID>` details block; `mock-ledger.sh check` enforces both. Real implementation flips a row to `real` and removes its markers.

```markdown
---
summary: Mockup behaviour spec for [Product] — pages, actions, real logic behind every fake.
read_when: Implementing a page of the [slug] mockup for real, or extending the mockup.
updated: [YYYY-MM-DD]
owner: devflow
status: draft | mockup-ready
target: html | app
code_root: [devflow/mockups/[slug]/site | apps/web/src]
design_skill: impeccable | fallback
---
> Index: [mockups/[slug]/README.md](README.md)

# Mockup Spec — [Product]

**Primary action:** [the one thing users must do] · **Personas:** [Customer, Admin] · **App:** [app or —]
**Run it:** [open devflow/mockups/[slug]/site/index.html | `npm run dev` → /route] · **States:** `?state=loading|empty|error` + dev panel

## Design direction

[`DESIGN.md` present → "Follows DESIGN.md" + deviations, if any. Absent → visual direction (one line, 3 adjectives) · palette roles · type pairing · spacing scale · motion level · references borrowed from.]

## Domain model

| Entity | Field | Type | Required | Constraints / relations |
|--------|-------|------|----------|-------------------------|
| [Pet] | [name] | [string] | [yes] | [1–60 chars, unique per owner] |

## Pages

| ID | Page | Route | Personas | Access | Goal | Primary action |
|----|------|-------|----------|--------|------|----------------|
| P-01 | [Pet list] | `[/pets]` | [Customer] | [signed in] | [find a pet fast] | [Add pet] |

---

## P-01 — [Pet list]

**Route:** `[/pets]` · **Access:** [signed in] · **Headline:** [≤ 10 words] · **Blocks:** [header → filters → list → pagination] · **Link back:** [→ P-00 Home]

### Information

- **[Section]:** [field (type) ← Entity.field] · sort [default] · page size [N]
- **States:** loading — [skeleton rows] (mock: `?state=loading`; real: fetch in flight) · empty — [copy + CTA] · error — [message + retry] · success — [—]

### Actions

| ID | Action | Type | Mock | Mock behaviour | Real logic |
|----|--------|------|------|----------------|------------|
| P-01.A1 | [Load pets] | data load | fake | [600 ms → fixtures.pets filtered] | [GET /pets?status&page] |
| P-01.A2 | [Add pet] | navigation | real | [→ P-02] | [→ P-02] |
| P-01.A3 | [Archive pet] | destructive | fake | [confirm → remove from memory → undo toast] | [PATCH /pets/:id archived=true] |

### P-01.A1 — [Load pets]

- **Trigger:** [enter page; filter change; page change]
- **Input & validation:** [status ∈ active|archived; page ≥ 1]
- **Logic:** 1. [...] 2. [...]
- **Data contract (proposed):** [GET /pets?status=&page= → 200 { items: Pet[], total }]
- **State changes:** [list, total count, URL query]
- **Side effects:** [—]
- **Errors:** [network → error state + retry; 401 → sign-in]
- **Permissions:** [owner sees own pets; admin sees all (assumed)]
- **Edge cases:** [0 results with filter → "No pets match" + clear filters]
- **Acceptance:** GIVEN [...] WHEN [...] THEN [...]
- **Mock:** [`mock/api.js:loadPets` — ignores auth, fixed 600 ms]

### Business rules

- [Rule in words, with the actions it governs: `P-01.A3`]

---

## Cross-page logic

- **Session / auth:** [...]
- **Navigation:** [global nav items → page IDs]
- **Shared state, notifications, i18n, flags:** [...]

## Contracts

| Operation | Request | Response | Errors | Used by |
|-----------|---------|----------|--------|---------|
| [GET /pets] | [status, page] | [{ items: Pet[], total }] | [401] | P-01.A1 |

## Open questions

| ID | Action | Question | Options | Shown in mockup |
|----|--------|----------|---------|-----------------|
| Q-1 | [P-01.A3] | [Can archived pets be restored?] | [yes, by owner · admin only · no] | [undo toast only] |

## pages.md delta

[Pages not in `devflow/design/pages.md` — `P-NN · name · route` — or "none / no pages.md".]

## Real implementation

- Slice by page group → `devflow.task devflow/mockups/[slug]/spec.md` (cite `P-NN` / `P-NN.AN` in UCs).
- Each task flips its rows to `real` and removes their markers: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/mock-ledger.sh" residual [code_root] --ids [IDs]` exits 0.
- Mockup done for real: `mock-ledger.sh residual [code_root]` exits 0.
```
