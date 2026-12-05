# Clean Code Red Flags Catalog (`common-clean-code`)

Extended red-flag examples across DevFlow's supported stacks. Core thresholds live in `SKILL.md` and `scripts/check-size.sh`.

| Flag | Example Smell | Fix |
| --- | --- | --- |
| File >500 lines | Monolithic `OrderService` handling validation, pricing, PDF export, and SQL | Split by responsibility: `OrderValidator`, `PriceCalculator`, `OrderRepository` |
| Abstraction before 3rd copy | Creating `AbstractBaseDataMapper<T>` for a single repository | Keep concrete class until 3rd caller shares identical behavior |
| Single-impl interface | `IUserAuthService` + `UserAuthService` with no fake in tests | Inject concrete `UserAuthService`; introduce port only when swapping or faking |
| YAGNI speculative hooks | Adding multi-tenant org-switching flags not in `plan.md` | Delete unrequested code; keep strictly scoped to `plan.md` |
| Domain imports infrastructure | Dart `domain/user.dart` importing `package:supabase_flutter` or TS `domain/` importing `fetch`/`axios` | Define repository interface in `domain/`, implement SDK calls in `data/` |
| Non-English identifiers | `fatturaTotale`, `calcularDesconto` in domain classes | Rename identifiers to English (`invoiceTotal`, `calculateDiscount`); keep user copy in i18n |
| Repeated switch on union/enum | Same `switch (status)` in widget, controller, and formatter | Move mapping onto sealed method or single dedicated mapper function |
