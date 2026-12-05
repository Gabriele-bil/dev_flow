# Flutter Layout Recipes (`flutter-layout`)

Practical patterns for avoiding constraint overflows, nested scroll conflicts, and non-responsive UI across compact, medium, and expanded breakpoints.

## Unbounded Constraints & Nested Scrollables

- A `ListView`, `GridView`, or `SingleChildScrollView` inside `Column`/`Row` must be bounded with `Expanded` (or `Flexible`).
- Prefer one primary scrollable (`CustomScrollView` + slivers) per viewport. Only nest a short fixed list using `shrinkWrap: true` + `NeverScrollableScrollPhysics()`.
- Replace `double.infinity` inside unbounded parents with `ConstrainedBox` or parent-scoped `Expanded`.

## Responsive & Adaptive Breakpoints

- Branch with `LayoutBuilder` + `AppBreakpointConstraints` / `AppBreakpointWidth` (`lib/core/layout/app_breakpoints.dart`) instead of magic width literals (`> 600`).
- Use `Row(spacing: ...)` / `Column(spacing: ...)` with `AppLayout` tokens rather than repeated `SizedBox` spacers.
- Guard long single-line text in `Row` children using `Expanded` + `maxLines` + `TextOverflow.ellipsis`.
