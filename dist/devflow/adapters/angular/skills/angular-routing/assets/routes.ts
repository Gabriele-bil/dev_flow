import { Routes } from '@angular/router';

export const __name__Routes: Routes = [
  {
    path: '',
    loadComponent: () => import('./page').then((m) => m.__Name__Page),
  },
];
