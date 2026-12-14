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

## Step 7 write details

```bash
bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-setup/scripts/managed-blocks.sh" frontmatter "devflow/context/constitution.md" "<summary>" "<read_when>" "<YYYY-MM-DD>" "devflow" --backlink "context/README.md"
bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-setup/scripts/managed-blocks.sh" replace "<file>" "<section-id>" "<rendered-content-file>" --conflict-headings "<headings>"
```

- `devflow/context/*.md`: run `frontmatter` (with `--backlink context/README.md`) then `replace`.
- Exit 3 (marker-less DevFlow-looking headings present): stop, list conflicts, ask user whether to replace with managed blocks (`--append` after confirmation) or abort — never duplicate sections (plugin `CONTRIBUTING.md` → **Managed-Section Discipline**).
- `--force`: overwrite full file, preserving frontmatter + backlink for `devflow/context/*.md`.
- `devflow/playbook.md` (ADR 0036): create from `${DEVFLOW_PLUGIN_ROOT}/assets/PLAYBOOK.template.md` if missing; if present, update only `<!-- devflow-managed:start:playbook-intro -->` (never overwrite `## Entries`, even on `--force`).
