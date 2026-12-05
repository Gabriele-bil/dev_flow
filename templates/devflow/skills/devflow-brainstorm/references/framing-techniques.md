# Framing, Divergence & Selection Techniques (`devflow.brainstorm` Steps 2–4)

## Step 2 — Problem Framing

- Extract: actor (human/external), pain, current workaround, success signal, hard constraints, non-goals.
- Ask only missing facts: max 4 questions in one `AskUserQuestion` / `ask_question` call (2–4 options each, `(Recommended)` first).
- Confirm a How-Might-We statement (`How might we <outcome> for <actor> when <situation>?`); if rejected, reframe once using user wording.

## Step 3 — Divergence

- Dispatch `@devflow/agents/brainstormer.md` once (`N = 4` directions) in a clean context so framing does not anchor options.
- Fallback when subagent unavailable: generate 4 directions inline with distinct value mechanisms (`agents/brainstormer.md` → Workflow).

## Step 4 — Selection

- Present compact comparison table (`name | concept | riskiest assumption | size`); expand full blocks only on request.
- Offer options via `AskUserQuestion` / `ask_question` without `(Recommended)` unless user asks for a recommendation.
- If none fits: loop back to Step 2 once with the rejected aspects as non-goals; second miss → write brief with status `open` + rejected directions.
