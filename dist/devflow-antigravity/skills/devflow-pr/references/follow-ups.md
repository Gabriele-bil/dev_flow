# Follow-ups from devflow.pr (ADR 0049)

Step 6, before announcing: every Required finding the ship gate accepted as a documented exception (`plan.md` `## Decision flags`) and every PR-body "not in this PR" item becomes an entry, so it outlives the PR description:

```bash
bash "${DEVFLOW_PLUGIN_ROOT}/scripts/follow-ups.sh" add --from pr --feature [NNN]_[feature-name] \
  --title "<short>" --what "<the change still to make>" --why "<who is affected and how>" \
  --deferred <out-of-scope|missing-dependency|impossible> --detail "<one line>"
```

A title already open is not added twice. Commit `devflow/follow-ups.md` with the status files (Step 6 commit).
