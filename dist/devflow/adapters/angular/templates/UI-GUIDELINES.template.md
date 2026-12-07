---
summary: Angular UI implementation rules binding DESIGN.md tokens to CSS variables, Angular Material/CDK, and templates
read_when: Planning, implementing, or beautifying [ui] files in Angular apps
updated: {{updated}}
owner: devflow
---

> Index: [design/README.md](README.md)

# Angular UI Implementation Guidelines

All visual tokens live in `/DESIGN.md` (or `<app>/DESIGN.md` in monorepo). Do not duplicate token values here.

## Where Tokens Live in Code

- Global styles (`src/styles.css` / `_tokens.scss`) define `:root` CSS custom properties (`--color-*`, `--font-*`, `--space-*`, `--radius-*`) mirroring `/DESIGN.md`.
- Style components exclusively with CSS variables / Tailwind theme tokens referencing those `:root` variables.

## Component Library & Reuse

- Active UI library: **{{component-library}}** + `@angular/cdk` / `@angular/aria` for accessible primitives (dialogs, menus, listbox).
- Check `devflow/context/registry.md` and `@shared/` first; extend shared components via signal `input()` / `model()` before adding new ones.

## Mandatory States, a11y & i18n

- **Async states:** Use `@if` branches for `loading()` (skeleton), `empty()` (clear CTA), `error()` (retry action), and `[disabled]="submitting()"` on mutations.
- **Accessibility:** Native elements first (`<button>`, `<a>`, `<label for>`); icon-only buttons require `aria-label`; custom widgets use `@angular/aria` / CDK focus trap (`@devflow/adapters/angular/skills/angular-aria/SKILL.md`).
- **i18n & Responsive:** Externalize user-facing strings (Transloco / i18n); design mobile-first responsive grids via CSS Grid/Flexbox.
- **Banned:** Hardcoded hex colors (`#xxxxxx`), magic px spacing in component styles, raw HTML clickable `<div>` elements.
