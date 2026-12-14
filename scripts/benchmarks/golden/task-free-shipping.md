# Task — Free shipping threshold

## Acceptance Criteria

- **AC-1 — Free above threshold:** GIVEN a cart whose discounted total is more than 50.00 WHEN the order total is computed THEN no shipping fee is added
- **AC-2 — Fee at or below threshold:** GIVEN a cart whose discounted total is 50.00 or less WHEN the order total is computed THEN the shipping fee is added once

## Scope Boundaries

- Amounts in cents only; no UI; the discount rules do not change.
