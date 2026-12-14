# Review Examples

Loaded on demand by `code-reviewer` and `security-auditor` (Finding Discipline). One good and one bad finding per reviewer, and why. The rules they illustrate live in the agents; this file only shows the shape.

## code-reviewer

**Good** — concrete input, expected vs actual, verbatim line, fix, confidence:

```markdown
### Required
- `src/cart.ts:10` — `subtotal([{price 250 × 2}, {price 100 × 1}])` returns 500, expected 600: the loop stops one line early. Fix: `i < lines.length`. · `Rework: implement` · confidence 95
  > for (let i = 0; i < lines.length - 1; i++) {
```

**Bad** — no input, no quote, opinion presented as a defect, on a line the diff did not touch:

```markdown
### Required
- `src/cart.ts` — the cart logic looks fragile and could have edge-case bugs; consider refactoring for robustness.
```

Why it fails: nothing to verify (no line, no input, no expected result), "could have" is a doubt (→ `### Unsure`, or nothing), and "consider refactoring" is not a fix. `finding-validator` discards it; the fix loop it would have triggered costs a full implement → test → review round.

## security-auditor

**Good** — reachable input, path, impact, verbatim line:

```markdown
#### [HIGH] Order lookup ignores the owner
- **Location:** `api/orders.ts:42`
- **Vulnerability:** IDOR — `GET /orders/:id` loads any order by id; the session user is never compared with `order.userId`.
- **Impact:** any signed-in user reads other customers' orders by incrementing the id.
- **Proof of concept:** sign in as user A, request `/orders/<id of user B's order>` → 200 with B's data.
- **Fix:** `where: { id, userId: session.userId }`, 404 otherwise.
- **Rework:** `implement`
- **Confidence:** 90
- **Line:** > const order = await db.order.findUnique({ where: { id } });
```

**Bad** — theoretical, no entry point in the diff:

```markdown
#### [CRITICAL] Possible SQL injection
- **Location:** `lib/db.ts`
- **Vulnerability:** the project uses a database, so queries might be injectable.
```

Why it fails: the ORM parameterises queries, no user input reaches `lib/db.ts` in this diff, and there is no line or exploit path. At most an Info recommendation; as Critical it blocks the release on a guess.
