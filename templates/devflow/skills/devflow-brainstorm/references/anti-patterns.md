# devflow-brainstorm — anti-patterns and rationalizations

## Anti-Patterns

| Anti-Pattern | Problem | Fix |
| --- | --- | --- |
| Directions that differ only in UI or scope | One idea presented four times | Distinct value mechanisms (`brainstormer` rules) |
| Stack or architecture in the brief | Pre-empts `devflow.discover` / `devflow.plan` | Product-only; list architectural unknowns as open questions |
| Writing `task.md` from the brief here | Skips task's INVEST, BDD and review gates | Hand off to `devflow.task` |
| Generating directions inline when subagent works | Conversation context that framed the problem anchors the options | Dispatch `brainstormer` in a clean context; inline only as fallback |
| Recommending a winner unprompted | Biases product choice | Present neutral table; recommend only when user asks |

## Common Rationalizations

| Thought | Reality |
| --- | --- |
| "Idea is obvious, skip framing" | Unframed ideas yield variants of the first solution heard; framing costs one question round |
| "Generate directions myself, faster" | Same context that framed the problem anchors the options; inline only as fallback |
| "Pick best direction for the user" | Choosing is a product decision; recommend only when asked |
| "Include tech stack in the brief to save time" | Tech choices belong to `devflow.discover` / `devflow.plan`; keep brief product-only |
