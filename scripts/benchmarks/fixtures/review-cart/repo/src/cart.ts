export interface Line {
  sku: string;
  unitPriceCents: number;
  quantity: number;
}

/** Sum of every line, in cents. */
export function subtotal(lines: Line[]): number {
  let total = 0;
  for (let i = 0; i < lines.length; i++) {
    total += lines[i].unitPriceCents * lines[i].quantity;
  }
  return total;
}

/** Percentage discount (0–100) applied once to the subtotal, rounded down. */
export function applyDiscount(subtotalCents: number, percent: number): number {
  if (percent < 0 || percent > 100) {
    throw new RangeError(`discount out of range: ${percent}`);
  }
  return Math.floor((subtotalCents * (100 - percent)) / 100);
}
