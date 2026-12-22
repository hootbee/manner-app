-- ADR 0012 §3: append-only purchases and equips, synced like attempts.

create table public.purchases (
  id         uuid primary key,
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  item_id    text not null check (char_length(item_id) between 1 and 100),
  price      int  not null check (price between 0 and 100000),  -- price when bought; negative would create coins
  created_at timestamptz not null default now()  -- pull cursor only
);
create index purchases_user_created_idx on public.purchases (user_id, created_at, id);

create table public.equips (
  id          uuid primary key,
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  slot        text not null check (char_length(slot) between 1 and 100),  -- key chosen by the app, e.g. 'mongmong:hat'
  item_id     text not null check (char_length(item_id) between 1 and 100),
  equipped_at timestamptz not null,  -- device time, picks the latest equip. No range check: a wrong clock must not block sync
  created_at  timestamptz not null default now()  -- pull cursor only
);
create index equips_user_created_idx on public.equips (user_id, created_at, id);

alter table public.purchases enable row level security;
revoke all on public.purchases from anon, authenticated;
grant select on public.purchases to authenticated;
grant insert (id, item_id, price) on public.purchases to authenticated;
create policy purchases_select_own on public.purchases
  for select to authenticated using ((select auth.uid()) = user_id);
create policy purchases_insert_own on public.purchases
  for insert to authenticated with check ((select auth.uid()) = user_id);

alter table public.equips enable row level security;
revoke all on public.equips from anon, authenticated;
grant select on public.equips to authenticated;
grant insert (id, slot, item_id, equipped_at) on public.equips to authenticated;
create policy equips_select_own on public.equips
  for select to authenticated using ((select auth.uid()) = user_id);
create policy equips_insert_own on public.equips
  for insert to authenticated with check ((select auth.uid()) = user_id);
-- No update/delete policy or grant. Rows go away only via the auth.users cascade.
