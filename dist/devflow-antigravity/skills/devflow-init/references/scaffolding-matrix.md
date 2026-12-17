# Evergreen Technology Scaffolding Matrix (`devflow.init`)

Used by `devflow.init` Step 2 — authoritative rules for scaffolding live, always-up-to-date project workspaces across **Nx**, **Angular**, **Next.js**, **Flutter**, **NestJS**, and **three.js** (Vite).

## Contents
1. [Always Up-to-Date Guarantee](#1-the-always-up-to-date-guarantee-mandatory)
2. [Workspace & Git Initialization](#2-workspace--git-initialization-all-modes)
3. [Stack CLI Scaffolding Matrix](#3-stack-cli-scaffolding-matrix-latest-non-interactive)
4. [Architectural Layers & Barrels](#4-architectural-layers--barrels)
5. [Adapter Setup Dependencies & Verification](#5-adapter-setup-dependencies--verification)

---

## 1. The "Always Up-to-Date" Guarantee (Mandatory)

1. **Zero hardcoded package versions:** Never write static `package.json` or `pubspec.yaml` templates with pinned historical versions. AI training weights go stale; live registries and official `@latest` CLIs are the source of truth.
2. **Pre-scaffold live lookup:** Before executing CLI generators or writing configuration files, verify current latest stable versions and configuration formats:
   - **MCP first:** Query `context7` MCP (and active stack MCP: `angular-cli`, `next-devtools`, `dart`) for current framework setup conventions.
   - **Registry lookup via Bash:**
     - Node/TS stacks: `npm view <pkg> version` (e.g. `npm view nx version`, `npm view @angular/cli version`, `npm view next version`, `npm view @nestjs/cli version`, `npm view create-vite version`, `npm view three version`).
     - Flutter/Dart: `flutter --version` and `flutter pub outdated` after project creation.
3. **Hook compatibility (`pre-config-protect.sh`):**
   - DevFlow's `pre-config-protect.sh` hook blocks `Write`, `Edit`, and `MultiEdit` tool calls on `analysis_options.yaml`, `eslint.config.*`, `.eslintrc*`, `tsconfig*.json`, `.editorconfig`, `biome.json`, and `.prettierrc*`.
   - **Rule:** Always generate linter, formatter, and TypeScript configuration files via official CLI scaffolding commands in `Bash` (or shell redirection inside the bootstrap script when configuring a brand-new workspace), never via `Write`/`Edit` tool calls on protected filenames.

---

## 2. Workspace & Git Initialization (All Modes)

Run from the resolved project root (`<project-slug>/` or `.`). **Nx exception:** `create-nx-workspace` creates the project root itself, so run §3.A step 2 first from the parent directory, then run this section inside `<project-slug>/` (never create `<project-slug>/` beforehand — that nests a second folder):

```bash
mkdir -p devflow/features devflow/plans devflow/adr devflow/context
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || git init -b main
```

Ensure `.gitignore` includes stack-standard ignores plus DevFlow runtime state ignores:

```gitignore
# devflow runtime state
.devflow-state.json
.devflow-run.json
.devflow-verify.json
.devflow-verify/
.devflow-review-packet.md
.devflow-fanout-state.json
.devflow-worktrees.json
.devflow-learnings.jsonl*
.devflow-instincts.yaml
!.devflow-instincts.shared.yaml
.devflow-observe.jsonl*
.devflow-observe-state.json
.devflow-test-summary.json
# devflow local telemetry (usage, durations, tokens, context) — never versioned
.devflow-metrics/
.devflow-fetch-cache/
.devflow-init-answers.tmp
*.tmp
```

---

## 3. Stack CLI Scaffolding Matrix (`@latest` Non-Interactive)

### A. Nx Monorepo Workspace (`nx`)

Use when user selects **Nx Monorepo** in Phase B (`QB.1`).

1. **Check latest Nx version:** `npm view create-nx-workspace version`
2. **Scaffold workspace root** (from the **parent** directory, before §2 — the generator creates `<project-slug>/`; current-directory mode: run from `..` with `<project-slug>` = the current, still-empty folder name):
   ```bash
   npx --yes create-nx-workspace@latest <project-slug> \
     --preset=apps \
     --pm=pnpm \
     --nxCloud=skip \
     --skipGit=true \
     --skipGitHubPush=true \
     --interactive=false
   ```
   `--skipGit`: the first commit is `devflow.init`'s own (`references/commit-plan.md`), never Nx's `Initial commit`; `--skipGitHubPush`: nothing is pushed.
3. **Add Nx plugins & generate apps per declared `## Apps` entry:**
   - **Next.js app in Nx (`apps/<app-name>`):**
     ```bash
     pnpm add -D -w @nx/next@latest
     npx nx g @nx/next:application "apps/<app-name>" \
       --appDir=true --style=css --unitTestRunner=jest --e2eTestRunner=playwright --no-interactive
     ```
     (`--style` accepts `css|scss|none` — Tailwind comes from the adapter setup dependencies.)
   - **Angular app in Nx (`apps/<app-name>`):**
     ```bash
     pnpm add -D -w @nx/angular@latest
     npx nx g @nx/angular:application "apps/<app-name>" \
       --standalone=true --routing=true --style=css --unitTestRunner=vitest-angular --e2eTestRunner=playwright --no-interactive
     ```
   - **NestJS app in Nx (`apps/<app-name>`):**
     ```bash
     pnpm add -D -w @nx/nest@latest
     npx nx g @nx/nest:application "apps/<app-name>" \
       --unitTestRunner=jest --no-interactive
     ```
   - **Flutter app inside Nx monorepo (`apps/<app-name>`):**
     ```bash
     mkdir -p apps
     flutter create --org com.example --project-name "<snake_case_app_name>" "apps/<app-name>"
     ```
4. **Verify workspace config:** Confirm `nx.json`, `tsconfig.base.json`, `eslint.config.mjs` (flat config), and per-app `project.json` exist at their expected paths.

---

### B. Angular (`angular` — Single-App or Multi-App Folder)

1. **Check latest CLI:** `npm view @angular/cli version`
2. **Scaffold via `@latest` CLI:**
   ```bash
   npx --yes @angular/cli@latest new <app-name> \
     --directory="<target-dir>" \
     --standalone \
     --routing \
     --style=css \
     --package-manager=pnpm \
     --skip-git \
     --defaults \
     --interactive=false
   ```
3. **Modern baseline:** Standalone by default (never write `standalone: true`), Signals + NgRx Signal Store, zoneless change detection, ESLint flat config (`eslint.config.mjs`), Vitest unit testing.
4. **Architectural layer folders & barrels (`src/app/`):**
   ```bash
   mkdir -p "<target-dir>/src/app/core" "<target-dir>/src/app/shared" "<target-dir>/src/app/pages"
   touch "<target-dir>/src/app/core/public-api.ts" \
         "<target-dir>/src/app/shared/public-api.ts" \
         "<target-dir>/src/app/pages/public-api.ts"
   ```

---

### C. Next.js (`nextjs` — Single-App or Multi-App Folder)

1. **Check latest CLI:** `npm view create-next-app version`
2. **Scaffold via `@latest` CLI:**
   ```bash
   npx --yes create-next-app@latest "<target-dir>" \
     --ts \
     --tailwind \
     --eslint \
     --app \
     --import-alias "@/*" \
     --cache-components \
     --use-pnpm \
     --disable-git \
     --yes
   ```
   Never `--src-dir` (default with `--yes` is no `src/`); `--disable-git` (not `--skip-git`, which create-next-app silently ignores).
3. **Modern baseline:** Next.js App Router at root `app/` (adapter rule: no `src/` dir), Cache Components on, `next.config.ts`, React Server Components default, Tailwind CSS, ESLint flat config (`eslint.config.mjs`).
4. **Architectural folders (root, `${DEVFLOW_PLUGIN_ROOT}/adapters/nextjs/skills/nextjs-architecture/SKILL.md`):** shadcn `components/ui/`, feature components `components/<feature>/`, `lib/<domain>/`; Server Actions live in each route's `actions.ts`, route-only code in `_components/` / `_lib/` — no global `actions/` or `stores/` folder.
   ```bash
   mkdir -p "<target-dir>/components/ui" "<target-dir>/lib"
   ```

---

### D. Flutter (`flutter` — Single-App or Multi-App Folder)

1. **Verify SDK & upgrade check:** `flutter --version`
2. **Scaffold via Flutter CLI:**
   ```bash
   flutter create \
     --org com.example \
     --project-name "<snake_case_name>" \
     "<target-dir>"
   ```
3. **Modern baseline:** Latest `flutter_lints` / `custom_lint` in `analysis_options.yaml`, Riverpod (`flutter_riverpod` + `riverpod_annotation`), Freezed (`freezed_annotation` + `json_annotation`).
4. **Architectural layer folders & barrels (`lib/`)** — feature-first: layers live inside each feature (`lib/features/<name>/{domain,data,providers,pages,widgets}/`), never as top-level `lib/domain/`. Barrel = `_[folder_name].dart` inside the folder it exports (`${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/steps/implement.md` → Barrel files):
   ```bash
   mkdir -p "<target-dir>/lib/core" \
            "<target-dir>/lib/shared" \
            "<target-dir>/lib/features"
   touch "<target-dir>/lib/core/_core.dart" \
         "<target-dir>/lib/shared/_shared.dart"
   ```
   Features: `bash "${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-architecture/scripts/scaffold-feature.sh" <feature_snake_case> "<target-dir>"` (creates `_domain.dart`, `_data.dart`, `_providers.dart`, `_pages.dart`, `_widgets.dart` + `_<feature>.dart`).
5. **Project `Makefile`** (`${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/steps/setup.md` → Setup: Makefile) — `--with supabase` when QB.3 chose Supabase:
   ```bash
   bash "${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/scripts/render-makefile.sh" --project-name "<snake_case_name>" [--with supabase] --out "<target-dir>/Makefile"
   ```
   After §4 installs: `make -C "<target-dir>" setup` (pub get + codegen + slang) replaces the separate commands.

---

### E. NestJS (`nestjs` — Single-App or Multi-App Folder)

1. **Check latest CLI:** `npm view @nestjs/cli version`
2. **Scaffold via `@latest` CLI:**
   ```bash
   npx --yes @nestjs/cli@latest new "<target-dir>" \
     --package-manager=pnpm \
     --skip-git \
     --strict \
     --skip-skills \
     --no-observe \
     --type esm
   ```
   `--skip-skills`: `nest new` (CLI 12.0.14+) otherwise installs its own agent skills into `.claude/skills`, `.cursor/skills`, `.agents/skills` when no TTY — they would shadow DevFlow's adapter skills. `--no-observe`: no `@nestjs/observe` unless AR.6 chose it. `--type esm` (Vitest) or `--type cjs` (Jest 30) per adapter baseline / Phase C.
3. **Modern baseline:** `nest-cli.json`, strict TypeScript (`tsconfig.json`), modular DI layout, Swagger OpenAPI, `ValidationPipe` ready.
4. **Architectural layer folders & barrels (`src/`):**
   ```bash
   mkdir -p "<target-dir>/src/common" \
            "<target-dir>/src/config" \
            "<target-dir>/src/modules" \
            "<target-dir>/src/database"
   touch "<target-dir>/src/common/index.ts" \
         "<target-dir>/src/config/index.ts" \
         "<target-dir>/src/database/index.ts"
   ```


### F. three.js (`threejs` — Single-App or Multi-App Folder; no Nx preset)

1. **Check latest CLI and library:** `npm view create-vite version`, `npm view three version`
2. **Scaffold via `@latest` CLI** — variant from `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/setup.md` → Setup: variant (`vanilla` default):
   ```bash
   npx --yes create-vite@latest "<target-dir>" --template vanilla-ts --no-interactive   # vanilla
   npx --yes create-vite@latest "<target-dir>" --template react-ts --no-interactive     # react
   ```
   Same command as `scaffold.sh --stack threejs --variant <vanilla|react>`. `create-vite` creates no git repository.
3. **Modern baseline:** Vite + strict TypeScript, `three` + `@types/three` pinned to the same exact version (`pnpm add three@<x.y.z> @types/three@<x.y.z>`), Zustand, Vitest, Playwright. Vanilla template ships without ESLint: write `eslint.config.js` (`@eslint/js` + `typescript-eslint` flat config) through a Bash heredoc, never `Write` (protected by `pre-config-protect.sh`), and add `"lint": "eslint ."`.
4. **Architectural folders (`src/`, `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/skills/threejs-architecture/SKILL.md`):**
   ```bash
   mkdir -p "<target-dir>/src/app" "<target-dir>/src/scene/entities" "<target-dir>/src/systems" \
            "<target-dir>/src/state" "<target-dir>/src/ui" "<target-dir>/src/shaders" \
            "<target-dir>/src/assets" "<target-dir>/public/models" "<target-dir>/e2e"
   ```
   `react` variant: no `src/app/` (the `<Canvas>` shell lives in `src/App.tsx`).

---

## 4. Adapter Setup Dependency Installation & Latest Upgrade

After CLI scaffolding completes, read `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md` → `## Setup dependencies` for each active app and install latest compatible packages:

1. **Node / TypeScript adapters (`angular`, `nextjs`, `nestjs`, `threejs`):**
   - Run from the app directory (or workspace root with `-w` / `--filter` in Nx/pnpm workspaces):
     ```bash
     pnpm add <js-runtime-dependencies-with-@latest>
     pnpm add -D <js-dev-dependencies-with-@latest>
     ```
2. **Flutter adapter (`flutter`):**
   - Run from the Flutter app directory:
     ```bash
     flutter pub add <flutter-dependencies>
     flutter pub add --dev <flutter-dev-dependencies>
     flutter pub upgrade --major-versions
     ```
3. **Post-scaffold verification gate:**
   - Run static analysis / build smoke check (`flutter analyze` for Flutter; `pnpm run build` or `pnpm run lint` for JS/TS/Nx) to verify zero broken imports or incompatible peer dependencies before moving to Step 3.
