# Directory policy self-scan

`prompt.md` and `schema.json` are copied verbatim from Anthropic's official plugin marketplace, `anthropics/claude-plugins-official`, path `.github/policy/`, commit `c976f697a0dd0ea98e9836908c6954f490674239` (2026-12-14). They are licensed under the Apache License 2.0; copyright Anthropic, PBC. No changes were made to either file.

`scripts/policy-scan.sh` runs them against the built plugin (`dist/devflow`) with `claude -p`, so a change that would fail the directory review (ungated hooks, undisclosed network calls, a description that hides behavior) shows up before a submission. The verdict is advisory: the marketplace runs its own scan on its own policy version.

To refresh: copy both files again from the upstream repository, update the commit above, and run `bash scripts/test-policy-scan.sh`.
