# Remediation Plan (`devflow.doctor` Step 4)

When `scripts/doctor.sh` reports warnings or failures:

| Issue | Remediation |
| --- | --- |
| Missing CLI (`jq`, `yq`, `gh`) | Print exact install command (`brew install jq` / `yq` / `gh`) |
| Missing or degraded MCP server | Output ready-to-copy client config snippet (Antigravity `mcp_config.json` or Claude Code `.mcp.json`); suggest `/devflow-setup --mcp` |
| Corrupt `.devflow-state.json` or missing `.gitignore` entry | Run `bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-doctor/scripts/doctor.sh" --fix` or `devflow.resume` |
| Obsolete layout version or legacy v2 docs (`CLAUDE.md`, `constitution.md` <!-- legacy-ok -->) | Run `/devflow-setup` to upgrade atomically to layout v3 |
| Missing or stale `devflow/**/README.md` index | Run `doctor.sh --fix` or `docs-index.sh` to regenerate indexes |
| Context file over token budget (`--context`) | Propose reversible trims (move reference detail out of `AGENTS.md`/`devflow/context/registry.md` into `devflow/docs/`) |
