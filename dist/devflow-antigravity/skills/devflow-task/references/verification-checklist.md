# Verification Checklist (`devflow.task` Step 8)

Run before writing `task.md` alongside `bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-task/scripts/check-task.md.sh"`:

- [ ] **Goal & Value**: concrete user pain point + falsifiable objective; zero empty boosters (`robust`, `seamless`, `comprehensive`, `intuitive`) without observable mechanism/threshold.
- [ ] **Bug reproduction (`fix/` only)**: `## Reproduction` present with steps, observed, expected, reproduced status (smallest existing runner first, zero tracked writes).
- [ ] **Source fidelity**: zero invented metrics, personas, or domain rules; each Use Case / AC tagged with origin (`(Idea)`, `(Ticket)`, `(Clarification)`, `(Default)`) and every `(Default)` isolated in `## Assumptions & Risks`.
- [ ] **User Story**: strictly Connextra (`As a ... I want to ... So that ...`), real human/external actor (never technical role), clean intent (no compound and/or), measurable benefit (no tautology).
- [ ] **INVEST**: Independent, Negotiable, Valuable, Estimable, Small (2–5 scenarios; more → split vertically), Testable.
- [ ] **Use Cases**: ≥1 Happy Path (`UC-1`) + 1–2 Alternative/Edge/Error cases (`UC-2`, `UC-3`); Read/View flows isolated from Action/Mutation flows.
- [ ] **Acceptance Criteria**: strict BDD Gherkin (`GIVEN ... WHEN ... THEN ...`), exactly one `When` per scenario, mapped directly (`AC-1 (UC-1)`), observable binary pass/fail.
- [ ] **Async states**: loading indicators, disabled controls (anti-double-submit), error recovery, empty states explicitly specified.
- [ ] **Alien test & No Ghost UI**: complete usable increment; zero placeholder buttons or unhandled elements.
- [ ] **Product-only**: zero technical details (no class names, file paths, DB schemas, internal APIs).
- [ ] **`NNN` prefix + branch**: matches `.devflow-state.json` `next_feature_number`; branch `[type]/[NNN]_[name]` set without asking user.
- [ ] **Scope & Risks & ADRs**: honest In/Out of scope; structured `## Assumptions & Risks`; referenced ADRs respected; no unresolved `[NEEDS CLARIFICATION]`; `**App:**` present iff monorepo; English language.
