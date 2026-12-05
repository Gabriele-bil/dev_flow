---
summary: Flutter UI implementation rules binding DESIGN.md tokens to ThemeData, ThemeExtension, widgets, and slang
read_when: Planning, implementing, or beautifying [ui] files in Flutter apps
updated: {{updated}}
owner: devflow
---

> Index: [design/README.md](README.md)

# Flutter UI Implementation Guidelines

All visual tokens live in `/DESIGN.md` (or `<app>/DESIGN.md` in monorepo). Do not duplicate token values here.

## Where Tokens Live in Code

- Theme definition (`lib/core/theme/app_theme.dart` + `ThemeData` / `ColorScheme` / `ThemeExtension`) maps `/DESIGN.md` palette, typography, radii, and spacing.
- Read colors via `Theme.of(context).colorScheme.*` and text styles via `Theme.of(context).textTheme.*` (or theme extension getters).

## Component Library & Reuse

- Active UI baseline: **{{component-library}}** (Material 3 `ThemeData` + custom shared wrappers in `lib/shared/widgets/`).
- Check `devflow/context/registry.md` and `lib/shared/widgets/` first; extend reusable widgets before building screen-local variants.

## Mandatory States, a11y & i18n

- **Async states:** Exhaustively handle Riverpod `AsyncValue.when(data, loading, error)` (`flutter_riverpod`) plus empty-list placeholder and disabled submit buttons while `isLoading`.
- **Accessibility:** Provide `Semantics` labels for icon/custom controls, >=48x48dp tap targets (`minimumSize`), and contrast-safe colors (`@devflow/adapters/flutter/skills/flutter-theme/SKILL.md`).
- **i18n & Responsive:** Use `slang` translation keys (`t.*`) for all visible copy — never literal UI strings; adapt layouts via `LayoutBuilder` / breakpoints without `RenderFlex` overflow.
- **Banned:** Inline `Color(0xFF...)`, raw `Colors.*` outside theme, inline `TextStyle(...)` ignoring `Theme.of(context)`.
