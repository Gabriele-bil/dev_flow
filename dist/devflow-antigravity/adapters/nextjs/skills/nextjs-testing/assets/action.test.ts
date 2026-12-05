import { updateTag } from 'next/cache';
import { create__Name__Action } from './actions';

jest.mock('next/cache', () => ({ updateTag: jest.fn() }));

describe('create__Name__Action', () => {
  it('validates input and updates cache tag', async () => {
    const res = await create__Name__Action({ email: 'a@b.com' });
    expect(res.success).toBe(true);
    expect(updateTag).toHaveBeenCalledWith('__name__');
  });

  it('returns fieldErrors for invalid input', async () => {
    const res = await create__Name__Action({ email: 'bad' });
    expect(res.success).toBe(false);
  });
});
