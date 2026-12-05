# Test Report Template (`devflow.test` Step 7)

```text
✅ Tests complete: [type]/[NNN]_[feature-name]

Unit:          [stamp line — e.g. ✓ test: pass (41s) · 120 passed · 0 failed · 2 skipped · log: .devflow-verify/test.log]
Integration:   [one stamp line per e2e target, or "no target defined"]
Verification:  [PASS | FAIL | PARTIAL] — [N]/[N] ACs · devflow/features/[NNN]_[feature-name]/verification.md
[FAIL verdicts with level + evidence]

[Failures — only after 3 attempts]
- [test file] :: [test name] — [decisive error line from the log] — 3/3 attempts: [what was tried]

---

Next: /devflow:ship — multi-agent review gate before the PR (it reuses these stamps; devflow.pr runs the full suite and the build).
```
