# Flutter adapter (DevFlow)

**Verified against:** sdk:flutter@3.50, sdk:dart@3.14, pub:flutter_riverpod@3.5, pub:hooks_riverpod@3.5, pub:riverpod_generator@4.0, pub:riverpod_lint@3.2, pub:freezed@4.0, pub:build_runner@2.17, pub:material_ui@1.14 (2026-12-16)

**Language server (Claude Code, optional):** none in the official marketplace yet — `dart analyze` (stamped `analyze`) stays the source of diagnostics

**UI adapter:** yes — requires `templates/UI-GUIDELINES.template.md`; `devflow.setup` writes the design context

Single source of truth for Flutter behavior. Pipeline skills (`devflow-plan`, `devflow-implement`, `devflow-beautify`, `devflow-test`, `devflow-pr`) **must** read `@devflow/config.md`, resolve adapter, then load this core file **plus** the `steps/<step>.md` file for the active step (see **Step files** below). Do not load step files for other steps.

Baseline: **Riverpod 3 codegen + hooks · freezed 4 · slang · skeletonizer · Material 3 via `material_ui` (Flutter 3.50 deprecated the in-SDK `material.dart` / `cupertino.dart`) · Supabase (optional)** (`dev_port: 8080`). APIs that change between minors (Riverpod, freezed, Supabase, Flutter widgets): check current docs with Context7 / Dart MCP before writing them.

## Technology skills (load by feature type)

Feature-level index (`devflow-plan`). Per-file triggers: `steps/implement.md` → skill load decision matrix — single source; keep both in sync.

| When (feature) | Load |
| ------ | ------ |
| New feature: layers, dependency direction, feature file tree | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-architecture/SKILL.md` |
| Entities, `mock()`, DTOs, mappers, failures, repository contracts | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-models/SKILL.md` |
| Providers, notifiers, async state, `.skeleton(mock:)` loading UI, provider tests | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-riverpod/SKILL.md` |
| Supabase datasources, repositories, auth, storage, realtime (Supabase apps only) | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-supabase/SKILL.md` |
| Schema migrations, RLS, SQL (Supabase apps only) | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-supabase-migrations/SKILL.md` |
| Theme tokens, colors, typography, component themes | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-theme/SKILL.md` |
| Constraints, breakpoints, scrollables, spacing | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-layout/SKILL.md` |
| `flutter_form_builder` forms, validation, wizards | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-form/SKILL.md` |

Common skills loaded by matrix rows: `common-state-patterns`, `common-clean-code` (`${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/<name>/SKILL.md`).

## MCP (when available)

- Required baseline for this adapter:
  - `context7`
  - `sequential-thinking` (MCP server: <https://github.com/modelcontextprotocol/servers/tree/main/src/sequentialthinking>)
  - `code-review-graph` (code graph MCP — setup in `${DEVFLOW_PLUGIN_ROOT}/references/mcp-catalog.md`; index-first exploration, blast radius)
  - `dart` (`dart mcp-server`, official, Dart SDK ≥ 3.9 — required on Flutter projects)
- Conditional (only when used in project):
  - `supabase` (`https://mcp.supabase.com/mcp?read_only=true`) — schema, RLS, tables (add ONLY if project uses Supabase as backend/DB; omit otherwise)
  - `sentry` (`https://mcp.sentry.dev/mcp` / `getsentry/sentry-mcp`) — error triage and stack traces (add ONLY if project uses Sentry)
- **Dart MCP** — package APIs, Flutter/Dart signatures (use in plan, implement, beautify).
- **Context7** — third-party docs when Dart MCP is insufficient.
- **Supabase MCP** — schema, RLS, tables when the feature touches the database (active only on Supabase-backed apps).

## Caveman response rules (mandatory)

Apply to narrative text in plans, updates, reviews, PR notes:

- Drop: articles, filler (`just/really/basically/actually/simply`), pleasantries, hedging.
- Keep: technical terms exact, code blocks unchanged.
- Prefer: `fix`, `use`, `build`, `test`. Pattern: `[thing] [action] [reason]. [next step].`

## Step files (load only the active step)

| Step | File | Contains |
| --- | --- | --- |
| setup | `steps/setup.md` | Setup templates + dependencies + project `Makefile` (`templates/Makefile.template`, `scripts/render-makefile.sh`) |
| plan | `steps/plan.md` | Plan extra sections and templates |
| implement | `steps/implement.md` | Skill load decision matrix, commands, checklist, barrel rules |
| beautify | `steps/beautify.md` | Beautify commands, review axes, accessibility checks |
| test | `steps/test.md` | Test layout, commands, coverage threshold, verify |
| pr | `steps/pr.md` | PR verification and body checklist |
