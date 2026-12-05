# Run Mode Consolidated Report Templates

Shared by `devflow.auto` and `devflow.run`.

## `devflow.run` start banner & exit report

```text
🤖 devflow.run: [from] → ... → [until]   (feature [NNN]_[feature-name])

Unattended: write plan-scoped code, adapter commands, status/checkpoints/decision flags.
Never unattended: commit, push, PR, config edits, opinable refactors.
Ambiguity → defensible default + flag in plan.md ## Decision flags (the developer reviews them before the PR).

Proceed? (yes / no)
```

```text
🤖 devflow.run [complete | paused for human decision | stopped]: [from] → [last step executed]

Steps:         implement [✅/⏭/❌/⏸] · beautify [✅/⏭/❌/⏸] · test [✅/⏭/❌/⏸] [· ship [✅/❌/⏸]]
[report lines, as printed]
Pending:       [N] beautify proposals not applied (listed as flags)
[Decision needed at [step]: [Action required], when RESULT is human]
[Stopped at [step]: [failed check | stuck-report | handoff written | missing RESULT], when stopped/failed]
```

## `devflow.auto` exit report

```text
🤖 devflow.auto [complete: idea → PR opened | paused for human decision at <step>: <Action required> | stopped at <step>: <major discrepancy>]

Branch:        [type]/[NNN]_[feature-name]   PR: [URL, when opened]
Steps:         task · plan · implement · [beautify] · test · ship · pr  [✅/⏭/❌/⏸ each]
[report lines, as printed]
[Decision needed: <Action required> — continue with interactive command or devflow.resume, when paused for human]
[Blocker + action required, when stopped — continue with devflow.resume or interactive commands]
```
