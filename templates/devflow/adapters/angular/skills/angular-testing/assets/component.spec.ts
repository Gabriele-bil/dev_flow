import { TestBed } from '@angular/core/testing';
import { describe, expect, it } from 'vitest';
import { __Name__Component } from './__name__.component';

describe('__Name__Component', () => {
  it('renders required title signal input', async () => {
    const fixture = TestBed.createComponent(__Name__Component);
    fixture.componentRef.setInput('title', 'Hello');
    await fixture.whenStable();
    expect(fixture.nativeElement.textContent).toContain('Hello');
  });
});
