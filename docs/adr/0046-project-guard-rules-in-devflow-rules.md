# 0046 — Project guard rules in devflow/rules/

- **Status:** Accepted
- **Date:** 2026-12-14
- **Area:** hooks
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** the destructive guard and config protection carry only DevFlow's fixed rules; project-specific "never do this" knowledge (a shared database reset, a generated folder) lives in instincts and the playbook, which are prose the model reads and can rationalize past. The `hookify` plugin in `anthropics/claude-plugins-official` shows the pattern: user rules as markdown files with an event, a pattern and warn/block.
- **Enforced by:** `templates/devflow/hooks/tests/test-pre-bash-destructive-guard.sh` (T8: block, warn, disabled, warn + built-in block in one JSON); `templates/devflow/hooks/tests/test-pre-config-protect.sh` (T6: edit rule on a path)

## Context

CONTRIBUTING ("Choosing a Mechanism") says a rule that must hold every time is a hook, not skill prose. Projects have such rules too, but the only way to add one was editing the plugin's hooks. `devflow.learn` already promotes repeated lessons to instincts and playbook entries; nothing turned a lesson into a guard.

## Options considered

1. **One markdown file per rule in `devflow/rules/`, read by the existing Bash and Edit guards through `hooks/lib/rules.sh`.** Frontmatter `event` (`bash` | `edit`), `pattern` (ERE), `action` (`warn` | `block`), optional `enabled`; the body is the message. Plain `awk`/`grep`, no new dependency, no new hook registration. Limitation: patterns match the command text or the path only, not file content.
2. **A `## Rules` table in `devflow/config.md`.** One file to read, but long messages do not fit a table cell and every edit touches the main config. Rejected.
3. **A new dedicated hook per event.** Duplicates payload parsing and doubles the processes per call for a feature most projects never use. Rejected.

## Decision

Projects may add guard rules as `devflow/rules/<slug>.md`. `pre-bash-destructive-guard.sh` evaluates `event: bash` rules against the command and `pre-config-protect.sh` evaluates `event: edit` rules against the workspace-relative path, both before their built-in rules. A `block` rule denies; `warn` rules are collected and emitted once (inside a later deny, or as context). `devflow.learn rule` drafts a rule from a learning and writes it only after the user confirms.

## Consequences

- New optional consumer path `devflow/rules/` (`references/project-layout.md`); like every hook behavior it applies only inside DevFlow projects (ADR 0043).
- Rule authors get a deny message that names the rule file, so the model can explain the block.
- An invalid regex never blocks: `grep -E` fails and the rule is skipped.
- Accepted trade-off: no content matching and no `stop`/`prompt` events; those stay with instincts and the playbook.
