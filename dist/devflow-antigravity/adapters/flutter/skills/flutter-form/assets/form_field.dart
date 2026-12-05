FormBuilderTextField(
  name: '__name__',
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  decoration: InputDecoration(labelText: t.__feature__.__name__),
  valueTransformer: (v) => double.tryParse(v ?? ''),
  validator: FormBuilderValidators.compose([
    FormBuilderValidators.required(),
    FormBuilderValidators.numeric(),
    FormBuilderValidators.min(0.1),
  ]),
);
