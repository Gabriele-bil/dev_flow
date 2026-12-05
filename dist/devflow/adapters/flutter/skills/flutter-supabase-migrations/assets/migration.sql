-- Migration: create __table__
create table if not exists public.__table__ (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists __table___owner_id_idx on public.__table__ (owner_id);

alter table public.__table__ enable row level security;

create policy "__table___select" on public.__table__
  for select using ((select auth.uid()) = owner_id);

create policy "__table___insert" on public.__table__
  for insert with check ((select auth.uid()) = owner_id);
