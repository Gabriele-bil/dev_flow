# Task — Free shipping threshold

**Status:** done
**Branch:** feat/001_free-shipping
**App:** —

## Description

Orders whose discounted total is above 50.00 ship for free; below it the shipping fee is added.

## Acceptance Criteria

- [ ] **AC-1 (UC-1) — Free above threshold:** GIVEN a cart whose discounted total is 50.01 or more WHEN the order total is computed THEN no shipping fee is added
- [ ] **AC-2 (UC-1) — Fee below threshold:** GIVEN a cart whose discounted total is 50.00 or less WHEN the order total is computed THEN the shipping fee is added once

## Scope Boundaries

- No currency other than cents; no UI.
