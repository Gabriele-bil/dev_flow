---
name: angular-http
description: "Loads data in Angular v22+ with resource(), httpResource() and HttpClient, including interceptors and loading/error states. Use when fetching data, integrating an API, or migrating Observables to signals."
---

# Angular HTTP & Data Fetching

## Purpose

Decide where HTTP lives and which API to use (`httpResource`, `resource`, `HttpClient`) in Angular v22 services and interceptors.

## When NOT to Use

- File matches no row of `steps/implement.md` → skill load decision matrix (no service, interceptor or API client touched).
- Store wiring around a service call (`rxMethod`, `tapResponse`) → `angular-state`.
- Form async validation rules → `angular-forms` (only the `validators/` placement rule lives here).

## Rules

- **No HTTP in components or `page.ts`** — `HttpClient` and `httpResource()` both live in `service.ts`. Flow: page → state → service → HTTP (`angular-architecture`).
- **`httpResource()`**: signal-driven GETs. Return `undefined` from the request fn to skip the call.
- **`HttpClient`**: mutations (POST/PUT/PATCH/DELETE) and RxJS pipelines. Never `httpResource` for mutations.
- **`HttpClient.query(url, body)`** (22.3+): HTTP `QUERY` — safe, idempotent read whose filters travel in the body (search too large or structured for a URL). Only when the backend, proxies and CORS (`Access-Control-Allow-Methods`) accept `QUERY`; else POST to a search endpoint.
- **`resource()`**: non-HTTP async work.
- **`@Service()`** for root singletons, instead of `@Injectable({ providedIn: 'root' })`.
- **Interceptors**: functional `HttpInterceptorFn` + `provideHttpClient(withInterceptors([...]))`; `inject()` at top of the interceptor, never inside `catchError`.
- **Upload progress**: `withXhr()` + `reportUploadProgress: true` (fetch backend throws). Not in SSR apps.
- **Errors**: `catchError` inside inner `switchMap` stream; map errors to typed domain errors in the service.

Detail + examples (placement, API table, interceptor, upload, testing): [references/http-patterns.md](references/http-patterns.md). Skeletons: `assets/http-resource.ts`, `assets/interceptor.ts`. Lint: `bash "${DEVFLOW_PLUGIN_ROOT}/adapters/angular/skills/angular-http/scripts/check-http.sh" <paths>`. Check current docs with Context7 before writing `httpResource`/`resource` options.

## I/O Reference

|            |                                                                   |
| ---------- | ----------------------------------------------------------------- |
| Reads      | Active HTTP/service/interceptor files, `${DEVFLOW_PLUGIN_ROOT}/adapters/angular/ADAPTER.md`, `references/http-patterns.md`, `assets/http-resource.ts`, `assets/interceptor.ts` |
| Runs       | `${DEVFLOW_PLUGIN_ROOT}/adapters/angular/skills/angular-http/scripts/check-http.sh` |
| Writes     | New or refactored Angular HTTP services and interceptors          |
| Invoked by | `devflow.implement`, `devflow.beautify`                           |
