import { applyDiscount, subtotal } from './cart';

test('subtotal sums every line', () => {
  expect(subtotal([{ sku: 'a', unitPriceCents: 250, quantity: 2 }, { sku: 'b', unitPriceCents: 100, quantity: 1 }])).toBe(600);
});

test('discount is applied once', () => {
  expect(applyDiscount(1000, 10)).toBe(900);
});
