# UI Page Inventory (`devflow.init` Phase A2)

Used by `devflow.init` Step 1 when at least one app uses an adapter whose `ADAPTER.md` declares `**UI adapter:** yes` (Flutter, Angular, Next.js). Turns the Phase A feature inventory into a confirmed list of pages/screens, each with the information it shows and the actions it offers. Output: `devflow/design/pages.md` (`assets/pages-template.md`), the source for UI `UC-*` / `AC-*` in Step 4.

## Contents

1. [When it runs](#1-when-it-runs)
2. [Round 1 — page list](#2-round-1--page-list)
3. [Round 2 — information & actions per page](#3-round-2--information--actions-per-page)
4. [Persistence & artifact](#4-persistence--artifact)
5. [Feeding the roadmap](#5-feeding-the-roadmap)

---

## 1. When it runs

- After Phase A (product context), as soon as a UI adapter is known: right after Phase A when the brief already fixes the stack (adaptive skipping), else right after QB.2. Always before Phase B2 — AR.4 (routing) reads the confirmed page list.
- No UI adapter in any app (NestJS-only) → skip; no `pages.md`.
- Monorepo: one inventory, every page tagged with its UI app; ask per app in that order.

## 2. Round 1 — page list

1. **Derive candidates**, never ask from a blank sheet. Per QA.3 feature × QA.2 persona: list/browse, detail, create/edit form, confirmation/result. Add system pages the brief implies: sign-in / sign-up / password reset (when auth), onboarding, home/dashboard, profile/settings, not-found/error. Merge duplicates; one page per distinct screen, tabs of one screen stay one page.
2. **Show a compact table** — `ID` (`P-01..`), page, route/path (`/pets/:id`; Flutter: route name), app, personas, features.
3. **Ask** via `AskUserQuestion` / `ask_question`: `(Recommended) Confirm list` · `Add missing pages` · `Remove / merge pages` · `Rename / re-route pages` (free text via Other). Apply edits, show the table again, repeat until confirmed. Never drop a page the user added.

## 3. Round 2 — information & actions per page

For each confirmed page, present a **pre-filled proposal** inferred from feature, personas, QA.4 async profile and neighbouring pages, then ask to confirm or amend.

| Block | Pre-fill with |
| --- | --- |
| **Information** | Sections; data fields per section (name + type hint); lists (sort default, page size); metrics/KPIs; empty state copy; loading treatment (skeleton per QA.4); error state + retry |
| **Actions** | CTAs; forms (fields, required, validation rule); navigations (`→ P-NN`); filters / search / sort; mutations (create/update/delete, optimistic or not per QA.4); destructive confirmations; permission per action (persona/role, or `public`) |

- Batch up to 4 pages per call — one question per page: `(Recommended) Confirm as proposed` · `Edit information` · `Edit actions` · `Fill later (keep proposal, mark draft)`.
- Edit chosen → one follow-up with the proposal as editable list; re-show only that page.
- Every navigation target must be a confirmed page ID; a new target → add it to the list (Round 1 rules) before continuing.
- Every permission names a Phase A persona; unknown role → ask, never invent.

## 4. Persistence & artifact

- After each batch: write `pages:` into `.devflow-init-answers.tmp` (`id`, `name`, `route`, `app`, `personas`, `features`, `information`, `actions`, `status: confirmed|draft`). Resume skips confirmed pages.
- Step 3 (design context, UI apps only) writes `devflow/design/pages.md` from `assets/pages-template.md` (frontmatter `owner: devflow`, backlink `design/README.md`), pages ordered by ID. `Tasks` column filled in Step 4.
- `DESIGN.md` / `ui-guidelines.md` stay visual rules; `pages.md` is the screen contract — no duplication.

## 5. Feeding the roadmap

Step 4 (`references/roadmap-generation.md` §6):

- Every page has ≥ 1 task; every UI task cites the page IDs it builds in its use cases (`UC-1 (P-03 Pet list) — …`).
- Information blocks → **Read** UCs; each action that mutates or submits → **Write** UC; navigations → AC `THEN` clauses.
- States → ACs: loading (skeleton/disabled submit), empty, error + retry — one AC each when the page fetches data.
- Permissions → negative AC (`GIVEN a <persona without role> WHEN … THEN access is denied / action hidden`).
- `draft` pages → task `## Assumptions & Risks` line: `Page P-NN details unconfirmed — validate in devflow.task review`.
- `project-blueprint.md` → `## Page Coverage` table (`Page | App | Tasks`). Verify before writing any `task.md`: no page without a task, no UI task without a page.
