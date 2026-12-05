<!-- devflow-managed:start:stack -->
**Project:** {{project-name}}
**Stack:** {{adapter}}
**Adapter:** @devflow/adapters/{{adapter}}/ADAPTER.md
<!-- devflow-managed:end:stack -->

<!-- devflow-managed:start:rules -->
- Read `devflow/context/constitution.md` and `devflow/context/registry.md` before planning.
- Docs: read `devflow/README.md` first (index-first); `PRODUCT.md` is design brief, `devflow/context/product.md` is product spec.
- Follow layer order: migrations -> domain -> data -> providers -> UI.
- No hardcoded user strings; use i18n system.
- Run `{{format-cmd}}` then `{{analyze-cmd}}` after edit batches.
- Required MCP baseline: {{mcp-baseline}}
<!-- devflow-managed:end:rules -->

<!-- devflow-managed:start:skills -->
@devflow/skills/devflow-task/SKILL.md
@devflow/skills/devflow-plan/SKILL.md
@devflow/skills/devflow-implement/SKILL.md
@devflow/skills/devflow-test/SKILL.md
@devflow/skills/devflow-pr/SKILL.md
<!-- devflow-managed:end:skills -->
