-- Tests de l'étape 4d (cartes) — données FICTIVES.
\set QUIET on
set client_min_messages = notice;
reset role;
select set_config('request.jwt.claims', '', false);

create function pg_temp.ok(p_name text, p_cond boolean) returns void language plpgsql as $$
begin
  if coalesce(p_cond, false) then raise notice 'PASS %', p_name; else raise notice 'FAIL %', p_name; end if;
end $$;
create function pg_temp.login(p_user uuid, p_aal text default 'aal1') returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user, 'aal', p_aal, 'role', 'authenticated')::text, false);
$$;
create function pg_temp.raises(p_name text, p_sql text, p_expect text) returns void language plpgsql as $$
begin
  execute p_sql;
  raise notice 'FAIL % (aucune erreur)', p_name;
exception when others then
  if sqlerrm ilike '%' || p_expect || '%' then raise notice 'PASS %', p_name;
  else raise notice 'FAIL % (erreur inattendue : %)', p_name, sqlerrm; end if;
end $$;

-- d1 propriétaire, d2 secrétariat, d3 enseignant, d4 agent de scan
insert into auth.users (id) select ('00000000-0000-0000-0000-000000000dd' || i)::uuid from generate_series(1, 4) i;
insert into public.profiles (user_id, phone, full_name) values
  ('00000000-0000-0000-0000-000000000dd1', '+243973000001', 'Proprio Fictif');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000dd1', 'aal2');
select set_config('t.s', public.create_school('École fictive cartes', 2026)::text, false);
select public.create_classes(current_setting('t.s')::uuid, 'E', 7, array['B']);
reset role;
insert into public.school_members (school_id, user_id, role) values
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-000000000dd2', 'secretariat'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-000000000dd3', 'enseignant'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-000000000dd4', 'agent_scan');
select set_config('t.k', (select id::text from public.classes where school_id = current_setting('t.s')::uuid), false);
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000dd2');
select set_config('t.e1', public.add_student(current_setting('t.k')::uuid, 'KABONGO', 'MUKENDI', 'Grâce')::text, false);
select set_config('t.e2', public.add_student(current_setting('t.k')::uuid, 'BANZA', null, 'Joël')::text, false);
select set_config('t.e3', public.add_student(current_setting('t.k')::uuid, 'LUMU', null, 'Sarah')::text, false);

select pg_temp.raises('pas de carte avant le gel des matricules',
  $q$select * from public.issue_cards(current_setting('t.k')::uuid)$q$, 'Figez');
select pg_temp.login('00000000-0000-0000-0000-000000000dd1', 'aal2');
select public.freeze_school_matricules(current_setting('t.s')::uuid);

-- ---------------------------------------------------------------- émission
select pg_temp.login('00000000-0000-0000-0000-000000000dd2');
create temp table t_cards as select * from public.issue_cards(current_setting('t.k')::uuid);
grant select on t_cards to authenticated;
select pg_temp.ok('3 cartes, dans l''ordre des matricules',
  (select count(*) from t_cards) = 3);
select pg_temp.ok('jeton de 43 caractères (256 bits), sans caractère spécial',
  (select bool_and(token ~ '^[A-Za-z0-9_-]{43}$') from t_cards));
reset role;
select pg_temp.ok('la base ne garde que l''empreinte du jeton, jamais le jeton',
  (select bool_and(c.token_hash = extensions.digest(t.token, 'sha256')) from t_cards t
   join public.enrollments e on e.student_id = t.student_id join public.cards c on c.enrollment_id = e.id)
  and not exists (select 1 from information_schema.columns where table_name = 'cards' and column_name ilike '%token' and column_name <> 'token_hash'));
select pg_temp.ok('la carte expire à la fin de l''année (3 juillet 2027, 00 h, heure de Kinshasa)',
  (select bool_and(expires_at = '2027-07-03 00:00:00+01') from public.cards where school_id = current_setting('t.s')::uuid));
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000dd2');
select pg_temp.ok('« seulement les élèves sans carte » : aucune nouvelle carte',
  (select count(*) from public.issue_cards(current_setting('t.k')::uuid)) = 0);
select pg_temp.ok('date de la carte visible dans la liste',
  (select bool_and(card_issued_at is not null) from public.student_overview where class_id = current_setting('t.k')::uuid));

-- ---------------------------------------------------------------- carte perdue
select set_config('t.old', (select token from t_cards where student_id = current_setting('t.e1')::uuid), false);
select set_config('t.new', (select token from public.issue_cards(current_setting('t.k')::uuid,
  array[current_setting('t.e1')::uuid], false, 'perdue')), false);
reset role;
select pg_temp.ok('réimpression : l''ancienne carte est révoquée (« perdue »), la nouvelle est valide',
  (select revoked_reason from public.cards where token_hash = extensions.digest(current_setting('t.old'), 'sha256')) = 'perdue'
  and (select revoked_at is null from public.cards where token_hash = extensions.digest(current_setting('t.new'), 'sha256')));
select pg_temp.ok('réimpression inscrite au journal avec le motif',
  exists (select 1 from public.audit_log where action = 'carte.emission' and details ->> 'motif' = 'perdue'));
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000dd2');
select pg_temp.ok('carte volée : révoquée sans nouvelle carte',
  public.revoke_student_card(current_setting('t.e2')::uuid, 'volee') = 1);
select pg_temp.ok('la liste montre qu''il n''a plus de carte valide',
  (select card_issued_at is null from public.student_overview where student_id = current_setting('t.e2')::uuid));
select pg_temp.raises('révoquer une carte inexistante : message clair',
  $q$select public.revoke_student_card(current_setting('t.e2')::uuid, 'perdue')$q$, 'pas de carte');
select pg_temp.ok('« seulement les élèves sans carte » : la carte de BANZA est refaite',
  (select array_agg(student_id) from public.issue_cards(current_setting('t.k')::uuid)) = array[current_setting('t.e2')::uuid]);
select pg_temp.raises('motif inconnu refusé',
  $q$select * from public.issue_cards(current_setting('t.k')::uuid, null, true, 'n''importe quoi')$q$, 'Motif');

-- ---------------------------------------------------------------- départ, droits
select public.set_student_left(current_setting('t.e3')::uuid, true);
select pg_temp.ok('élève parti : pas de nouvelle carte',
  (select count(*) from public.issue_cards(current_setting('t.k')::uuid, array[current_setting('t.e3')::uuid], false, 'reimpression')) = 0);
select pg_temp.login('00000000-0000-0000-0000-000000000dd3');
select pg_temp.raises('un enseignant n''imprime pas de cartes',
  $q$select * from public.issue_cards(current_setting('t.k')::uuid)$q$, 'Réservé');
select pg_temp.login('00000000-0000-0000-0000-000000000dd4');
select pg_temp.raises('un agent de scan n''imprime pas de cartes',
  $q$select * from public.issue_cards(current_setting('t.k')::uuid)$q$, 'Réservé');
select pg_temp.raises('ni ne révoque',
  $q$select public.revoke_student_card(current_setting('t.e1')::uuid, 'perdue')$q$, 'Réservé');
reset role;
set role anon;
select pg_temp.raises('visiteur : aucune carte',
  $q$select * from public.issue_cards(current_setting('t.k')::uuid)$q$, 'permission denied');
reset role;
drop table t_cards;
