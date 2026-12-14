# Branch Setup (`devflow.implement` Step 3)

Read when not already on the feature branch. Verify git branch against `task.md` `**Branch:**` or `.devflow-state.json` (convention: `<type>/<NNN>_<feature-name>`):

- **Already on feature branch**: verify clean/allowed state and proceed directly to Step 4.
- **On another branch**: switch to feature branch (`git switch <type>/<NNN>_<feature-name>`).
- **Branch does not exist yet**: classify dirty changes (allowed: feature artifacts; blocking: unrelated app/source/config changes). If blocking changes exist, stop and ask user to stash/commit. Otherwise `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" branch <type>/<NNN>_<feature-name>` — creates it from `origin/<base>` (base = repo default branch, not a hardcoded `main`). Use `<type>` matching `task.md` (`feat`, `fix`, `chore`, `perf`, or `doc`) and later `devflow.pr`. Its line says when it fell back to `HEAD` — tell the user.
- **`--fix` re-entry**: verify branch only, never create.
