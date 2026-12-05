'use client';

import { useTransition } from 'react';
import { Controller, useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { Field, FieldError, FieldLabel } from '@/components/ui/field';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';
import { create__Name__Action } from './actions';

export const __name__Schema = z.object({
  email: z.email(),
});

export type __Name__Input = z.infer<typeof __name__Schema>;

export function __Name__Form() {
  const [isPending, startTransition] = useTransition();
  const form = useForm<__Name__Input>({
    resolver: zodResolver(__name__Schema),
    defaultValues: { email: '' },
  });

  const onSubmit = form.handleSubmit((data) => {
    startTransition(async () => {
      await create__Name__Action(data);
    });
  });

  return (
    <form onSubmit={onSubmit} className="space-y-4">
      <Controller
        name="email"
        control={form.control}
        render={({ field, fieldState }) => (
          <Field data-invalid={fieldState.invalid}>
            <FieldLabel htmlFor={field.name}>Email</FieldLabel>
            <Input {...field} id={field.name} type="email" aria-invalid={fieldState.invalid} />
            {fieldState.invalid && <FieldError errors={[fieldState.error]} />}
          </Field>
        )}
      />
      <Button type="submit" disabled={isPending}>Save</Button>
    </form>
  );
}
