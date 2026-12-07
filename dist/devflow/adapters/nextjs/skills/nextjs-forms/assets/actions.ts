'use server';

import { updateTag } from 'next/cache';
import { z } from 'zod';

const schema = z.object({
  email: z.email(),
});

export async function create__Name__Action(raw: unknown) {
  const parsed = schema.safeParse(raw);
  if (!parsed.success) {
    return { success: false as const, error: z.flattenError(parsed.error).fieldErrors };
  }
  updateTag('__name__');
  return { success: true as const, data: parsed.data };
}
