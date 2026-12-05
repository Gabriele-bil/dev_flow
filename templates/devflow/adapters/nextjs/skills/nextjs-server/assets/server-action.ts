'use server';

import { updateTag } from 'next/cache';
import { z } from 'zod';

const inputSchema = z.object({
  title: z.string().min(1),
});

export async function update__Name__Action(raw: unknown) {
  // Verify auth session before mutating
  const parsed = inputSchema.safeParse(raw);
  if (!parsed.success) {
    return { success: false as const, error: z.flattenError(parsed.error).fieldErrors };
  }
  updateTag('__name__');
  return { success: true as const, data: parsed.data };
}
