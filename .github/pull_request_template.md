## Summary

<!-- What does this PR change and why? -->

## Contract & Quality Checklist

- [ ] Changes a contract (state machine, consumer file layout, `hooks.json`, adapter interface, hosts/builder, public `devflow.*` commands, telemetry schema)? → ADR added or updated in `docs/adr/` (`bash templates/devflow/scripts/validate-adrs.sh`)
- [ ] `bash templates/devflow/scripts/validate-skills.sh --strict`
- [ ] `bash templates/devflow/scripts/validate-adapters.sh` (if adapters changed)
- [ ] `bash templates/devflow/scripts/run-evals.sh` (if core skill descriptions/triggers changed)
- [ ] `bash templates/devflow/scripts/run-hook-tests.sh` (if hooks or scripts changed)
- [ ] `bash templates/devflow/scripts/validate-doc-links.sh` (if docs/paths changed)
- [ ] Docs updated in this PR: every `docs/` file whose `covers:` matches a changed path (`bash templates/devflow/scripts/check-doc-impact.sh --base origin/main`), or `Docs-Impact: none` in a commit message
- [ ] `bash templates/devflow/scripts/validate-doc-coverage.sh` + `bash templates/devflow/scripts/docs-inventory.sh --check` (if components were added, removed or renamed)
- [ ] `bash scripts/build-plugin.sh`
