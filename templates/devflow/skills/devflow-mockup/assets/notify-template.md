# Mockup Notify Template (`devflow.mockup` Step 7)

```text
🎨 Mockup ready: [Product] · target [html|app] · design [impeccable|fallback]
Run: [open devflow/mockups/[slug]/site/index.html | <dev command> → /route]
States: ?state=loading|empty|error · dev panel [bottom-right]

Pages: [N] · actions: [A] ([F] fake, [R] real) · assumed: [S] · open questions: [Q]
Spec: devflow/mockups/[slug]/spec.md
Ledger: [mock-ledger: A action(s), F fake, markers in sync]
Visual check: [390 px + 1440 px done | not visually checked]

Next:
1. Review in the browser; optional /impeccable critique or /impeccable polish
2. Answer open questions [Q-1 … Q-N] in the spec
3. Real implementation: devflow.task devflow/mockups/[slug]/spec.md ([page group]) — or devflow.blueprint when 3+ PRs
   Done for real when: mock-ledger.sh residual [code_root] → no MOCK markers left
```
