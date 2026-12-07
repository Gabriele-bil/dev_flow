import { Test } from '@nestjs/testing';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { __Name__Service } from './__name__.service';

describe('__Name__Service', () => {
  let service: __Name__Service;
  const repoMock = { find: vi.fn() };

  beforeEach(async () => {
    vi.clearAllMocks();
    const module = await Test.createTestingModule({
      providers: [
        __Name__Service,
        { provide: '__Name__Repository', useValue: repoMock },
      ],
    }).compile();
    service = module.get(__Name__Service);
  });

  it('delegates findAll to repository mock', async () => {
    repoMock.find.mockResolvedValue([]);
    await expect(service.findAll()).resolves.toEqual([]);
  });
});
