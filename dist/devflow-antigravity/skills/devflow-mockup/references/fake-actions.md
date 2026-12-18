# Fake Actions (`devflow.mockup` Step 4)

How the mockup fakes behaviour so that every control responds, every state is viewable, and the real implementation swaps a small, marked surface.

## Contents

1. [Placement](#1-placement)
2. [Mock layer](#2-mock-layer)
3. [Markers](#3-markers)
4. [Fake behaviour rules](#4-fake-behaviour-rules)
5. [State switch](#5-state-switch)
6. [Never in a mockup](#6-never-in-a-mockup)

---

## 1. Placement

| Target | Code root (`code_root:` in spec) | Layout |
| --- | --- | --- |
| `html` | `devflow/mockups/[slug]/site/` | `index.html` + one `<page>.html` per page (or one file with hash routes when pages < 4), `mock/fixtures.js`, `mock/api.js`, `assets/`; plain HTML/CSS/JS, no build step, opens from disk; placeholder images local or generated SVG |
| `app` | UI app source root (monorepo: resolved app path) | Screens and components where `devflow/context/constitution.md` puts them (real routes, real components); data access through the service/repository interface the real code will use, with the mock implementation in a `mock/` folder next to it and wired at one composition point (provider, DI token, factory). Fixtures in `mock/fixtures.*` |

App target follows the adapter's conventions and `devflow/design/ui-guidelines.md`; only the mock implementations and their wiring are throwaway. Screens are meant to survive into the real feature.

## 2. Mock layer

- One fake function per `fake` action, named and typed as the real operation (`createPet(input): Promise<Pet>`), so the real implementation replaces the body or the provider, not the callers.
- Fixtures typed by `## Domain model`; realistic values (names, dates, amounts in the right locale), enough rows to show pagination and long text, at least one edge row (empty optional field, very long name).
- State in memory, or `localStorage` under one prefix (`mockup:[slug]:`) when the demo must survive reloads; a visible "reset demo data" control in the dev panel.

## 3. Markers

- Comment on the line above each fake handler (and above the composition point that wires the mock layer): `// MOCK(P-03.A2): <what it fakes>` (`<!-- -->` in HTML, `#` in YAML).
- One action may have several markers (handler + fixture used only by it); every marker ID must be a spec action row.
- Fixtures shared by many actions carry the marker of their data-load action.
- `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/mock-ledger.sh" check <spec>` enforces spec ↔ markers; `residual <code_root>` lists what real implementation still has to replace.

## 4. Fake behaviour rules

| Action type | Fake does |
| --- | --- |
| `data load` | Loading state 300–800 ms, then fixtures; respects filters/sort/pagination in memory |
| `form submit` / `mutation` | Client validation (real rules) → disabled submit + spinner 400–900 ms → state updated in memory → success feedback named in spec (toast, redirect, inline) |
| `destructive` | Confirmation dialog with the real copy → remove from memory → undo toast when spec says undo exists |
| `upload` | Accept file, show progress over ~1 s, keep an object URL preview, never send it anywhere |
| `filter` / `toggle` | Real client behaviour over fixtures (often `real` rows) |
| `external` | Opens a stub page or toast `Would open <service>`; never calls the service |
| auth | Fake sign-in accepts any well-formed input, sets a mock session with a persona picker to view role-based pages |

Feedback must be visible within 100 ms of the click (pressed state, spinner) — a fake that feels broken misleads the review.

## 5. State switch

Every loading, empty and error state in the spec must be viewable without editing code:

- `html`: `?state=loading|empty|error` query param read by `mock/api.js`, plus a small floating dev panel (bottom corner, collapsible) listing pages, states, persona, reset.
- `app`: same switch through a dev-only panel or query param, excluded from production builds (env flag); marked `MOCK(<data-load ID>)`.
- Error state shows the real copy from the action details `Errors` line.

## 6. Never in a mockup

- Real network calls, real auth providers, payment SDKs, analytics, emails — even in test mode.
- Secrets, API keys, `.env` values.
- New runtime dependencies without asking (app target); CDN links in `html` only for fonts named in the design direction.
- Business logic beyond what the demo needs: compute shown totals in the fake, describe the real rule in the spec.
