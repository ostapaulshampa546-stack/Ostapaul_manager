-- Tests de l'étape 5c (appel en classe) — données FICTIVES.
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
create function pg_temp.today() returns date language sql as $$ select (now() at time zone 'Africa/Kinshasa')::date $$;
create function pg_temp.scan(p_token text) returns text language sql as $$
  select public.scan_card(current_setting('t.s')::uuid, p_token, 'telephone-classe', current_setting('t.k')::uuid) ->> 'result' $$;
create function pg_temp.status_of(p_student text) returns text language sql as $$
  select status from public.class_day_table(current_setting('t.k')::uuid, pg_temp.today()) where student_id = p_student::uuid $$;

-- d1 propriétaire, d2 secrétariat, d3 enseignant de 6A, d4 enseignant de 6B, d5 agent de scan
insert into auth.users (id) select ('00000000-0000-0000-0000-0000000dd10' || i)::uuid from generate_series(1, 5) i;
insert into public.profiles (user_id, phone, full_name) values ('00000000-0000-0000-0000-0000000dd101', '+243979000001', 'Proprio Fictif');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000dd101', 'aal2');
select set_config('t.s', public.create_school('École fictive appel', 2026)::text, false);
select public.create_classes(current_setting('t.s')::uuid, 'P', 6, array['A', 'B']);
reset role;
select set_config('t.k', (select id::text from public.classes where school_id = current_setting('t.s')::uuid and section = 'A'), false);
select set_config('t.k2', (select id::text from public.classes where school_id = current_setting('t.s')::uuid and section = 'B'), false);
insert into public.school_members (school_id, user_id, role) values
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000dd102', 'secretariat'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000dd103', 'enseignant'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000dd104', 'enseignant'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000dd105', 'agent_scan');
insert into public.class_teachers (class_id, user_id) values
  (current_setting('t.k')::uuid, '00000000-0000-0000-0000-0000000dd103'),
  (current_setting('t.k2')::uuid, '00000000-0000-0000-0000-0000000dd104');
-- heure de retard 00:00 : à l'entrée, tout scan serait « retard »
update public.schools set late_time = '00:00' where id = current_setting('t.s')::uuid;
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000dd102');
select set_config('t.e1', public.add_student(current_setting('t.k')::uuid, 'BANZA', null, 'Ruth')::text, false);
select set_config('t.e2', public.add_student(current_setting('t.k')::uuid, 'KALONJI', null, 'Elie')::text, false);
select set_config('t.e3', public.add_student(current_setting('t.k')::uuid, 'MWAMBA', null, 'Léa')::text, false);
select set_config('t.e4', public.add_student(current_setting('t.k2')::uuid, 'TSHALA', null, 'Noé')::text, false);
select pg_temp.login('00000000-0000-0000-0000-0000000dd101', 'aal2');
select public.freeze_school_matricules(current_setting('t.s')::uuid);
select pg_temp.login('00000000-0000-0000-0000-0000000dd102');
create temp table t_cards as select * from public.issue_cards(current_setting('t.k')::uuid)
  union all select * from public.issue_cards(current_setting('t.k2')::uuid);
select set_config('t.c1', (select token from t_cards where student_id = current_setting('t.e1')::uuid), false);
select set_config('t.c2', (select token from t_cards where student_id = current_setting('t.e2')::uuid), false);
select set_config('t.c3', (select token from t_cards where student_id = current_setting('t.e3')::uuid), false);
select set_config('t.c4', (select token from t_cards where student_id = current_setting('t.e4')::uuid), false);

-- ---------------------------------------------------------------- réglage
select pg_temp.raises('le secrétariat ne change pas le mode',
  $q$select public.set_scan_mode(current_setting('t.s')::uuid, 'classe')$q$, 'Réservé');
select pg_temp.login('00000000-0000-0000-0000-0000000dd103');
select pg_temp.raises('à l''entrée : pas de fin d''appel',
  $q$select public.close_roll_call(current_setting('t.k')::uuid)$q$, 'entrée');
select pg_temp.login('00000000-0000-0000-0000-0000000dd101', 'aal2');
select public.set_scan_mode(current_setting('t.s')::uuid, 'classe');
select pg_temp.raises('mode inconnu refusé', $q$select public.set_scan_mode(current_setting('t.s')::uuid, 'cour')$q$, 'Mode');

-- ---------------------------------------------------------------- l'appel par l'enseignant
select pg_temp.login('00000000-0000-0000-0000-0000000dd103');
select pg_temp.ok('l''enseignant fait l''appel de sa classe : présent, même après l''heure de retard', pg_temp.scan(current_setting('t.c1')) = 'present');
select pg_temp.ok('pendant l''appel, les non-scannés sont « pas encore arrivés »', pg_temp.status_of(current_setting('t.e2')) = 'pas_encore');
select pg_temp.raises('élève d''une autre classe : refusé, avec sa classe',
  $q$select pg_temp.scan(current_setting('t.c4'))$q$, 'autre classe (6PB)');
reset role;
select pg_temp.ok('   et rien n''est enregistré pour lui',
  not exists (select 1 from public.attendance a join public.enrollments e on e.id = a.enrollment_id where e.student_id = current_setting('t.e4')::uuid));
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000dd103');
select pg_temp.raises('l''enseignant ne scanne pas sans classe (toute l''école)',
  $q$select public.scan_card(current_setting('t.s')::uuid, current_setting('t.c2'), 'telephone-classe')$q$, 'Réservé');
