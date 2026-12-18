# Behaviour Spec (`devflow.mockup` Steps 2–3)

How to derive pages and, for every page, the information, states and actions — each action with what the mockup fakes and what the real code must do. Output: `devflow/mockups/[slug]/spec.md` (`assets/spec-template.md`). The spec is the hand-off to real implementation: anything not written here gets re-invented later.

## Contents

1. [IDs](#1-ids)
2. [Page list](#2-page-list)
3. [Information & states](#3-information--states)
4. [Actions](#4-actions)
5. [Action details — real logic](#5-action-details--real-logic)
6. [Domain model & contracts](#6-domain-model--contracts)
7. [Confidence: confirmed, assumed, open](#7-confidence-confirmed-assumed-open)

---

## 1. IDs

- Page: `P-NN` — same ID and route as `devflow/design/pages.md` when that file lists the page; new pages take the next free number there and are listed in spec `## pages.md delta` (never edit `pages.md` from the mockup).
- Action: `P-NN.AN`, numbered per page in reading order (`P-03.A1`, `P-03.A2`). Data loads are actions too.
- IDs are stable: extending a spec appends, never renumbers. A removed action keeps its row with `Mock` = `real` and `Type` = `removed` only if code ever carried its marker; otherwise delete the row.

## 2. Page list

Derive candidates, never ask from a blank sheet:

- Per persona × feature: list/browse, detail, create/edit form, confirmation/result.
- System pages the brief implies: sign-in / sign-up / reset (auth), onboarding, home/dashboard, profile/settings, not-found, generic error.
- Marketing site: home, about, services/pricing, contact (craft pass 7); one page per distinct screen; tabs of one screen stay one page.

Per page record: route, personas, access (`public` or persona/role), **goal** (one sentence: what the visitor leaves having done), **headline**, **blocks in order**, **primary action** (exactly one), **secondary action** (quiet, optional), **link back** to the main flow.

## 3. Information & states

| Block | Write |
| --- | --- |
| **Sections** | Name + fields shown (`name (type)`), each mapped to `Entity.field` from `## Domain model` |
| **Lists** | Default sort, page size, what one row shows, row click target |
| **Metrics/KPIs** | Formula in words (`active pets = pets where archived = false`) — a formula is logic |
| **States** | `loading` (skeleton / spinner / disabled submit), `empty` (copy + CTA), `error` (message + retry), `success` (toast / redirect / inline) — each with *how to view it in the mockup* and *what triggers it for real* |

## 4. Actions

One table row per interactive element or automatic behaviour: CTA, link, form submit, inline edit, filter/search/sort, pagination, toggle, upload, delete, bulk action, data load on enter, polling/refresh, keyboard shortcut.

| Column | Values |
| --- | --- |
| `Type` | `navigation` · `form submit` · `mutation` · `data load` · `filter` · `toggle` · `upload` · `destructive` · `external` |
| `Mock` | `fake` — handler simulated in the mock layer, needs a `MOCK(P-NN.AN)` marker and `### P-NN.AN` details · `real` — works as in production already (navigation between mock pages, pure client-side UI state, client validation implemented with the real rules) |
| `Mock behaviour` | What the mockup does: delay, fixture used, state change, toast, next page |
| `Real logic` | One-line summary; full logic in the details block |

Rules: every navigation target is a page ID in the spec; every permission names a persona; client validation uses the real rules (so it can be `real`), server validation stays `fake`.

## 5. Action details — real logic

One `### P-NN.AN — <action>` block per `fake` row. Fill every line; `—` only when truly not applicable.

| Line | Content |
| --- | --- |
| **Trigger** | Element + event (click, submit, enter page, every 30 s) |
| **Input & validation** | Fields, types, required, rules, client vs server |
| **Logic** | Numbered steps the real code performs, including business rules and calculations |
| **Data contract** | Proposed operation (`POST /pets`, RPC name, query) — request shape, response shape, status codes; mark `proposed` |
| **State changes** | What changes in client state, cache, URL, other pages (`P-02 list shows new row`) |
| **Side effects** | Emails, notifications, audit log, analytics events, webhooks, file storage |
| **Errors** | Each cause → user-visible feedback (`409 duplicate name → inline "Name taken"`) |
| **Permissions** | Who may do it; what others see (hidden / disabled / 403 page) |
| **Edge cases** | Empty input, concurrency (double submit, stale data), limits, offline, slow network |
| **Acceptance** | 1–3 `GIVEN / WHEN / THEN` lines `devflow.task` can lift into ACs |
| **Mock** | Fake handler location (`file:symbol`) and how its fake differs from the real logic |

## 6. Domain model & contracts

- `## Domain model`: every entity the fixtures contain — fields, types, required, constraints, relations, enum values. Fixtures must match it exactly (fake data, real shape).
- `## Contracts`: consolidated list of the data contracts from §5, de-duplicated; same operation used by two pages appears once with both action IDs.
- `## Cross-page logic`: session/auth, global navigation, notifications, shared state, i18n, feature flags.

## 7. Confidence: confirmed, assumed, open

- **confirmed** — user said it, or it is in `PRODUCT.md`, `pages.md`, `product.md`, the brief.
- **assumed** — inferred, cheap to reverse; suffix the line with `(assumed)`. Count them in the handoff.
- **open** — changes behaviour, money, data, permissions or legal exposure and nothing confirms it → `## Open questions` (`Q-N · P-NN.AN · question · options`). The mockup still shows one variant, labelled in the spec.
