import { HttpInterceptorFn } from '@angular/common/http';
import { inject } from '@angular/core';
import { catchError, throwError } from 'rxjs';

export const __name__Interceptor: HttpInterceptorFn = (req, next) => {
  const tokenProvider = inject(AuthTokenStore);
  const authReq = req.clone({
    setHeaders: { Authorization: `Bearer ${tokenProvider.token()}` },
  });

  return next(authReq).pipe(
    catchError((err) => throwError(() => err)),
  );
};
