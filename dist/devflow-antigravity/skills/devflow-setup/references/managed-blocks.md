# Managed Block Format & Write Rules (`devflow.setup` Step 7)

All generated sections use paired HTML comment delimiters:

```markdown
<!-- devflow-managed:start:<section-id> -->
...managed content...
<!-- devflow-managed:end:<section-id> -->
```

Use `bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-setup/scripts/managed-blocks.sh"` for every non-`--force` write:
- File missing: creates file with frontmatter (`managed-blocks.sh frontmatter` for files under `devflow/`) + fenced block (`devflow/context/product.md` and `devflow/context/constitution.md` always created if missing).
- File exists, markers present: replaces only the matching `<section-id>` region; user content outside markers preserved byte-for-byte.
- File exists, markers absent + marker-less DevFlow headings present (exit 3): stop, list conflicts, ask user whether to replace or append — never duplicate.
- File exists + `--force`: overwrite full file.
