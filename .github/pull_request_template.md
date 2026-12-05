## Summary

<!-- What does this PR change and why? -->

## Contract & Quality Checklist

- [ ] Changes a contract (state machine, consumer file layout, `hooks.json`, adapter interface, hosts/builder, public `devflow.*` commands, telemetry schema)? → ADR added or updated in `docs/adr/` (`bash templates/devflow/scripts/validate-adrs.sh`)
- [ ] `bash templates/devflow/scripts/validate-skills.sh --strict`
- [ ] `bash templates/devflow/scripts/validate-adapters.sh` (if adapters changed)
- [ ] `bash templates/devflow/scripts/run-evals.sh` (if core skill descriptions/triggers changed)
- [ ] `bash templates/devflow/scripts/run-hook-tests.sh` (if hooks or scripts changed)
- [ ] `bash templates/devflow/scripts/validate-doc-links.sh` (if docs/paths changed)
- [ ] `bash scripts/build-plugin.sh`
