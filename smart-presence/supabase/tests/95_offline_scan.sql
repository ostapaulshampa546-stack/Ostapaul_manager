-- Tests de l'étape 5b (scan sans internet) — données FICTIVES.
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
create function pg_temp.sync(p_phone_now timestamptz, p_scans jsonb) returns jsonb language sql as $$
  select public.sync_offline_scans(current_setting('t.s')::uuid, 'telephone-portail', p_phone_now, p_scans) $$;
create function pg_temp.item(p_id text, p_token text, p_at timestamptz) returns jsonb language sql as $$
  select jsonb_build_object('id', p_id, 'token', p_token, 'at', p_at) $$;

-- b1 propriétaire, b2 agent de scan, b3 enseignant, b4 secrétariat
insert into auth.users (id) select ('00000000-0000-0000-0000-0000000bb00' || i)::uuid from generate_series(1, 4) i;
insert into public.profiles (user_id, phone, full_name) values ('00000000-0000-0000-0000-0000000bb001', '+243977000001', 'Proprio Fictif');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000bb001', 'aal2');
select set_config('t.s', public.create_school('École fictive hors ligne', 2026)::text, false);
select public.create_classes(current_setting('t.s')::uuid, 'P', 4, array['B']);
reset role;
insert into public.school_members (school_id, user_id, role) values
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000bb002', 'agent_scan'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000bb003', 'enseignant'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000bb004', 'secretariat');
select set_config('t.k', (select id::text from public.classes where school_id = current_setting('t.s')::uuid), false);
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000bb004');
select set_config('t.e1', public.add_student(current_setting('t.k')::uuid, 'ILUNGA', null, 'Marie')::text, false);
select set_config('t.e2', public.add_student(current_setting('t.k')::uuid, 'TSHIBANDA', null, 'Jean')::text, false);
select pg_temp.login('00000000-0000-0000-0000-0000000bb001', 'aal2');
select public.freeze_school_matricules(current_setting('t.s')::uuid);
select pg_temp.login('00000000-0000-0000-0000-0000000bb004');
create temp table t_cards as select * from public.issue_cards(current_setting('t.k')::uuid);
select set_config('t.c1', (select token from t_cards where student_id = current_setting('t.e1')::uuid), false);
select set_config('t.c2', (select token from t_cards where student_id = current_setting('t.e2')::uuid), false);

-- ---------------------------------------------------------------- liste pour le téléphone
select pg_temp.login('00000000-0000-0000-0000-0000000bb002');
create temp table t_roster as select * from public.scan_roster(current_setting('t.s')::uuid);
select pg_temp.ok('liste : 2 cartes valides, avec nom, classe et matricule',
  (select count(*) from t_roster) = 2 and exists (select 1 from t_roster where last_name = 'ILUNGA' and level = 4 and matricule like '4PB-%'));
select pg_temp.ok('le téléphone trouve l''élève avec l''empreinte du code (SHA-256), jamais le code lui-même',
  (select last_name from t_roster where card_hash = encode(extensions.digest(current_setting('t.c1'), 'sha256'), 'hex')) = 'ILUNGA'
  and not exists (select 1 from t_roster where card_hash = current_setting('t.c1')));
select pg_temp.ok('aucune photo dans la liste',
  not exists (select 1 from information_schema.routines r where r.routine_name = 'scan_roster' and r.routine_definition ilike '%photo%'));
select pg_temp.login('00000000-0000-0000-0000-0000000bb003');
select pg_temp.raises('un enseignant ne télécharge pas la liste',
  $q$select * from public.scan_roster(current_setting('t.s')::uuid)$q$, 'Réservé');
reset role;
select pg_temp.ok('téléchargement inscrit au journal',
  exists (select 1 from public.audit_log where action = 'scan.liste' and actor_id = '00000000-0000-0000-0000-0000000bb002'));

