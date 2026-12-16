<!-- devflow-managed:start:stack -->
**Project:** {{project-name}}
**Stack:** flutter
**Adapter:** @devflow/adapters/flutter/ADAPTER.md
<!-- devflow-managed:end:stack -->

<!-- devflow-managed:start:rules -->
- Read `devflow/context/constitution.md` and `devflow/context/registry.md` before planning.
- Docs: read `devflow/README.md` first (index-first); `PRODUCT.md` is design brief, `devflow/context/product.md` is product spec.
- Respect order: migrations -> domain -> data -> Riverpod -> UI -> i18n/codegen.
- Use `slang` keys for user-visible copy; no hardcoded UI strings.
- Cover compact/medium/expanded layouts with project breakpoints.
- Run `dart format .` then `flutter analyze` after edit batches.
- Project tasks: `make help` (`setup`, `gen`, `i18n`, `lint`, `test`, `coverage`, `run`, `build-*`) when a root `Makefile` exists.
- Required MCP baseline: {{mcp-baseline}}
<!-- devflow-managed:end:rules -->

<!-- devflow-managed:start:skills -->
Pipeline steps (`/devflow:task`, `/devflow:plan`, …) load their own skills. Never `@`-import skills here — they would load in every session.

When you touch → read skill (full matrix: adapter `steps/implement.md`):

- new `lib/features/<name>/` → `flutter-architecture`
- `domain/`, `*_dto.dart`, `*_mapper.dart` → `flutter-models`
- `providers/`, `*_notifier.dart`, `AsyncValue` in UI → `flutter-riverpod`
- `pages/`, `screens/`, `widgets/` → `flutter-theme` + `flutter-layout`
- forms (`FormBuilder`) → `flutter-form`
- Supabase datasource / repository impl → `flutter-supabase`; `supabase/migrations/*.sql` → `flutter-supabase-migrations`
- PR review / blast radius → `code-review-graph` MCP (`get_impact_radius_tool`, `get_review_context_tool`)
<!-- devflow-managed:end:skills -->
