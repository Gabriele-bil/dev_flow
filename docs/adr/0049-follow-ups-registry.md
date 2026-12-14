# 0049 — Versioned follow-ups registry

- **Status:** Accepted
- **Date:** 2026-12-14
- **Area:** state
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** deferred work had no home: plan scope cuts lived in the chat, ship's Optional and Suspected findings (ADR 0044) in a report nobody re-reads, documented exceptions in a PR description. The `launch-your-agent` skill in `anthropics/` keeps a `NEXT-DIRECTIONS.md` written the moment something is deferred (what, why, how, why deferred).
- **Enforced by:** `templates/devflow/scripts/test-follow-ups.sh` (`follow-ups.sh` add / list / promote / close / lint)

## Context

A pipeline that defers work in several steps loses it unless one file collects it. The file has to be machine-readable (the board lists it, `devflow.task` starts a feature from it) and stable under concurrent writers, so the skills must not edit it by hand.

## Options considered

1. **`devflow/follow-ups.md` written only through `scripts/follow-ups.sh`.** Markdown entries `## FU-NNN — title` with Status, From, What, Why, Deferred because (`impossible` | `missing-dependency` | `out-of-scope`), Added; `add` skips an open duplicate title; `promote` and `close` change the status, entries are never deleted. Limitation: no sync with an external tracker yet.
2. **Tracker tickets only (ADR 0048 `~~tracker`).** Loses everything in projects without a tracker, and every deferral would need network and auth. Rejected as the primary store; a later sync can mirror entries.
3. **A section in `plan.md`.** Dies with the feature and is invisible across features. Rejected.

## Decision

Plan (scope left out), ship (Suspected and Optional worth keeping), pr (documented exceptions) and manual use add entries through `follow-ups.sh`. `devflow.task FU-NNN` starts a feature from an entry and promotes it; `devflow.board` lists the open ones.

## Consequences

- New optional consumer file `devflow/follow-ups.md` (`references/project-layout.md`), committed with the feature.
- Nothing deferred lives only in a chat or a PR body.
- Entries keep their history: promoted and closed entries stay with the feature or reason that ended them.
