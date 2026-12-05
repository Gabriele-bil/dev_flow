# Supabase SQL & Rollout Conventions (`flutter-supabase-migrations`)

Extracted SQL conventions and destructive-change rollout steps for Supabase migrations.

## SQL Conventions

- `public` schema, `snake_case`, plural table names, `id uuid primary key default gen_random_uuid()`.
- Include `created_at` and `updated_at` (`timestamptz not null default now()`), updated by trigger.
- Foreign keys: `<entity>_id references public.<table>(id)` with explicit `on delete`; index every lookup and join column.
- Every app table enables RLS (`alter table public.<table> enable row level security;`) and defines `<table>_<action>` policies scoped to `(select auth.uid())`.

## Destructive Changes & Drift Recovery

- Split `drop column`, type rewrites, and un-backfilled `not null` across three phases: (1) additive/backfill migration, (2) Flutter app rollout, (3) cleanup migration. Document rollback before `db push`.
- Drift recovery: `supabase migration list` → inspect delta → `supabase db pull` (using Docker); reserve `supabase migration repair <version> --status applied|reverted` strictly for history realignment.
