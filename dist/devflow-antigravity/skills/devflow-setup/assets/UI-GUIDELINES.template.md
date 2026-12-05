---
summary: Stack-agnostic UI implementation rules connecting DESIGN.md tokens to code
read_when: Planning, implementing, or beautifying any [ui] file
updated: {{updated}}
owner: devflow
---

> Index: [design/README.md](README.md)

# UI Implementation Guidelines

All visual tokens (palette, typography, spacing, radii) live in `/DESIGN.md` (and `<app>/DESIGN.md` in monorepo). Never duplicate literal token values here.

## Code Binding & Component Library

- **Token location:** Map `/DESIGN.md` tokens into the stack theme / CSS variables file rather than hardcoding literals.
- **Shared library rule:** Check `devflow/context/registry.md` and `shared/` before creating any new UI component; extend or parameterize if coverage >= 70%.

## Mandatory Interaction States

- **Async states:** Every async view/mutation implements explicit **loading** (skeleton/spinner), **empty** (actionable copy), **error** (inline retry), and **disabled-during-submit** states.
- **Accessibility & i18n:** Meet WCAG AA contrast, semantic markup/labels, keyboard focus order, and externalize user-facing strings per adapter localization rules.
- **Forbidden:** Inline magic hex/rgb colors, ad-hoc spacing literals where tokens exist, raw hardcoded copy.
