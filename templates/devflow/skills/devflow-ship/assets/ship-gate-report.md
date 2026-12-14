# Ship Gate Report Template (`devflow.ship` Step 3)

```markdown
## Ship Gate Report: [feature-name]

### Verdict: APPROVE | REQUEST CHANGES

### Critical Blockers
- [agent] `[file:line]` — [description + fix] · `Rework: [implement | plan | spec]` [· proven: `<test path>`]

### Required
- [agent] `[file:line]` — [description + fix] · `Rework: [implement | plan | spec]`

### Nit / Optional / FYI
- [agent] `[file:line]` — [description]

### Reviewer Disagreements
(omit when none)

### Open Decision Flags
(from plan.md ## Decision flags — omit when none; tag flags touching module boundaries, contracts, or dependencies with `[adr-candidate]`)
- F[N] — [decision]; alternatives: [...]; files: [...] `[adr-candidate (when boundary/contract/dependency)]`

### Suspected (not proven)
(omit when none — Step 3c: confirmed correctness findings whose test did not fail on its assertion; never block run mode)
- [agent] `[file:line]` — [finding] — test outcome: [passes | compile/import/fixture error | no public entry point]

### Discarded by validator
(omit when none — Step 3b)
- [agent] `[file:line]` — [finding] — discarded: [evidence]

---
Profile: [quick | standard | thorough] · Reviewed by: [agents dispatched]
```
