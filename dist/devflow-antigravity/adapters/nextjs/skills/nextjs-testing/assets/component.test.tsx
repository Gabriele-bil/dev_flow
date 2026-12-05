import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { __Name__Interactive } from './__name__';

describe('__Name__Interactive', () => {
  it('increments count on button click', async () => {
    const user = userEvent.setup();
    render(<__Name__Interactive initialCount={0} />);
    await user.click(screen.getByRole('button', { name: /count/i }));
    expect(screen.getByRole('button')).toHaveTextContent('Count: 1');
  });
});
