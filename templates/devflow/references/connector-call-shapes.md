# Connector Call Shapes

Parameters that are easy to get wrong, per tool. Read the row before the first call to a connector; when a call fails because of its **shape** (wrong name, type, ID format, missing pagination) and the fix is not here, add one row — tool, what failed, the right shape. Facts only, no prose.

| Tool | Trap | Right shape |
| --- | --- | --- |
| `gh pr create` | body with backticks or `$` breaks shell quoting | `--body-file <file>` (write the body to a temp file) |
| `gh pr merge` | merging directly bypasses branch protection (ADR 0037) | `--auto --squash` only; never without `--auto` |
| `gh pr edit --add-label` | label must already exist in the repo | create once with `gh label create <name> --color <hex> --force` — DevFlow risk labels: `risk:low` `0E8A16`, `risk:normal` `FBCA04`, `risk:high` `D93F0B`, `automerge-candidate` `1D76DB` |
| `gh api` (review comments) | line comments need the head commit and a line inside the diff | `-f commit_id=<head sha> -f path=<file> -F line=<n> -f side=RIGHT` |
| `gh issue view` | `--json` field list is required for machine-readable output | `gh issue view <n> --json title,body,labels,url` |
| `glab mr create` | description flag is `--description`, not `--body` | `glab mr create --title … --description "$(cat file)" --target-branch <base>` |
| `glab mr merge` | auto-merge flag name | `glab mr merge <id> --auto-merge --squash` |
| `glab mr update` | labels are a comma-separated string | `--label "risk:low,automerge-candidate"` |
| ClickUp MCP | task IDs are strings; custom IDs (`ABC-12`) need the custom-ID flag | pass the ID as string; custom IDs per the tool's custom-task-ID parameter |
| Linear MCP | issue identifier (`ENG-12`) vs UUID | lookups take the identifier; updates may need the UUID returned by the lookup |
| Jira (Atlassian MCP) | status changes go through transitions, not a status field | list transitions for the issue, then apply the transition ID |
