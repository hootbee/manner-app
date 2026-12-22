-- ADR 0012 §3: append-only purchases and equips, own rows only, cascade on user delete.
begin;
select plan(39);

insert into auth.users (id) values
  ('aaaaaaaa-0000-4000-8000-000000000000'),  -- A
  ('bbbbbbbb-0000-4000-8000-000000000000');  -- B

select ok((select relrowsecurity from pg_class where oid = 'public.purchases'::regclass), 'purchases: RLS on');
select ok((select relrowsecurity from pg_class where oid = 'public.equips'::regclass), 'equips: RLS on');

-- A
set local role authenticated;
set local request.jwt.claims = '{"sub":"aaaaaaaa-0000-4000-8000-000000000000","role":"authenticated"}';

select lives_ok($$ insert into public.purchases (id, item_id, price)
  values ('00000000-0000-4000-8000-000000000001', 'hat-beret', 80)
  on conflict (id) do nothing $$, 'purchases: A inserts own row');
select lives_ok($$ insert into public.purchases (id, item_id, price)
  values ('00000000-0000-4000-8000-000000000001', 'hat-beret', 80)
  on conflict (id) do nothing $$, 'purchases: same id again is no error');
select is((select count(*) from public.purchases), 1::bigint, 'purchases: one row');
select throws_ok($$ insert into public.purchases (id, user_id, item_id, price)
  values (gen_random_uuid(), 'bbbbbbbb-0000-4000-8000-000000000000', 'hat-beret', 80) $$,
  '42501', 'permission denied for table purchases', 'purchases: cannot set user_id');
select throws_ok($$ insert into public.purchases (id, item_id, price, created_at)
  values (gen_random_uuid(), 'hat-beret', 80, now()) $$, '42501', null, 'purchases: cannot set created_at');
select throws_ok($$ update public.purchases set price = 0 $$, '42501', null, 'purchases: no update');
select throws_ok($$ delete from public.purchases $$, '42501', null, 'purchases: no delete');
-- A negative price would create coins.
select throws_ok($$ insert into public.purchases (id, item_id, price)
  values (gen_random_uuid(), 'hat-beret', -1) $$, '23514', null, 'purchases: negative price');
select throws_ok($$ insert into public.purchases (id, item_id, price)
  values (gen_random_uuid(), 'hat-beret', 100001) $$, '23514', null, 'purchases: price over the limit');
select throws_ok($$ insert into public.purchases (id, item_id, price)
  values (gen_random_uuid(), '', 80) $$, '23514', null, 'purchases: empty item_id');

select lives_ok($$ insert into public.equips (id, slot, item_id, equipped_at)
  values ('00000000-0000-4000-8000-000000000002', 'mongmong:hat', 'hat-beret', '2026-12-23T00:00:00.123456Z')
  on conflict (id) do nothing $$, 'equips: A inserts own row');
select lives_ok($$ insert into public.equips (id, slot, item_id, equipped_at)
  values ('00000000-0000-4000-8000-000000000002', 'mongmong:hat', 'hat-beret', '2026-12-23T00:00:00.123456Z')
  on conflict (id) do nothing $$, 'equips: same id again is no error');
select is((select count(*) from public.equips), 1::bigint, 'equips: one row');
select throws_ok($$ insert into public.equips (id, user_id, slot, item_id, equipped_at)
  values (gen_random_uuid(), 'bbbbbbbb-0000-4000-8000-000000000000', 'hat', 'hat-beret', now()) $$,
  '42501', 'permission denied for table equips', 'equips: cannot set user_id');
select throws_ok($$ insert into public.equips (id, slot, item_id, equipped_at, created_at)
  values (gen_random_uuid(), 'hat', 'hat-beret', now(), now()) $$, '42501', null, 'equips: cannot set created_at');
select throws_ok($$ update public.equips set item_id = 'hat-none' $$, '42501', null, 'equips: no update');
select throws_ok($$ delete from public.equips $$, '42501', null, 'equips: no delete');
-- No range check: a wrong device clock must not block sync.
select lives_ok($$ insert into public.equips (id, slot, item_id, equipped_at)
  values (gen_random_uuid(), 'hat', 'hat-beret', '1970-01-01T00:00:00Z') $$, 'equips: any device time is accepted');
