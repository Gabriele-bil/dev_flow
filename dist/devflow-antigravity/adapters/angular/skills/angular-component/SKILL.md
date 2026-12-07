---
name: angular-component
description: "Writes Angular v22+ standalone components with signal inputs/outputs, OnPush, host bindings, content projection and lifecycle hooks. Use when creating a component, refactoring inputs to signals, or working on host bindings."
---

# Angular Component

## Purpose

Write Angular v22 standalone components: signal APIs, default `OnPush`, `host` metadata, native control flow.

## When NOT to Use

- File matches no row of `steps/implement.md` → skill load decision matrix (no component/template touched).
- Form fields and validation → `angular-forms`; accessible composite widgets → `angular-aria`.
- Stylesheet/theme tokens only → `angular-theme`.

## Rules

- **Defaults**: do not use `standalone: true`, omit `changeDetection` — standalone + `OnPush` are v22 defaults. `ChangeDetectionStrategy.Eager` (renamed from `Default`) only when a component truly needs eager checks.
- **Signal APIs**: `input()`, `input.required()`, `output()`, `model()` for two-way binding (no extra `output()` for the same value), `viewChild()`/`contentChildren()` queries.
- **Derived state**: `computed()` by default; `linkedSignal()` when derived value must stay writable. Never `effect()` to sync one signal into another.
- **`effect()`**: only for non-signal sinks (logging, localStorage, third-party DOM), with cleanup.
- **Host**: `host: {}` metadata. Do not use `@HostBinding`/`@HostListener`. Static host attribute → `HostAttributeToken`.
- **Templates**: `@if`/`@for` (with `track`)/`@switch` — do not use `*ngIf`/`*ngFor`/`*ngSwitch`. `[class.x]`/`[style.x]` instead of `ngClass`/`ngStyle`.
- **Images**: `NgOptimizedImage` (`ngSrc`).
- **No HTTP** in components — read state signals (`angular-http`, `angular-architecture`).

## Accessibility Requirements

Pass AXE, meet WCAG AA, correct ARIA on interactive UI, keyboard support, visible focus.

Detail (`linkedSignal`, render hooks, `@switch`, template limits): [references/component-patterns.md](references/component-patterns.md). Skeleton: `assets/component.ts`. Lint: `bash "${DEVFLOW_PLUGIN_ROOT}/adapters/angular/skills/angular-component/scripts/check-components.sh" <paths>`.

## I/O Reference

|            |                                                                |
| ---------- | -------------------------------------------------------------- |
| Reads      | Active component files, `${DEVFLOW_PLUGIN_ROOT}/adapters/angular/ADAPTER.md`, `references/component-patterns.md`, `assets/component.ts` |
| Runs       | `${DEVFLOW_PLUGIN_ROOT}/adapters/angular/skills/angular-component/scripts/check-components.sh` |
| Writes     | New or refactored Angular standalone component files           |
| Invoked by | `devflow.implement`, `devflow.beautify`                        |
