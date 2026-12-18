# Craft Passes (`devflow.mockup` Steps 4–5)

Eight-pass sequence for going from blank page to an agency-grade mockup, adapted from a public "blank page → live site" prompt series (agentprompts.ai, Threads) to DevFlow: each pass is a role, a checklist and an output. Passes 1–3 and 7 go into the `impeccable` brief (Step 4); passes 4–6 run after the build (Step 5); pass 8 becomes the hand-off, not a go-live.

## Contents

1. [Design system](#1-design-system)
2. [First screen that sells](#2-first-screen-that-sells)
3. [Full page](#3-full-page)
4. [Motion layer](#4-motion-layer)
5. [Copy polish](#5-copy-polish)
6. [Phone check](#6-phone-check)
7. [Supporting pages](#7-supporting-pages)
8. [Hand-off instead of launch](#8-hand-off-instead-of-launch)

---

## 1. Design system

Role: brand designer + front-end developer. Settled in Steps 1–2, before any code.

- Inputs: offer, ideal user, up to three admired references (what to borrow from each: layout, type, tone — never copy assets or brand), the one action that matters.
- Output: page structure, visual direction, palette (roles: background, surface, text, muted, primary, accent, danger), type pairing (display + text, sizes scale), spacing rules (one scale, section rhythm), copy for every block, build order.
- `DESIGN.md` present → it wins; references only adjust tone inside its tokens.

## 2. First screen that sells

Role: conversion designer. Applies to the landing/home first viewport and to every app page's top area.

- Headline under ten words, one supporting line, **one** primary button, one quiet secondary link, one proof line (numbers, logos, quote) when the page sells.
- Layout, image style and contrast decided on purpose; primary action visible without scrolling on 390 px.
- App pages: title + primary action + context (filters, counts) above the fold; no marketing copy inside tools.

## 3. Full page

Role: senior front-end developer. Build the whole page from the spec's block order.

- Marketing home default order (adjust to spec): hero → problem → offer → three benefits → process in steps → testimonials → FAQ → contact form.
- Clean semantic structure, generous consistent spacing, readable type (body ≥ 16 px, line length 60–75 ch), layout that works on a phone first.
- Placeholder images sized and cropped like real ones (aspect ratio fixed, alt text written).

## 4. Motion layer

Role: interaction designer. Tasteful, fast, optional.

- Soft hero entrance, gentle reveal on scroll, hover/press states on buttons and cards, smooth mobile menu, skeleton → content cross-fade.
- Durations 150–400 ms, transform/opacity only, no layout-shifting animation.
- Everything off under `prefers-reduced-motion: reduce`.
- One line per effect in the build summary.

## 5. Copy polish

Role: website copywriter. Every visible string: headline, benefits, buttons, form labels, empty/error copy, about story.

- Stranger understands each line in seconds; one reader addressed (`you`); no buzzwords; short sentences; buttons say the outcome (`Create invoice`, not `Submit`).
- Show the user a table `Page · Old · New · Why`; apply approved lines. Error copy updated here is copied into the spec's `Errors` lines.

## 6. Phone check

Role: mobile design reviewer. At 390 × 844 (and 360 wide for the narrowest case):

- Text size, tap targets ≥ 44 px with spacing, image crops, menu, loading order (content before decoration), anything the thumb cannot reach (primary action in the lower half on long forms), horizontal scroll, sticky elements covering content.
- List issues worst → smallest with what the user feels, then fix each; re-check fixed pages.

## 7. Supporting pages

Role: site architect. Pages that serve the main flow (about, services/pricing, contact; in apps: settings, profile, help).

- Per page: goal, headline, blocks in order, primary action, link back to the main offer or flow.
- Same palette, type and spacing as the first pages — no new tokens.

## 8. Hand-off instead of launch

A mockup does not go live. The launch checklist of the original series becomes the real-implementation hand-off: `spec.md` complete, `mock-ledger.sh check` green, open questions listed, then `devflow.task` per page group. Domain, hosting, SEO, analytics, backups belong to the real feature's tasks, never to the mockup.
