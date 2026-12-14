# Layout v2 → v3 Atomic Migration (`devflow.setup` Step 0)

Run only when `devflow.setup` detects an unmigrated v2 layout (`constitution.md`, `REGISTRY.md`, `docs/product.md`, `docs/adr/`, `CLAUDE.md`, `GEMINI.md`, `.devflow/config.md`) or `devflow/config.md` lacks `**Layout version:** 3`. **Never run in run mode** (`.devflow-run.json` present → hard stop).

## 0. Detection (Step 0, D5, D6, D10)

1. `.devflow-run.json` present AND (legacy files exist — `constitution.md`, `REGISTRY.md`, `docs/product.md`, `docs/adr/`, `CLAUDE.md`, `GEMINI.md`, `.devflow/config.md` — OR `devflow/config.md` lacks `**Layout version:** 3`) → **hard stop** (migration requires user confirmation; never run in run mode).
2. `devflow/config.md` lacks `**Layout version:** 3` (or `< 3`) OR any legacy file above exists → **Migration mode**: run §1–§3 below (`git mv` + link rewriting + `CLAUDE.md`/`GEMINI.md` merge/`git rm` + user docs → `devflow/docs/` + `managed-blocks.sh frontmatter`), then continue setup Steps 1–7d, skipping questions already answered by migrated files and asking all new/missing questions.

## 1. Confirmation & Plan Preview (D5, D10)

1. Prompt once (`ask_question`): `"Detected DevFlow v2 layout (or unversioned config). Upgrade to layout v3 now? (Skills do not support legacy paths.)"`
   - Declined → **STOP** immediately: `"Obsolete DevFlow layout — pipeline skills remain disabled until /devflow-setup migrates."`
2. Present the complete migration plan before writing:
   - File moves (`git mv` mapping below)
   - Files to remove (`CLAUDE.md`, `GEMINI.md`, `docs/design.md` after content review)
   - User Markdown docs under `docs/**` or root (outside `AGENTS.md`, `README.md`, `CHANGELOG.md`, `LICENSE`, `CONTRIBUTING.md`, `DESIGN.md`, `PRODUCT.md`, `ARCHITECTURE.md`) → `devflow/docs/...`
   - Read each user doc and propose `summary` + `read_when` frontmatter fields; user confirms or adjusts (batch confirmation allowed, D10)

## 2. File Moves (`git mv` preserves history)

Use `git mv` inside a git repo (`mv` outside git). Create target parent directories first.

| Legacy source | v3 destination |
| --- | --- |
| `constitution.md` | `devflow/context/constitution.md` |
| `REGISTRY.md` | `devflow/context/registry.md` |
| `docs/product.md` | `devflow/context/product.md` |
| `docs/adr/*` | `devflow/adr/*` |
| `.devflow/config.md` | `devflow/config.md` |
| `docs/<other>.md` (recursive) | `devflow/docs/<other>.md` |
| `SECURITY.md` (root) | `.github/SECURITY.md` (if GitHub security tab used) or `devflow/docs/SECURITY.md` |
| Extra root `*.md` outside D1 allowlist | `devflow/docs/<name>.md` |

- **`CLAUDE.md` / `GEMINI.md`:** diff against `AGENTS.md`. Non-duplicate project rules → propose appending to `AGENTS.md` (short/always-needed) or moving to `devflow/docs/` (reference); after user confirmation, `git rm CLAUDE.md` / `git rm GEMINI.md`. Never touch `CLAUDE.local.md`.
- **`docs/design.md`:** if present, extract any unique tokens for `DESIGN.md` (Step 7d) or `devflow/docs/`, then `git rm` (legacy path removed).

## 3. Link Rewriting, Frontmatter & Indexes

1. **Rewrite relative links:** update Markdown links inside moved files, root `README.md`, and `**ADRs:** docs/adr/...` headers in `devflow/features/*/task.md` & `plan.md` → `devflow/adr/...`.
2. **Apply frontmatter + backlink (D8):** for every `.md` under `devflow/` (excluding `config.md`, `**/README.md`, `features/**`, `board/**`), run:
   ```bash
   bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-setup/scripts/managed-blocks.sh" frontmatter "<file>" "<summary>" "<read_when>" "<YYYY-MM-DD>" "<owner>" --backlink "<dir>/README.md"
   ```
3. **Continue setup Steps 1–7d:** skip questionnaire fields already satisfied by migrated files; always ask any missing v3 questions; write `**Layout version:** 3` in `devflow/config.md`.
4. **Generate & verify indexes (D9, D11):**
   ```bash
   bash "${DEVFLOW_PLUGIN_ROOT}/scripts/docs-index.sh"
   bash "${DEVFLOW_PLUGIN_ROOT}/scripts/docs-index.sh" --check
   ```
   Ensure `.gitignore` does not exclude `devflow/`, `ARCHITECTURE.md`, `DESIGN.md`, `PRODUCT.md`, or `.impeccable/design.json` via `ensure-gitignore.sh`.
