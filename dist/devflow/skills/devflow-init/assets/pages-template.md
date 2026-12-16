# Pages Template (`devflow.init` → `devflow/design/pages.md`)

```markdown
---
summary: Page/screen inventory — information shown and actions offered per page, with owning tasks.
read_when: Writing or reviewing task.md use cases for a screen, planning UI work, adding a page or route.
updated: [YYYY-MM-DD]
owner: devflow
---
> Index: [design/README.md](README.md)

# Pages — [Project Name]

| ID | Page | Route | App | Personas | Features | Tasks |
|----|------|-------|-----|----------|----------|-------|
| P-01 | [Sign in] | `[/sign-in]` | [app or —] | [Customer] | [Auth] | TASK-001 |

---

## P-01 — [Sign in]

**Route:** `[/sign-in]` · **App:** [app or —] · **Personas:** [Customer] · **Access:** [public | role] · **Status:** [confirmed | draft]

### Information

- **[Section]:** [field (type), field (type)]
- **States:** loading — [skeleton / spinner on submit] · empty — [copy] · error — [message + retry]

### Actions

| Action | Type | Input / validation | Result | Permission |
|--------|------|--------------------|--------|------------|
| [Sign in] | [form submit] | [email (required, email), password (required, ≥ 8)] | [→ P-02 Home; error inline] | [public] |
| [Forgot password] | [navigation] | — | [→ P-03] | [public] |
```
