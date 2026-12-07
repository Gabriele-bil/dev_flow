# Setup Questionnaire & Codebase Scan (`devflow.setup` Steps 3–3b)

## Step 3 — Mandatory questionnaire

Collect values for every field in `references/placeholder-map.md` (when invoked by `devflow.init`, reuse already-collected answers instead of re-asking):

1. Prefer `AskUserQuestion` / `ask_question` for structured choices; concise chat questions for free text.
2. Confirm ambiguous answers once; store `[TODO: fill]` if user declines or does not know.
3. Group questions by topic (product, conventions, patterns, commands, architecture).
4. **Monorepo:** product fields (`project-name`, `product-domain`, `target-users`, `primary-outcome`, feature rows) asked **once globally**; adapter fields (`layer-order`, `layer-N-*`, `naming-conventions`, `import-conventions`, `key-decisions`, commands, `pattern-1/2`) asked **once per declared app** without interleaving.

## Step 3b — Codebase scan (optional)

Single-app scans `.`; monorepo scans each declared app's Path separately:
1. Glob primary feature directories (`lib/features/*/`, `src/app/*/`, `app/*/`) and sample 2–3 filenames to pre-fill `pattern-1/2`.
2. Sample 5–10 source files to infer `naming-conventions` (casing, class/function conventions); leave `[TODO: fill]` if inconsistent.