select throws_ok($$ insert into public.equips (id, slot, item_id, equipped_at)
  values (gen_random_uuid(), '', 'hat-beret', now()) $$, '23514', null, 'equips: empty slot');
select throws_ok($$ insert into public.equips (id, slot, item_id, equipped_at)
  values (gen_random_uuid(), 'hat', '', now()) $$, '23514', null, 'equips: empty item_id');

-- no sub: the insert policy rejects a null user_id
set local request.jwt.claims = '{"role":"authenticated"}';
select throws_ok($$ insert into public.purchases (id, item_id, price)
  values (gen_random_uuid(), 'hat-beret', 80) $$,
  '42501', 'new row violates row-level security policy for table "purchases"', 'purchases: insert policy needs uid');
select throws_ok($$ insert into public.equips (id, slot, item_id, equipped_at)
  values (gen_random_uuid(), 'hat', 'hat-beret', now()) $$,
  '42501', 'new row violates row-level security policy for table "equips"', 'equips: insert policy needs uid');

-- B
set local request.jwt.claims = '{"sub":"bbbbbbbb-0000-4000-8000-000000000000","role":"authenticated"}';
select lives_ok($$ insert into public.purchases (id, item_id, price)
  values ('00000000-0000-4000-8000-000000000001', 'hat-cap', 0)
  on conflict (id) do nothing $$, 'purchases: B reusing A''s id is ignored');
select throws_ok($$ insert into public.purchases (id, item_id, price)
  values ('00000000-0000-4000-8000-000000000001', 'hat-cap', 0)
  on conflict (id) do update set price = 0 $$, '42501', null, 'purchases: no do update');
select lives_ok($$ insert into public.equips (id, slot, item_id, equipped_at)
  values ('00000000-0000-4000-8000-000000000002', 'hat', 'hat-cap', now())
  on conflict (id) do nothing $$, 'equips: B reusing A''s id is ignored');
select throws_ok($$ insert into public.equips (id, slot, item_id, equipped_at)
  values ('00000000-0000-4000-8000-000000000002', 'hat', 'hat-cap', now())
  on conflict (id) do update set item_id = 'hat-cap' $$, '42501', null, 'equips: no do update');
select is((select count(*) from public.purchases), 0::bigint, 'purchases: B sees none of A');
select is((select count(*) from public.equips), 0::bigint, 'equips: B sees none of A');

-- anon
set local role anon;
select throws_ok($$ select * from public.purchases $$, '42501', null, 'purchases: anon cannot select');
select throws_ok($$ insert into public.purchases (id, item_id, price)
  values (gen_random_uuid(), 'hat-beret', 80) $$, '42501', null, 'purchases: anon cannot insert');
select throws_ok($$ select * from public.equips $$, '42501', null, 'equips: anon cannot select');
select throws_ok($$ insert into public.equips (id, slot, item_id, equipped_at)
  values (gen_random_uuid(), 'hat', 'hat-beret', now()) $$, '42501', null, 'equips: anon cannot insert');

-- delete A
reset role;
select is((select price from public.purchases where id = '00000000-0000-4000-8000-000000000001'), 80, 'purchases: A''s row unchanged by B');
select is((select item_id from public.equips where id = '00000000-0000-4000-8000-000000000002'), 'hat-beret', 'equips: A''s row unchanged by B');
select is((select equipped_at from public.equips where id = '00000000-0000-4000-8000-000000000002'),
  '2026-12-23T00:00:00.123456Z'::timestamptz, 'equips: equipped_at keeps microseconds');
delete from auth.users where id = 'aaaaaaaa-0000-4000-8000-000000000000';
select is((select count(*) from public.purchases), 0::bigint, 'purchases: cascade with user');
select is((select count(*) from public.equips), 0::bigint, 'equips: cascade with user');

select * from finish();
rollback;