-- ---------------------------------------------------------------- envoi
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000bb002');
-- le téléphone retarde de 10 minutes : il croit qu'il est (now - 10 min)
select set_config('t.r', pg_temp.sync(now() - interval '10 minutes', jsonb_build_array(
  pg_temp.item('11111111-1111-1111-1111-111111111111', current_setting('t.c1'), now() - interval '40 minutes'),
  pg_temp.item('22222222-2222-2222-2222-222222222222', 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', now() - interval '30 minutes')
))::text, false);
select pg_temp.ok('envoi : un résultat par scan, avec l''identifiant du téléphone',
  jsonb_array_length(current_setting('t.r')::jsonb) = 2
  and (current_setting('t.r')::jsonb -> 0 ->> 'id') = '11111111-1111-1111-1111-111111111111'
  and (current_setting('t.r')::jsonb -> 0 ->> 'result') in ('present', 'retard')
  and (current_setting('t.r')::jsonb -> 1 ->> 'result') = 'carte_inconnue');
select pg_temp.ok('pas de chemin de photo renvoyé', not (current_setting('t.r')::jsonb -> 0 ? 'photo_path'));
reset role;
select pg_temp.ok('heure corrigée : le téléphone retardait de 10 min → scan noté il y a 30 min, source « hors ligne »',
  (select abs(extract(epoch from (scanned_at - (now() - interval '30 minutes')))) < 5 and source = 'hors_ligne'
   from public.attendance a join public.enrollments e on e.id = a.enrollment_id where e.student_id = current_setting('t.e1')::uuid));
select pg_temp.ok('les tentatives sont notées « hors ligne »',
  (select count(*) from public.scan_events where school_id = current_setting('t.s')::uuid and offline) = 2);
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000bb002');
select pg_temp.ok('même scan renvoyé (connexion coupée pendant l''envoi) : même réponse, compté une seule fois',
  (pg_temp.sync(now(), jsonb_build_array(pg_temp.item('11111111-1111-1111-1111-111111111111', current_setting('t.c1'), now()))) -> 0 ->> 'result')
  = (current_setting('t.r')::jsonb -> 0 ->> 'result'));
reset role;
select pg_temp.ok('   toujours 2 tentatives notées', (select count(*) from public.scan_events where school_id = current_setting('t.s')::uuid and offline) = 2);

-- carte annulée pendant que le téléphone était sans internet
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000bb004');
select public.revoke_student_card(current_setting('t.e2')::uuid, 'volee');
select pg_temp.login('00000000-0000-0000-0000-0000000bb002');
select set_config('t.r', pg_temp.sync(now(), jsonb_build_array(
  pg_temp.item('33333333-3333-3333-3333-333333333333', current_setting('t.c2'), now()),
  pg_temp.item('44444444-4444-4444-4444-444444444444', current_setting('t.c2'), now() - interval '5 days'),
  pg_temp.item('55555555-5555-5555-5555-555555555555', current_setting('t.c2'), now() + interval '1 hour'),
  jsonb_build_object('id', 'pas-un-uuid', 'token', 'x', 'at', 'hier')
))::text, false);
select pg_temp.ok('carte annulée avant le scan : signalée à l''envoi avec le nom et le motif',
  (select r ->> 'result' = 'carte_revoquee' and r ->> 'last_name' = 'TSHIBANDA' and r ->> 'revoked_reason' = 'volee'
   from (select current_setting('t.r')::jsonb -> 0 r) x));
select pg_temp.ok('scan de plus de 3 jours : refusé', (current_setting('t.r')::jsonb -> 1) ? 'refus');
select pg_temp.ok('heure dans le futur : refusée', (current_setting('t.r')::jsonb -> 2) ? 'refus');
select pg_temp.ok('scan illisible : refusé sans tout bloquer', (current_setting('t.r')::jsonb -> 3 ->> 'refus') = 'Scan illisible');
select pg_temp.ok('la liste suivante ne contient plus la carte annulée',
  (select count(*) from public.scan_roster(current_setting('t.s')::uuid)) = 1);

-- ---------------------------------------------------------------- droits et limites
select pg_temp.raises('plus de 200 scans par envoi : refusé',
  $q$select pg_temp.sync(now(), (select jsonb_agg(pg_temp.item(gen_random_uuid()::text, 'x', now())) from generate_series(1, 201)))$q$, '200 scans');
select pg_temp.raises('appareil au nom bizarre refusé',
  $q$select public.sync_offline_scans(current_setting('t.s')::uuid, '<x>', now(), '[]')$q$, 'Appareil');
select pg_temp.login('00000000-0000-0000-0000-0000000bb003');
select pg_temp.raises('un enseignant n''envoie pas de scans',
  $q$select pg_temp.sync(now(), '[]')$q$, 'Réservé');
reset role;
set role anon;
select pg_temp.raises('visiteur : rien', $q$select public.scan_roster(current_setting('t.s')::uuid)$q$, 'permission denied');
reset role;
drop table t_cards; drop table t_roster;
