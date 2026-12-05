import { HttpClient, httpResource } from '@angular/common/http';
import { Injectable, Signal, inject } from '@angular/core';
import { Observable } from 'rxjs';

export interface __Name__Dto {
  id: string;
}

@Injectable({ providedIn: 'root' })
export class __Name__Service {
  private readonly http = inject(HttpClient);

  listResource(query: Signal<string | undefined>) {
    return httpResource<__Name__Dto[]>(() => {
      const q = query();
      return q ? `/api/__name__?q=${encodeURIComponent(q)}` : undefined;
    });
  }

  create(payload: Omit<__Name__Dto, 'id'>): Observable<__Name__Dto> {
    return this.http.post<__Name__Dto>('/api/__name__', payload);
  }
}
