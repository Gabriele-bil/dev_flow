# Flutter Form Patterns (`flutter-form`)

Reference workflows for submit orchestration, edit-mode hydration, multi-step wizards, and error mapping on `flutter_form_builder` + `form_builder_validators`.

## Submit Flow & Error Handling

- Keep `GlobalKey<FormBuilderState>` stable (`State` field or `useMemoized`).
- Validate and extract in one call (`form.saveAndValidate()`), disable the submit button while the notifier runs, and pass `form.value` to one notifier method.
- Field-level validation errors belong in `FormBuilderValidators.compose([...])` ordered: presence (`required`) → shape (`email`, `numeric`, `match`) → range/domain (`min`, `max`, custom).
- Async/server errors render in a banner or snackbar — never forge field validator errors from server failures.

## Edit Mode & Multi-Step Wizards

- **Edit prefill:** supply `initialValue` for first render; when record loads asynchronously, call `formKey.currentState?.patchValue(...)` once. Keep authoritative data in the provider.
- **Wizard:** hold one `FormBuilder` key per step; validate/save the active step, merge fields into a notifier-held aggregate, and trigger final submission on the last step.
