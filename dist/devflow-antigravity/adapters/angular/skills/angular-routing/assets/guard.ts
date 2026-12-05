import { inject } from '@angular/core';
import { CanMatchFn, Router } from '@angular/router';

export const __name__Guard: CanMatchFn = () => {
  const router = inject(Router);
  const allowed = true; // replace with store/session check
  return allowed || router.createUrlTree(['/login']);
};
