---
summary: [Short one-line summary of this feature architectural decision.]
read_when: [When an agent plans or modifies this feature.]
updated: [YYYY-MM-DD]
owner: devflow
---
> Index: [adr/README.md](README.md)

# ADR-[NNN]: [Short Title of Architectural Decision]

- **Status:** Proposed <!-- Proposed until explicit user confirmation → Accepted; Superseded by ADR-MMM | Deprecated -->
- **Date:** [YYYY-MM-DD]
- **Supersedes:** —
- **Deciders:** [User / Architect / Team]
- **Target:** [Feature name]
- **Scope:** Feature Architecture

## Context

[What architectural decision is needed for this feature, key constraint, and affected module boundaries (2-4 sentences).]

## Considered Options

### Option 1: [Name of Option 1]

- **Description:** [Concrete mechanism, boundary, and data/control flow]
- **Good, because:** [Key benefit linking to constraints]
- **Bad, because:** [Real limitation or operational cost]
- **Risks:** [Failure mode or migration risk]

### Option 2: [Name of Option 2]

- **Description:** [Concrete mechanism, boundary, and data/control flow]
- **Good, because:** [Key benefit linking to constraints]
- **Bad, because:** [Real limitation or operational cost]
- **Risks:** [Failure mode or migration risk]

## Decision Outcome

Chosen option: **[Option N: Name]**, because [concise rationale].

### Consequences

- **Positive:** [Benefit on architecture, maintainability, or delivery]
- **Negative / Trade-offs:** [Accepted downside or complexity to manage]

## Next Steps in DevFlow

- [ ] Run `/devflow.task` referencing `devflow/adr/ADR-[NNN]-[slug].md` (or update `plan.md` / `task.md` `**ADRs:**` on `--supersede`)
