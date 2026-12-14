# 0048 — Connectors by category

- **Status:** Accepted
- **Date:** 2026-12-14
- **Area:** foundation
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** DevFlow had no tracker integration (no reference to ClickUp, Linear or Jira in any skill) and `devflow-pr` spoke only `gh`. The `knowledge-work-plugins` marketplace in `anthropics/` writes skills against categories (`~~project tracker`, `~~source control`) mapped to vendors in one `CONNECTORS.md`, with every skill working standalone and doing more when a connector is present.
- **Enforced by:** `templates/devflow/scripts/validate-skills.sh` (a skill that names a `~~category` must carry `**Standalone:**` and `**If ~~<category> connected:**`), `templates/devflow/scripts/test-validate-skills.sh`

## Context

Teams track work in different tools, and a pipeline that hard-codes one vendor either excludes the others or grows a branch per vendor in every skill. Connectors also fail (auth, scopes, outages), and a pipeline step must not stop because a ticket could not be moved.

## Options considered

1. **Categories in skills, vendors in one reference.** Skills write `~~tracker`, `~~vcs`, `~~chat`, `~~monitoring`; `references/connectors.md` maps them to tools and detection rules; `devflow/config.md` `## Connectors` pins or disables them; `references/connector-call-shapes.md` collects the parameter traps found at run time. Limitation: vendor specifics live in prose the model follows, not in scripts.
2. **One script per vendor.** Deterministic, but tracker APIs reach DevFlow through MCP servers the user installs, not through scripts the plugin can ship. Rejected.
3. **GitHub-only.** Simplest, excludes GitLab and every non-GitHub tracker. Rejected.

## Decision

Skills name connector categories, never vendors. A skill using a category states what it does without the connector and what it adds with it; a connector failure is reported and the step continues standalone. `devflow.task` accepts a ticket reference and records `**Ticket:**`; `devflow.pr` links the PR to it and moves it when `~~tracker` is connected.

## Consequences

- New optional consumer config section `## Connectors` (`tracker`, `vcs`, `chat`, `monitoring`: `auto` | a tool | `none`) and optional `task.md` field `**Ticket:**`.
- Adding a vendor is a row in `connectors.md` (detection) and, when needed, rows in `connector-call-shapes.md`; no skill changes.
- `validate-skills.sh` fails a skill that uses a category without both contract lines.
- `~~vcs` for GitLab (`glab`) builds on this decision (P2-2).