select pg_temp.raises('ni pour la classe d''un collègue',
  $q$select public.scan_card(current_setting('t.s')::uuid, current_setting('t.c4'), 'telephone-classe', current_setting('t.k2')::uuid)$q$, 'Réservé');
select pg_temp.ok('l''enseignant reçoit la liste de SA classe pour le mode sans internet',
  (select count(*) from public.scan_roster(current_setting('t.s')::uuid, current_setting('t.k')::uuid)) = 3);
select pg_temp.raises('mais pas celle de toute l''école',
  $q$select * from public.scan_roster(current_setting('t.s')::uuid)$q$, 'Réservé');
-- un scan hors connexion fait pendant l'appel (avant la fin)
select set_config('t.r', public.sync_offline_scans(current_setting('t.s')::uuid, 'telephone-classe', now(), jsonb_build_array(
  jsonb_build_object('id', gen_random_uuid(), 'token', current_setting('t.c2'), 'at', now()),
  jsonb_build_object('id', gen_random_uuid(), 'token', current_setting('t.c4'), 'at', now())), current_setting('t.k')::uuid)::text, false);
select pg_temp.ok('sans internet pendant l''appel : présent ; élève d''une autre classe refusé sans bloquer l''envoi',
  (current_setting('t.r')::jsonb -> 0 ->> 'result') = 'present'
  and (current_setting('t.r')::jsonb -> 1 ->> 'refus') like '%autre classe%');

-- ---------------------------------------------------------------- fin de l'appel
select pg_temp.ok('fin de l''appel : 1 absent (MWAMBA)', public.close_roll_call(current_setting('t.k')::uuid) = 1);
select pg_temp.ok('les non-scannés deviennent absents', pg_temp.status_of(current_setting('t.e3')) = 'absent');
select pg_temp.raises('pas deux fins d''appel le même jour',
  $q$select public.close_roll_call(current_setting('t.k')::uuid)$q$, 'déjà terminé');
select pg_temp.login('00000000-0000-0000-0000-0000000dd105');
select pg_temp.ok('arrivé après la fin de l''appel : retard (scanné par l''agent)', pg_temp.scan(current_setting('t.c3')) = 'retard');
select pg_temp.ok('l''agent voit le tableau en mode « en classe » (pour faire l''appel)',
  pg_temp.status_of(current_setting('t.e3')) = 'retard');
select pg_temp.login('00000000-0000-0000-0000-0000000dd104');
select pg_temp.raises('un enseignant ne termine pas l''appel d''une autre classe',
  $q$select public.close_roll_call(current_setting('t.k')::uuid)$q$, 'Réservé');
select pg_temp.ok('6PB sans fin d''appel : TSHALA « pas encore arrivé » (vu par son enseignant)',
  (select status from public.class_day_table(current_setting('t.k2')::uuid, pg_temp.today())) = 'pas_encore');
select pg_temp.raises('l''enseignant de 6PB écrit un motif seulement après la fin de l''appel',
  $q$select public.set_attendance_reason(current_setting('t.k2')::uuid, current_setting('t.e4')::uuid, pg_temp.today(), 'Malade')$q$, 'pas encore compté absent');
select pg_temp.login('00000000-0000-0000-0000-0000000dd103');
select public.set_attendance_reason(current_setting('t.k')::uuid, current_setting('t.e3')::uuid, pg_temp.today(), 'Bus en panne');
select pg_temp.ok('l''enseignant de 6PA écrit le motif du retard',
  (select reason from public.class_day_table(current_setting('t.k')::uuid, pg_temp.today()) where student_id = current_setting('t.e3')::uuid) = 'Bus en panne');
reset role;
select pg_temp.ok('fin de l''appel au journal', exists (select 1 from public.audit_log where action = 'appel.fin'
  and school_id = current_setting('t.s')::uuid and (details ->> 'absents')::int = 1));
-- liste des classes à appeler
select pg_temp.login('00000000-0000-0000-0000-0000000dd103');
select pg_temp.ok('l''enseignant voit seulement SA classe à appeler, avec l''avancement',
  (select count(*) from public.roll_call_classes(current_setting('t.s')::uuid)) = 1
  and (select students = 3 and scanned = 3 and closed_at is not null
       from public.roll_call_classes(current_setting('t.s')::uuid)));
select pg_temp.login('00000000-0000-0000-0000-0000000dd105');
select pg_temp.ok('l''agent voit toutes les classes à appeler',
  (select count(*) from public.roll_call_classes(current_setting('t.s')::uuid)) = 2);
select pg_temp.login('00000000-0000-0000-0000-0000000dd101', 'aal2');
select public.set_scan_mode(current_setting('t.s')::uuid, 'entree');
select pg_temp.ok('à l''entrée : aucune classe à appeler',
  not exists (select 1 from public.roll_call_classes(current_setting('t.s')::uuid)));
select pg_temp.ok('changement de mode au journal', exists (select 1 from public.audit_log where action = 'ecole.mode_scan'
  and school_id = current_setting('t.s')::uuid and details ->> 'apres' = 'entree'));
select pg_temp.login('00000000-0000-0000-0000-0000000dd199');
select pg_temp.raises('une personne d''une autre école : rien',
  $q$select * from public.roll_call_classes(current_setting('t.s')::uuid)$q$, 'inconnue');
set role anon;
select pg_temp.raises('visiteur : rien', $q$select public.close_roll_call(current_setting('t.k')::uuid)$q$, 'permission denied');
reset role;
drop table t_cards;
