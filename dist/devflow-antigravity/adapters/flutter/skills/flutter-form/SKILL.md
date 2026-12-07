---
name: flutter-form
description: "Implements Flutter forms with flutter_form_builder and form_builder_validators, including validation, submit flow, edit forms and multi-step wizards. Use when creating or refactoring a form."
---

# Skill: Flutter Forms

## Purpose

Forms on `flutter_form_builder` + `form_builder_validators`: field naming, validation order, submit through notifier, edit prefill, wizards.

## When NOT to Use

- File matches no row of `steps/implement.md` → skill load decision matrix
- Single search box or toggle with no validation → plain widget + provider
- Submit payload → domain mapping rules → `flutter-models`

## Rules

- `GlobalKey<FormBuilderState>` held stably (`State` field or `useMemoized`) — never recreated per build.
- Field `name` unique, `snake_case`.
- `autovalidateMode: AutovalidateMode.onUserInteraction` default; never `always`.
- Read values only after `saveAndValidate()` → `.value`. `validate()` + `instantValue` only when values are needed without save side effects.
- Validators: `FormBuilderValidators.compose([...])` in order presence (`required`) → shape (`email`, `numeric`, `match`) → range/domain (`min`, `max`, custom). Shared custom validators, not per-field imperative checks.
- Numeric/date fields: `valueTransformer` to domain type (`double.tryParse`); dates bounded by `firstDate` / `lastDate`.
- Select fields (dropdown/radio/chips): primitive values (`String`, `int`); map to enums/value objects on submit.
- Labels and error text from slang (`InputDecoration(labelText: t.pets.name)`), specific and actionable.
- Submit: widget calls one notifier method; mapping + repository call live there. Disable submit while running.
- Field errors via validators; server/page errors in banner/snackbar/error section — never fake field validation.
- Edit prefill & wizard orchestration: [references/form-patterns.md](references/form-patterns.md). Skeleton: `assets/form_field.dart`.

Validator names and field widgets change between `form_builder_validators` majors — check Context7 (`/flutter-form-builder-ecosystem/flutter_form_builder`) before using one not shown here.

## Anti-Patterns

| Avoid | Prefer |
| --- | --- |
| Reading `.value` before validation | `saveAndValidate()` then `.value` |
| Enum instances as field values | Primitive value + mapping on submit |
| Submit logic in widget callback | Notifier method orchestrates submit |
| Wizard payload in widget state | Aggregate in notifier |

## I/O Reference

| | |
| --- | --- |
| Trigger | `steps/implement.md` matrix row: `*/forms/*.dart`, `*_form.dart`, files using `FormBuilder` |
| Reads | `devflow/context/constitution.md` (architecture conventions), `devflow/context/registry.md` (form patterns), `references/form-patterns.md`, `assets/form_field.dart` |
| Invoked by | `devflow.implement` (form screens), `devflow.plan` (wizard or multi-field form planned) |
| Related skills | `flutter-riverpod` (submit via notifier), `flutter-models` (payload mapping) |
