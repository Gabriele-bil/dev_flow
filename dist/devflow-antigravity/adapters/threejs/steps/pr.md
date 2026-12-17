# three.js adapter — PR step

Loaded by `devflow-pr` together with the adapter core (`ADAPTER.md`).

## PR: verification

Before push:

```bash
pnpm lint
pnpm exec tsc -b
pnpm exec vitest run --passWithNoTests
pnpm build
bash "${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/scripts/check-threejs.sh" src
```

### PR body checklist (copy into PR description)

- [ ] Lint and type check passing
- [ ] Tests passing (`test` stamp)
- [ ] Every AC verified in `verification.md` (zero FAIL)
- [ ] Build passing
- [ ] `check-threejs.sh` clean (no removed/deprecated three.js APIs)
- [ ] Renderer decision unchanged, or recorded in `plan.md`
- [ ] Scene screenshot attached for every visual change
- [ ] `renderer.info` within `plan.md` frame budget (calls, triangles, memory)
- [ ] New assets optimised (Meshopt/Draco + KTX2) with source / regenerate command recorded
- [ ] Web Interface Guidelines checked on modified overlay files (no violations at Critical/Required severity)
- [ ] `devflow/context/registry.md` updated if new patterns introduced
