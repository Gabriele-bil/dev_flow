import { signal } from '@angular/core';
import { form, minLength, required, schema, submit } from '@angular/forms/signals';

export interface __Name__Model {
  title: string;
}

export const __name__Schema = schema<__Name__Model>((p) => {
  required(p.title);
  minLength(p.title, 2);
});

export function create__Name__Form(onSave: (value: __Name__Model) => Promise<void>) {
  const model = signal<__Name__Model>({ title: '' });
  const __name__Form = form(model, __name__Schema);

  const handleSubmit = () =>
    submit(__name__Form, async () => {
      await onSave(model());
    });

  return { model, form: __name__Form, handleSubmit };
}
