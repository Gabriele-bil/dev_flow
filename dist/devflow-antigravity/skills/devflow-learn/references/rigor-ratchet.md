# Rigor Ratchet Check (`devflow.learn check`)

Runs every entry in `.devflow-instincts.shared.yaml` with a non-empty `check_cmd`:

- If `ratchet_max` is set: extracts numeric count from `check_cmd` stdout; `count > ratchet_max` → `FAIL` (exit 1); `count < ratchet_max` → `PASS` and suggests tightening `ratchet_max` to `count`.
- If `ratchet_max` is omitted: `check_cmd` exit 0 → `PASS`; non-zero → `FAIL` (exit 1).
- Run via `bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-learn/scripts/instincts.sh" check`.
