# Plan — Free shipping threshold

**Complexity:** 2 (quick)

## Traceability

| UC-1 | AC-1, AC-2 | src/cart.ts, src/cart.test.ts |

## Test plan

| AC | Level | Case | Test file |
| --- | --- | --- | --- |
| AC-1 | unit | discounted total 5001 → no fee | src/cart.test.ts |
| AC-2 | unit | discounted total 5000 → fee added once | src/cart.test.ts |

## File List

### 001. `src/cart.ts` - modify [pending]
### 002. `src/cart.test.ts` - modify [pending]
