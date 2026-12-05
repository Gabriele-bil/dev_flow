import { computed, inject } from '@angular/core';
import { tapResponse } from '@ngrx/operators';
import { patchState, signalStore, withComputed, withMethods, withProps, withState } from '@ngrx/signals';
import { rxMethod } from '@ngrx/signals/rxjs-interop';
import { pipe, switchMap, tap } from 'rxjs';
import { __Name__Service } from './service';

export interface __Name__State {
  items: unknown[];
  loading: boolean;
  error: string | null;
}

const initialState: __Name__State = {
  items: [],
  loading: false,
  error: null,
};

export const __Name__Store = signalStore(
  withState(initialState),
  withProps(() => ({ service: inject(__Name__Service) })),
  withComputed(({ items }) => ({
    total: computed(() => items().length),
  })),
  withMethods((store) => ({
    load: rxMethod<void>(
      pipe(
        tap(() => patchState(store, { loading: true, error: null })),
        switchMap(() =>
          store.service.create({} as never).pipe(
            tapResponse({
              next: (item) => patchState(store, { items: [...store.items(), item], loading: false }),
              error: (err: unknown) =>
                patchState(store, {
                  loading: false,
                  error: err instanceof Error ? err.message : 'Load failed',
                }),
            }),
          ),
        ),
      ),
    ),
  })),
);
