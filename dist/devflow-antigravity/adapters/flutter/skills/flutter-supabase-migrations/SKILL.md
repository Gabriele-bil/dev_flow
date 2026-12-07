---
name: flutter-supabase-migrations
description: "Creates, reviews and applies Supabase database migrations, covering remote schema changes, migration drift, RLS updates and safe production rollout. Use when the database schema changes."
---

# Skill: Supabase Migrations (Flutter apps)

## Purpose

Migration files as the single source of schema truth: create, write, push, recover drift, RLS on every table. Supabase-backed apps only.

## When NOT to Use

- File matches no row of `steps/implement.md` → skill load decision matrix
- App does not use Supabase
- Dart-side queries, datasources, repositories → `flutter-supabase`

## Golden Rules

1. Never edit a migration already applied remotely; every change is a new file.
2. No manual schema edits in Studio for shared/production projects.
3. Push migrations before merging Flutter code that depends on them.
4. RLS enabled + explicit policies on every app table.
5. Additive by default; destructive changes only as a planned, reversible sequence.

## Flow

Run via `scripts/migration.sh`:

1. `bash "${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-supabase-migrations/scripts/migration.sh" new <snake_case_name>`
2. Write `supabase/migrations/<timestamp>_<name>.sql` from `assets/migration.sql` (types → tables → indexes → functions → RLS + policies).
3. `bash "${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-supabase-migrations/scripts/migration.sh" check supabase/migrations` (verifies `enable row level security` on every created table).
4. `bash "${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-supabase-migrations/scripts/migration.sh" push` (runs `--dry-run` before push).

SQL conventions & destructive rollout rules: [references/sql-conventions.md](references/sql-conventions.md). **Drift:** `supabase migration list` → `supabase db pull`; `supabase migration repair <version> --status applied|reverted` only realigns history.

## After Push

Align Flutter layers bottom-up: entities/DTOs (`flutter-models`) → datasource + repository (`flutter-supabase`) → providers (`flutter-riverpod`) → tests + seed fixtures.

## Checklist

- [ ] Migration created via `supabase migration new`
- [ ] RLS enabled, policies created/updated
- [ ] `supabase migration list` clean; `supabase db push` succeeded
- [ ] Flutter data/domain/state layers match schema

## I/O Reference

| | |
| --- | --- |
| Trigger | `steps/implement.md` matrix row: `supabase/migrations/*.sql` |
| Reads | `supabase/migrations/` (history), `devflow/context/constitution.md` (DB conventions), `references/sql-conventions.md`, `assets/migration.sql` |
| Runs | `${DEVFLOW_PLUGIN_ROOT}/adapters/flutter/skills/flutter-supabase-migrations/scripts/migration.sh` (`new`, `check`, `push`) |
| Invoked by | `devflow.plan` (Supabase Schema section), `devflow.implement` (before datasource code) |
| Related skills | `flutter-supabase` |
