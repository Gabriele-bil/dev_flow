# Flutter adapter — Setup step

Loaded by `devflow-setup` together with the adapter core (`ADAPTER.md`).

## Setup: templates

`devflow.setup` uses adapter templates first, then global fallback:

- Preferred: `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/templates/AGENTS.template.md`
- Preferred: `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/templates/ARCHITECTURE.template.md`
- Preferred: `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/templates/REGISTRY.template.md`
- Preferred: `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/templates/UI-GUIDELINES.template.md`
- Project `Makefile`: `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/templates/Makefile.template` — rendered, never copied (see **Setup: Makefile**)
- Fallback (if adapter templates are missing): `${DEVFLOW_PLUGIN_ROOT}/skills/devflow-setup/assets/*.template.md`

Template intent:

- `AGENTS.template.md`: short operational rules + "when you touch X → read skill Y" list. No `@` skill imports — they load into every session.
- `REGISTRY.template.md`: compact pattern registry and core conventions.

Output must stay token-lean, imperative, filler-free.

## Setup dependencies

Dependencies below are authoritative for `devflow.setup` auto-install.

### flutter-dependencies

- `material_ui` — Material widgets (`package:material_ui/material_ui.dart`; replaces `package:flutter/material.dart`, deprecated in Flutter 3.50)
- `cupertino_ui` — only when QC.4 chose Cupertino / adaptive UI
- `slang`
- `slang_flutter`
- `google_fonts`
- `flutter_riverpod`
- `riverpod_annotation`
- `hooks_riverpod`
- `flutter_hooks`
- `freezed_annotation`
- `json_annotation`
- `flutter_form_builder`
- `form_builder_validators`
- `skeletonizer`
- `supabase_flutter` — only when the project uses Supabase (manifest or setup answer); skip otherwise

### flutter-dev-dependencies

- `build_runner`
- `riverpod_generator`
- `freezed`
- `json_serializable`

### Post-install config

- `riverpod_lint` is an `analysis_server_plugin`, not a dev dependency (`custom_lint` removed from setup — do not use). Add to `analysis_options.yaml` next to `pubspec.yaml`:

  ```yaml
  plugins:
    riverpod_lint: ^<latest from pub.dev>
  ```

- Design libraries: existing code still importing `package:flutter/material.dart` → `dart fix --apply --code=migrate_design_widgets`. `flutter_localizations` copies of `GlobalMaterialLocalizations` / `GlobalCupertinoLocalizations` are deprecated — import the delegates from `material_ui` / `cupertino_ui`, and only `GlobalWidgetsLocalizations` from `flutter_localizations` (`show`), or the two collide (`ambiguous_import`).
- slang: `slang.yaml` with `input_directory: assets/i18n`; files `assets/i18n/<locale>.i18n.json`; generate with `dart run slang`.
- `.skeleton(mock:)` extension: create `lib/core/async/async_value_skeleton.dart` from `flutter-riverpod` → `references/riverpod-patterns.md` if missing.

## Setup: Makefile

`devflow.init` (Full Bootstrap) renders a ready `Makefile` at the Flutter app root right after `flutter create`. Existing apps (`devflow.setup`): run the same command by hand. Never overwrite an existing `Makefile` — exit 1 → show the diff, merge by hand.

```bash
bash "${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/scripts/render-makefile.sh" --project-name <snake_case_name> \
  [--with supabase] --out "<app-dir>/Makefile"
```

- `--with supabase` only when the app uses Supabase (same rule as `supabase_flutter`).
- Targets: `help` (default), `setup` (`get` + `gen` + `i18n`), `get`, `upgrade`, `gen`, `watch`, `gen-check`, `i18n`, `format`, `format-check`, `fix`, `analyze`, `lint`, `test`, `coverage`, `integration`, `check`, `clean`, `run`, `build-apk`, `build-appbundle`, `build-ios`, `build-ipa`, `build-web`; Supabase: `supabase-start|stop|status|reset|push`, `supabase-migration NAME=<x>`.
- Variables: `DEVICE`, `FLAVOR`, `TARGET`, `ENV_FILE` (`--dart-define-from-file` when present), `COVERAGE_DIR`.
- Pipeline checks still run through `devflow/config.md` `## Commands` + `verify-stamp.sh`; the Makefile is the human/CI entry point, listed in the project `README.md`.

## Setup: config commands

Default values written by `devflow.setup` into `devflow/config.md` → `## Commands`:

| Key | Value |
| --- | --- |
| format | `dart format {files:*.dart}` |
| lint | — |
| analyze | `dart analyze` |
| test | `flutter test` |
| debug-pattern | `print\(:*.dart` |
| protected-configs | `analysis_options.yaml` |
| dev-port | `8080` |
