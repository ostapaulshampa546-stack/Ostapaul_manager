-- Tests de l'étape 5a (scan) — données FICTIVES.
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
-- scan à une heure donnée (le cœur commun ; scan_card utilise l'heure du serveur)
create function pg_temp.scan_at(p_token text, p_at text) returns jsonb language sql security definer as $$
  select private.record_scan(current_setting('t.s')::uuid, p_token, p_at::timestamptz, 'appareil-test', false) $$;

-- a1 propriétaire, a2 agent de scan, a3 enseignant, a4 secrétariat, a5 agent d'une autre école
insert into auth.users (id) select ('00000000-0000-0000-0000-0000000aa00' || i)::uuid from generate_series(1, 5) i;
insert into public.profiles (user_id, phone, full_name) values
  ('00000000-0000-0000-0000-0000000aa001', '+243976000001', 'Proprio Fictif'),
  ('00000000-0000-0000-0000-0000000aa005', '+243976000005', 'Autre Proprio');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000aa001', 'aal2');
select set_config('t.s', public.create_school('École fictive scan', 2026)::text, false);
select public.create_classes(current_setting('t.s')::uuid, 'E', 7, array['B']);
select pg_temp.login('00000000-0000-0000-0000-0000000aa005', 'aal2');
select set_config('t.o', public.create_school('Autre école fictive', 2026)::text, false);
reset role;
insert into public.school_members (school_id, user_id, role) values
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000aa002', 'agent_scan'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000aa003', 'enseignant'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000aa004', 'secretariat');
select set_config('t.k', (select id::text from public.classes where school_id = current_setting('t.s')::uuid), false);
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000aa004');
select set_config('t.e1', public.add_student(current_setting('t.k')::uuid, 'KABONGO', 'MUKENDI', 'Grâce')::text, false);
select set_config('t.e2', public.add_student(current_setting('t.k')::uuid, 'LUMU', null, 'Sarah')::text, false);
select set_config('t.e3', public.add_student(current_setting('t.k')::uuid, 'MBUYI', null, 'Paul')::text, false);
select pg_temp.login('00000000-0000-0000-0000-0000000aa001', 'aal2');
select public.freeze_school_matricules(current_setting('t.s')::uuid);
select pg_temp.login('00000000-0000-0000-0000-0000000aa004');
create temp table t_cards as select * from public.issue_cards(current_setting('t.k')::uuid);
select set_config('t.c1', (select token from t_cards where student_id = current_setting('t.e1')::uuid), false);
select set_config('t.c2', (select token from t_cards where student_id = current_setting('t.e2')::uuid), false);
select set_config('t.c3', (select token from t_cards where student_id = current_setting('t.e3')::uuid), false);

-- ---------------------------------------------------------------- les six résultats
select pg_temp.login('00000000-0000-0000-0000-0000000aa002');
select set_config('t.r', pg_temp.scan_at(current_setting('t.c1'), '2026-12-08 07:30:59+01')::text, false);
select pg_temp.ok('1. présent : 07:30:59 (heure de Kinshasa)', (current_setting('t.r')::jsonb ->> 'result') = 'present');
select pg_temp.ok('   avec nom, classe et matricule pour l''agent',
  (select r ->> 'last_name' = 'KABONGO' and r ->> 'first_name' = 'Grâce' and r ->> 'level' = '7' and r ->> 'section' = 'B'
          and r ->> 'matricule' like '7EB-%' from (select current_setting('t.r')::jsonb r) x));
select pg_temp.ok('2. plus de « retard » : 07:31:00 → présent (avec son heure)', (pg_temp.scan_at(current_setting('t.c2'), '2026-12-08 07:31:00+01') ->> 'result') = 'present');
select set_config('t.r', pg_temp.scan_at(current_setting('t.c1'), '2026-12-08 07:45:00+01')::text, false);
select pg_temp.ok('3. déjà enregistré : 2e passage, on garde l''heure du 1er',
  (current_setting('t.r')::jsonb ->> 'result') = 'deja_enregistre'
  and (current_setting('t.r')::jsonb ->> 'first_at')::timestamptz = '2026-12-08 07:30:59+01'
  and (current_setting('t.r')::jsonb ->> 'status') = 'present');
select pg_temp.ok('4. carte inconnue (faux code)',
  (pg_temp.scan_at('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', '2026-12-08 07:40:00+01') ->> 'result') = 'carte_inconnue');
select pg_temp.ok('   n''importe quel texte : inconnue, sans erreur',
  (pg_temp.scan_at('https://exemple.invalid/?x=1', '2026-12-08 07:40:00+01') ->> 'result') = 'carte_inconnue');
select pg_temp.ok('   carte inconnue : aucun nom renvoyé',
  (pg_temp.scan_at('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', '2026-12-08 07:40:00+01') ? 'last_name') = false);
select pg_temp.ok('5. carte expirée (après le 3 juillet 2027)',
  (pg_temp.scan_at(current_setting('t.c3'), '2027-07-05 07:00:00+01') ->> 'result') = 'carte_expiree');
select pg_temp.login('00000000-0000-0000-0000-0000000aa004');
select public.revoke_student_card(current_setting('t.e3')::uuid, 'perdue');
select pg_temp.login('00000000-0000-0000-0000-0000000aa002');
select set_config('t.r', pg_temp.scan_at(current_setting('t.c3'), now()::text)::text, false);
select pg_temp.ok('6. carte révoquée (perdue) : motif donné à l''agent',
  (current_setting('t.r')::jsonb ->> 'result') = 'carte_revoquee' and (current_setting('t.r')::jsonb ->> 'revoked_reason') = 'perdue');
select pg_temp.ok('   un scan fait AVANT l''annulation (hors connexion) reste valable',
  (pg_temp.scan_at(current_setting('t.c3'), (now() - interval '2 hours')::text) ->> 'result') in ('present', 'retard'));

-- ---------------------------------------------------------------- tableau et contrôle
reset role;
select pg_temp.ok('le tableau du jour reçoit l''heure et le statut',
  (select count(*) from public.attendance a join public.enrollments e on e.id = a.enrollment_id
          where a.class_id = current_setting('t.k')::uuid and a.day = '2026-12-08'
            and e.student_id <> current_setting('t.e3')::uuid) = 2  -- la 3e carte est scannée « maintenant » (date du jour)
  and (select status from public.attendance a join public.enrollments e on e.id = a.enrollment_id
       where e.student_id = current_setting('t.e2')::uuid and a.day = '2026-12-08') = 'present');
select pg_temp.ok('chaque tentative est notée (même les cartes inconnues)',
  (select count(*) from public.scan_events where school_id = current_setting('t.s')::uuid) = 9);
select pg_temp.ok('le jeton n''est gardé nulle part en clair',
  not exists (select 1 from public.scan_events e where e.device_id like '%' || current_setting('t.c1') || '%'));
-- un élève marqué absent puis arrivé
update public.attendance set status = 'absent', scanned_at = null, source = 'manuel'
where enrollment_id = (select id from public.enrollments where student_id = current_setting('t.e2')::uuid) and day = '2026-12-08';
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000aa002');
select pg_temp.ok('marqué absent puis arrivé : devient présent',
  (pg_temp.scan_at(current_setting('t.c2'), '2026-12-08 09:00:00+01') ->> 'result') = 'present');
-- scan hors connexion plus ancien envoyé après un scan en ligne
select pg_temp.raises('le cœur du scan (heure libre) n''est pas appelable directement',
  $q$select private.record_scan(current_setting('t.s')::uuid, 'x', now(), null, false)$q$, 'permission denied');
reset role;
select private.record_scan(current_setting('t.s')::uuid, current_setting('t.c1'), '2026-12-09 07:40:00+01', 'appareil-test', false);
select private.record_scan(current_setting('t.s')::uuid, current_setting('t.c1'), '2026-12-09 07:20:00+01', 'appareil-test', true);
select pg_temp.ok('scan hors connexion plus ancien : le premier passage compte (présent à 07:20)',
  (select status = 'present' and source = 'hors_ligne' and scanned_at = '2026-12-09 07:20:00+01' from public.attendance a
   join public.enrollments e on e.id = a.enrollment_id where e.student_id = current_setting('t.e1')::uuid and a.day = '2026-12-09'));
update public.schools set timezone = 'Africa/Lubumbashi' where id = current_setting('t.s')::uuid;
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000aa002');
select pg_temp.ok('école de l''Est (Lubumbashi) : 07:30:59 heure locale = présent',
  (pg_temp.scan_at(current_setting('t.c2'), '2026-12-10 07:30:59+02') ->> 'result') = 'present');

-- ---------------------------------------------------------------- droits
select pg_temp.ok('l''agent scanne en ligne (heure du serveur)',
  (public.scan_card(current_setting('t.s')::uuid, current_setting('t.c1'), 'appareil-test') ->> 'result')
  in ('present', 'retard', 'deja_enregistre'));
select pg_temp.ok('compteur du jour : 3 élèves actifs dans l''école',
  (select total from public.scan_today(current_setting('t.s')::uuid)) = 3);
select pg_temp.raises('appareil au nom bizarre refusé',
  $q$select public.scan_card(current_setting('t.s')::uuid, 'x', '<script>')$q$, 'Appareil');
select pg_temp.login('00000000-0000-0000-0000-0000000aa004');
select pg_temp.ok('le secrétariat scanne aussi',
  (public.scan_card(current_setting('t.s')::uuid, 'inconnu') ->> 'result') = 'carte_inconnue');
select pg_temp.login('00000000-0000-0000-0000-0000000aa003');
select pg_temp.raises('un enseignant ne scanne pas',
  $q$select public.scan_card(current_setting('t.s')::uuid, current_setting('t.c1'))$q$, 'Réservé');
select pg_temp.login('00000000-0000-0000-0000-0000000aa001', 'aal1');
select pg_temp.raises('propriétaire sans double authentification : non',
  $q$select public.scan_card(current_setting('t.s')::uuid, current_setting('t.c1'))$q$, 'Réservé');
select pg_temp.login('00000000-0000-0000-0000-0000000aa005', 'aal2');
select pg_temp.raises('une autre école ne peut pas scanner pour celle-ci',
  $q$select public.scan_card(current_setting('t.s')::uuid, current_setting('t.c1'))$q$, 'Réservé');
select pg_temp.ok('carte d''une autre école scannée chez soi : inconnue, aucun nom',
  (public.scan_card(current_setting('t.o')::uuid, current_setting('t.c1'))) = '{"result": "carte_inconnue"}'::jsonb);
select pg_temp.login('00000000-0000-0000-0000-0000000aa002');
select pg_temp.raises('le navigateur n''écrit pas dans le tableau directement',
  $q$insert into public.attendance (school_id, year_id, class_id, enrollment_id, day, status) select school_id, year_id, class_id, id, current_date, 'present' from public.enrollments limit 1$q$, 'permission denied');
select pg_temp.raises('ni ne lit les tentatives de scan',
  $q$select count(*) from public.scan_events$q$, 'permission denied');
reset role;
set role anon;
select pg_temp.raises('visiteur : rien', $q$select public.scan_card(current_setting('t.s')::uuid, 'x')$q$, 'permission denied');
reset role;
-- limite : 120 scans par minute
insert into public.scan_events (school_id, result, scanned_by, scanned_at)
select current_setting('t.s')::uuid, 'carte_inconnue', '00000000-0000-0000-0000-0000000aa002', now() from generate_series(1, 120);
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000aa002');
select pg_temp.raises('plus de 120 scans en une minute : on attend',
  $q$select public.scan_card(current_setting('t.s')::uuid, 'x')$q$, 'Trop de scans');
reset role;
drop table t_cards;
