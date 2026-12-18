# Mockup Brief (`devflow.mockup` Step 4 → skill `impeccable`)

One brief per batch of ≤3 pages. Bare `impeccable` request, no sub-command. `impeccable` reads `DESIGN.md` / `PRODUCT.md` itself — never paste their tokens.

```text
Build a clickable UI mockup (no real backend) for these pages of [Product]:
[P-01 Pet list → path], [P-02 Add pet → path]

Working directory: [app path | devflow/mockups/[slug]/site]
Behaviour source: devflow/mockups/[slug]/spec.md — sections P-01, P-02 (information, states, actions)
Design source: [DESIGN.md (+ <app>/DESIGN.md) | spec ## Design direction]

Craft (references, apply all):
- First screen: headline ≤ 10 words, one supporting line, ONE primary button, one quiet secondary link, proof line when the page sells; primary action visible at 390 px without scrolling.
- Full page: blocks in the spec order; semantic structure; consistent spacing scale; body ≥ 16 px; mobile-first; placeholder images with fixed aspect ratio and alt text.
- Supporting pages: same palette, type, spacing; each links back to the main flow.
- States: loading, empty, error, success designed for every data-backed block.

Constraints:
- Data and actions ONLY through the mock layer already written: [mock/api.*, mock/fixtures.*]; do not create new fake handlers, do not remove MOCK(...) comments.
- Every control does something: real navigation per spec, or a call to its mock handler.
- [app] Stack rules: devflow/design/ui-guidelines.md; reuse components in devflow/context/registry.md; layering per devflow/context/constitution.md.
- [html] Plain HTML/CSS/JS, no build step, opens from disk; fonts only those named in the design direction.
- Write only: [exact paths]. No new dependencies. No real network calls.
```
