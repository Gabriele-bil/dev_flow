---
summary: Next.js UI implementation rules binding DESIGN.md tokens to Tailwind CSS variables and shadcn/ui components
read_when: Planning, implementing, or beautifying [ui] files in Next.js apps
updated: {{updated}}
owner: devflow
---

> Index: [design/README.md](README.md)

# Next.js UI Implementation Guidelines

All visual tokens live in `/DESIGN.md` (or `<app>/DESIGN.md` in monorepo). Do not duplicate token values here.

## Where Tokens Live in Code

- `app/globals.css` (`@theme` / `:root` CSS variables) maps `/DESIGN.md` colors, typography, radii, and spacing into semantic Tailwind tokens (`bg-background`, `text-foreground`, `bg-primary`).
- Server Components stay pure by default; add `'use client'` only on leaf interactive components (`@devflow/adapters/nextjs/skills/nextjs-components/SKILL.md`).

## Component Library & Reuse

- Active UI library: **{{component-library}}** (`shadcn/ui` in `components/ui/` + project `components/<feature>/`; no `src/` dir).
- Reuse `devflow/context/registry.md` and `components/ui/*` primitives first; extend via CVA variants rather than forking components.

## Mandatory States, a11y & i18n

- **Async states:** Handle `loading.tsx` / `<Suspense>` fallback skeletons, explicit empty states, `error.tsx` / inline retry, and pending disabled state (`useActionState` / `useFormStatus`) to block double-submit.
- **Accessibility:** Native semantic HTML (`<button>`, `<main>`, `<nav>`, `<label>`), `aria-label` on icon buttons, keyboard-accessible dialogs/menus, WCAG AA contrast.
- **i18n & Responsive:** Externalize strings per project i18n setup; use mobile-first Tailwind breakpoints (`sm:`, `md:`, `lg:`).
- **Banned:** Hardcoded hex/rgb colors (`bg-[#...]`), arbitrary pixel spacing/fonts where `@theme` tokens exist.
