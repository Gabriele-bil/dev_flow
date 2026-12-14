# Setup config.md write templates

Used by `devflow.setup` Step 1 — overwrite `@devflow/config.md` with one of these, matching the resolved mode.

## Single app

```markdown
# DevFlow Configuration

**Layout version:** 3
**Adapter:** <adapter>  
**Adapter root:** `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/`

Pipeline skills read this file first, then load `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core: technology skills, MCP) plus `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/steps/<step>.md` for the active step's commands, plan sections, and checklists.

## Commands

<!-- Optional for legacy configs; missing key = skip in stack-aware hooks (ADR 0024). Populated from steps/setup.md → Setup: config commands. Optional extra key: `mutation` (thorough feature-scoped mutation testing). -->

| Key | Value |
| --- | --- |
| format | `<format>` |
| lint | `<lint>` |
| analyze | `<analyze>` |
| test | `<test>` |
| debug-pattern | `<debug-pattern>` |
| protected-configs | `<protected-configs>` |
| dev-port | `<dev-port>` |

<!-- Optional P6 sections (missing section/key = plugin default): -->

## Risk policy

| Key | Value |
| --- | --- |
| labels | true |
| automerge | native |

## Sessions

| Key | Value |
| --- | --- |
| handoff | step |
| suggest_clear | heavy |
| slice_break_files | 8 |
| archive | off |

## Parallelism

| Key | Value |
| --- | --- |
| scheduling | availability |
| max_slices | 3 |

## Connectors

<!-- references/connectors.md — auto detects; none = Standalone, never probe -->

| Key | Value |
| --- | --- |
| tracker | auto |
| vcs | auto |
| chat | none |
| monitoring | none |

## Docs

| Doc | Covers (glob) | Kind | Mode |
| --- | --- | --- | --- |
| README.md | `package.json, .env.example, src/cli/**` | readme | sync |
| devflow/context/product.md | `devflow/features/**` | product-status | managed |
| ARCHITECTURE.md | `src/core/**` | architecture | propose |
| devflow/adr/ | `—` | adr | propose |
| CHANGELOG.md | `—` | changelog | sync |
```

## Monorepo

```markdown
# DevFlow Configuration

**Layout version:** 3
**Mode:** monorepo

## Apps

| App | Path | Adapter | Adapter root |
| --- | --- | --- | --- |
| web | `apps/web/` | nextjs | `${DEVFLOW_PLUGIN_ROOT}/adapters/nextjs/` |
| mobile | `apps/mobile/` | flutter | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/` |

Pipeline skills resolve the active app from the current feature's `plan.md`/`task.md` **App:** field, look up its row above for adapter + path, then load `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) plus `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/steps/<step>.md`. All adapter shell commands run with working directory = that app's Path. Resolution algorithm: `${DEVFLOW_PLUGIN_ROOT}/references/adapter-resolution.md`.

## Commands

### web

| Key | Value |
| --- | --- |
| format | — |
| lint | `pnpm lint` |
| analyze | `pnpm exec tsc --noEmit` |
| test | `pnpm test -- --passWithNoTests --watchAll=false` |
| debug-pattern | `console\.log\(:*.ts,*.tsx` |
| protected-configs | `eslint.config.*, .eslintrc*, tsconfig*.json` |
| dev-port | `3000` |

### mobile

| Key | Value |
| --- | --- |
| format | `dart format {files:*.dart}` |
| lint | — |
| analyze | `dart analyze` |
| test | `flutter test` |
| debug-pattern | `print\(:*.dart` |
| protected-configs | `analysis_options.yaml` |
| dev-port | `8080` |

<!-- Optional P6 sections (missing section/key = plugin default): -->

## Risk policy

| Key | Value |
| --- | --- |
| labels | true |
| automerge | native |

## Sessions

| Key | Value |
| --- | --- |
| handoff | step |
| suggest_clear | heavy |
| slice_break_files | 8 |
| archive | off |

## Parallelism

| Key | Value |
| --- | --- |
| scheduling | availability |
| max_slices | 3 |

## Connectors

<!-- references/connectors.md — auto detects; none = Standalone, never probe -->

| Key | Value |
| --- | --- |
| tracker | auto |
| vcs | auto |
| chat | none |
| monitoring | none |

## Docs

| Doc | Covers (glob) | Kind | Mode |
| --- | --- | --- | --- |
| README.md | `package.json, .env.example, apps/*/src/cli/**` | readme | sync |
| devflow/context/product.md | `devflow/features/**` | product-status | managed |
| ARCHITECTURE.md | `packages/**, apps/*/src/core/**` | architecture | propose |
| devflow/adr/ | `—` | adr | propose |
| CHANGELOG.md | `—` | changelog | sync |
```
