# Web Interface Audit Output Format

Group findings by file. Format each finding as one terse line:

```text
<file-path>
<file>:<line> — <rule> — <fix>
```

Rules:
- Terse findings only.
- No praise, no summary of passing rules.
- If zero issues remain, state `Clean — 0 findings`.
