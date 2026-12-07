-- Tests de l'étape 7a (fin d'année) — données FICTIVES.
\set QUIET on
set client_min_messages = notice;
reset role;
select set_config('request.jwt.claims', '', false);

create function pg_temp.ok(p_name text, p_cond boolean) returns void language plpgsql as $$
begin
  if coalesce(p_cond, false) then raise notice 'PASS %', p_name; else raise notice 'FAIL %', p_name; end if;
end $$;
-- p_fresh : mot de passe et code saisis il y a 2 minutes (true) ou il y a 1 heure (false)
create function pg_temp.login(p_user uuid, p_aal text default 'aal1', p_fresh boolean default false) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user, 'aal', p_aal, 'role', 'authenticated',
    'amr', json_build_array(
      json_build_object('method', 'password', 'timestamp', extract(epoch from now() - case when p_fresh then interval '2 minutes' else interval '1 hour' end)::bigint),
      json_build_object('method', 'totp', 'timestamp', extract(epoch from now() - case when p_fresh then interval '1 minute' else interval '1 hour' end)::bigint)))::text, false);
$$;
create function pg_temp.raises(p_name text, p_sql text, p_expect text) returns void language plpgsql as $$
begin
  execute p_sql;
  raise notice 'FAIL % (aucune erreur)', p_name;
exception when others then
  if sqlerrm ilike '%' || p_expect || '%' then raise notice 'PASS %', p_name;
  else raise notice 'FAIL % (erreur inattendue : %)', p_name, sqlerrm; end if;
end $$;
create function pg_temp.cls(p_code text) returns uuid language sql security definer as $$
  select c.id from public.classes c join public.school_years y on y.id = c.year_id and y.status = 'active'
  where c.school_id = current_setting('t.s')::uuid and private.class_code(c.id) = p_code $$;
create function pg_temp.mat(p_student text) returns text language sql security definer as $$
  select e.matricule from public.enrollments e join public.school_years y on y.id = e.year_id and y.status = 'active'
  where e.student_id = p_student::uuid $$;
create function pg_temp.code_of(p_student text) returns text language sql security definer as $$
  select private.class_code(e.class_id) from public.enrollments e join public.school_years y on y.id = e.year_id and y.status = 'active'
  where e.student_id = p_student::uuid $$;

-- e1 propriétaire, e2 secrétariat, e3 enseignant (6PA), e4 administrateur
insert into auth.users (id) select ('00000000-0000-0000-0000-0000000ee10' || i)::uuid from generate_series(1, 4) i;
insert into public.profiles (user_id, phone, full_name) values ('00000000-0000-0000-0000-0000000ee101', '+243979100001', 'Proprio Fictif');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000ee101', 'aal2');
-- année 2025-2026 : terminée le 2 juillet 2026, donc clôturable aujourd'hui
select set_config('t.s', public.create_school('École fictive fin d''année', 2025)::text, false);
select public.save_option(current_setting('t.s')::uuid, 'PED', 'Pédagogie générale');
select public.create_classes(current_setting('t.s')::uuid, 'P', 3, array['A']);
select public.create_classes(current_setting('t.s')::uuid, 'P', 6, array['A']);
select public.create_classes(current_setting('t.s')::uuid, 'E', 8, array['A']);
select public.create_classes(current_setting('t.s')::uuid, 'H', 4, array['A'],
  (select id from public.humanities_options where school_id = current_setting('t.s')::uuid and code = 'PED'));
reset role;
insert into public.school_members (school_id, user_id, role) values
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000ee102', 'secretariat'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000ee103', 'enseignant'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000ee104', 'administrateur');
insert into public.class_teachers (class_id, user_id) values (pg_temp.cls('6PA'), '00000000-0000-0000-0000-0000000ee103');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000ee102');
select set_config('t.a1', public.add_student(pg_temp.cls('6PA'), 'AMISI', null, 'Paul')::text, false);
select set_config('t.a2', public.add_student(pg_temp.cls('6PA'), 'BOLA', null, 'Rita')::text, false);
select set_config('t.a3', public.add_student(pg_temp.cls('6PA'), 'DIKO', null, 'Jean')::text, false);
select set_config('t.b1', public.add_student(pg_temp.cls('8EA'), 'ELONGA', null, 'Sara')::text, false);
select set_config('t.c1', public.add_student(pg_temp.cls('4H-PED-A'), 'FUNDI', null, 'Marc')::text, false);
select set_config('t.d1', public.add_student(pg_temp.cls('3PA'), 'GANZA', null, 'Lia')::text, false);
select pg_temp.login('00000000-0000-0000-0000-0000000ee101', 'aal2');
select public.freeze_school_matricules(current_setting('t.s')::uuid);
select pg_temp.login('00000000-0000-0000-0000-0000000ee102');
create temp table t_cards as select * from public.issue_cards(pg_temp.cls('6PA'));
select set_config('t.card', (select token from t_cards where student_id = current_setting('t.a1')::uuid), false);

-- ---------------------------------------------------------------- préparation
select public.set_year_end_decision(pg_temp.cls('6PA'), current_setting('t.a2')::uuid, 'redouble');
select public.set_year_end_decision(pg_temp.cls('6PA'), current_setting('t.a3')::uuid, 'quitte');
select pg_temp.ok('le secrétariat prépare : 6PA → 7EA, redouble 6PA, quitte',
  (select string_agg(next_class, ',' order by last_name) from public.year_end_class(pg_temp.cls('6PA'))) = '7EA,6PA,Quitte l''école');
select pg_temp.ok('8EA → 1re humanités (à placer) ; 4H → fin des humanités',
  (select next_class from public.year_end_class(pg_temp.cls('8EA'))) = '1re humanités (à placer)'
  and (select next_class from public.year_end_class(pg_temp.cls('4H-PED-A'))) = 'Fin des humanités');
select pg_temp.raises('choix inconnu refusé',
  $q$select public.set_year_end_decision(pg_temp.cls('6PA'), current_setting('t.a1')::uuid, 'exclu')$q$, 'Choix inconnu');
select set_config('t.ov', public.year_end_overview(current_setting('t.s')::uuid)::text, false);
select pg_temp.ok('vue d''ensemble : 6 élèves, 2 passent, 1 redouble, 1 quitte, 1 à placer, 1 termine ; clôture possible',
  (current_setting('t.ov')::jsonb @> '{"students": 6, "passe": 2, "redouble": 1, "quitte": 1, "a_placer": 1, "termine": 1, "possible": true, "next_year": "2026-2027"}'));
select pg_temp.ok('vue d''ensemble : effectifs des classes de l''an prochain',
  (select string_agg(c ->> 'code' || '=' || (c ->> 'students'), ',') from jsonb_array_elements(current_setting('t.ov')::jsonb -> 'classes') c) = '4PA=1,6PA=1,7EA=1');
select pg_temp.login('00000000-0000-0000-0000-0000000ee103');
select pg_temp.raises('l''enseignant ne prépare pas la fin d''année',
  $q$select public.set_year_end_decision(pg_temp.cls('6PA'), current_setting('t.a1')::uuid, 'redouble')$q$, 'Réservé');

-- ---------------------------------------------------------------- contrôles avant la clôture
select pg_temp.login('00000000-0000-0000-0000-0000000ee102');
select pg_temp.raises('le secrétariat ne clôture pas', $q$select public.close_school_year(current_setting('t.s')::uuid, true)$q$, 'Réservé au propriétaire');
select pg_temp.login('00000000-0000-0000-0000-0000000ee104', 'aal2', true);
select pg_temp.raises('un administrateur ne clôture pas', $q$select public.close_school_year(current_setting('t.s')::uuid, true)$q$, 'Réservé au propriétaire');
select pg_temp.login('00000000-0000-0000-0000-0000000ee101', 'aal1', true);
select pg_temp.raises('propriétaire sans double authentification : refusé', $q$select public.close_school_year(current_setting('t.s')::uuid, true)$q$, 'Réservé au propriétaire');
select pg_temp.login('00000000-0000-0000-0000-0000000ee101', 'aal2', false);
select pg_temp.raises('propriétaire connecté depuis 1 h : il doit retaper mot de passe et code',
  $q$select public.close_school_year(current_setting('t.s')::uuid, true)$q$, 'moins de 10 minutes');
select pg_temp.login('00000000-0000-0000-0000-0000000ee101', 'aal2', true);
select pg_temp.raises('choix des enseignants obligatoire', $q$select public.close_school_year(current_setting('t.s')::uuid, null)$q$, 'enseignants');
-- classe trop pleine l'an prochain : 2 redoublants pour 1 place
reset role;
update public.classes set capacity = 1 where id = pg_temp.cls('6PA');
set role authenticated;
select public.set_year_end_decision(pg_temp.cls('6PA'), current_setting('t.a1')::uuid, 'redouble');
select pg_temp.raises('classe trop pleine l''an prochain : clôture refusée, avec le nom de la classe',
  $q$select public.close_school_year(current_setting('t.s')::uuid, true)$q$, 'trop pleine l''an prochain : 6PA');
select public.set_year_end_decision(pg_temp.cls('6PA'), current_setting('t.a1')::uuid, 'passe');
reset role;
update public.classes set capacity = null where id = pg_temp.cls('6PA');
select set_config('t.old', (select id::text from public.school_years where school_id = current_setting('t.s')::uuid and status = 'active'), false);
set role authenticated;

-- ---------------------------------------------------------------- la clôture
select pg_temp.login('00000000-0000-0000-0000-0000000ee101', 'aal2', true);
select set_config('t.new', public.close_school_year(current_setting('t.s')::uuid, true)::text, false);
reset role;
select pg_temp.ok('1. l''année 2025-2026 est archivée', (select status = 'archivee' and archived_at is not null
  from public.school_years where id = current_setting('t.old')::uuid));
select pg_temp.ok('2. toutes les cartes de l''année ont expiré',
  not exists (select 1 from public.cards c join public.enrollments e on e.id = c.enrollment_id
              where e.year_id = current_setting('t.old')::uuid and c.expires_at > now()));
select pg_temp.ok('3. nouvelle année 2026-2027, du 1er septembre au 2 juillet', (select label = '2026-2027' and status = 'active'
  and starts_on = '2026-09-01' and ends_on = '2027-07-02' from public.school_years where id = current_setting('t.new')::uuid));
select pg_temp.ok('3. 6PA → 7EA (classe créée)', pg_temp.code_of(current_setting('t.a1')) = '7EA');
select pg_temp.ok('3. le redoublant reste en 6PA', pg_temp.code_of(current_setting('t.a2')) = '6PA');
select pg_temp.ok('3. 3PA → 4PA', pg_temp.code_of(current_setting('t.d1')) = '4PA');
select pg_temp.ok('3. « quitte l''école » : parti, plus inscrit',
  (select status from public.students where id = current_setting('t.a3')::uuid) = 'parti' and pg_temp.code_of(current_setting('t.a3')) is null);
select pg_temp.ok('3. fin des humanités : « termine »', (select status from public.students where id = current_setting('t.c1')::uuid) = 'termine');
select pg_temp.ok('3. 8EA : à placer en 1re humanités', exists (select 1 from public.pending_placements
  where student_id = current_setting('t.b1')::uuid and from_class = '8EA' and placed_at is null));
select pg_temp.ok('3. les classes de l''an passé existent aussi cette année (3PA, 6PA, 8EA, 4H-PED-A)',
  pg_temp.cls('3PA') is not null and pg_temp.cls('8EA') is not null and pg_temp.cls('4H-PED-A') is not null);
select pg_temp.ok('3. l''enseignant garde la 6PA (choix de l''école)', exists (select 1 from public.class_teachers
  where class_id = pg_temp.cls('6PA') and user_id = '00000000-0000-0000-0000-0000000ee103'));
select pg_temp.ok('4. matricules de la nouvelle année, recalculés et figés',
  pg_temp.mat(current_setting('t.a1')) = '7EA-001/26-27' and pg_temp.mat(current_setting('t.a2')) = '6PA-001/26-27'
  and (select matricules_frozen_at is not null from public.school_years where id = current_setting('t.new')::uuid));
select pg_temp.ok('l''ancien matricule reste dans l''historique', exists (select 1 from public.enrollments
  where student_id = current_setting('t.a1')::uuid and year_id = current_setting('t.old')::uuid and matricule = '6PA-001/25-26'));
select pg_temp.raises('présences de l''année passée : lecture seule',
  $q$insert into public.attendance (school_id, year_id, class_id, enrollment_id, day, status)
     select e.school_id, e.year_id, e.class_id, e.id, '2026-06-01', 'present' from public.enrollments e
     where e.student_id = current_setting('t.a1')::uuid and e.year_id = current_setting('t.old')::uuid$q$, 'lecture seule');
select pg_temp.ok('clôture au journal', exists (select 1 from public.audit_log where action = 'annee.cloture'
  and school_id = current_setting('t.s')::uuid and (details ->> 'eleves_passes')::int = 3 and (details ->> 'a_placer')::int = 1));
select pg_temp.ok('la direction et le secrétariat sont prévenus (nouvelles cartes)', (select count(*) from public.notifications
  where school_id = current_setting('t.s')::uuid and message like '%clôturée%') = 3);
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000ee102');
select pg_temp.ok('l''ancienne carte est expirée au scan', (public.scan_card(current_setting('t.s')::uuid, current_setting('t.card'), null) ->> 'result') = 'carte_expiree');
select pg_temp.login('00000000-0000-0000-0000-0000000ee101', 'aal2', true);
select pg_temp.raises('pas deux clôtures : la nouvelle année finit le 02/07/2027',
  $q$select public.close_school_year(current_setting('t.s')::uuid, true)$q$, '02/07/2027');

-- ---------------------------------------------------------------- placer les élèves de 1re humanités
select public.create_classes(current_setting('t.s')::uuid, 'H', 1, array['A'],
  (select id from public.humanities_options where school_id = current_setting('t.s')::uuid and code = 'PED'));
select pg_temp.login('00000000-0000-0000-0000-0000000ee102');
select pg_temp.ok('liste « à placer » : ELONGA (venue de 8EA)',
  (select string_agg(last_name || '/' || from_class, ',') from public.list_pending_placements(current_setting('t.s')::uuid)) = 'ELONGA/8EA');
select pg_temp.raises('placement seulement en 1re humanités',
  $q$select public.place_pending_student((select pending_id from public.list_pending_placements(current_setting('t.s')::uuid)), pg_temp.cls('7EA'))$q$, '1re humanités');
select pg_temp.ok('placée en 1H-PED-A : numéro suivant de la classe',
  public.place_pending_student((select pending_id from public.list_pending_placements(current_setting('t.s')::uuid)), pg_temp.cls('1H-PED-A')) = '1H-PED-A-001/26-27');
select pg_temp.ok('la liste « à placer » est vide', not exists (select 1 from public.list_pending_placements(current_setting('t.s')::uuid)));
select pg_temp.login('00000000-0000-0000-0000-0000000ee103');
select pg_temp.ok('l''enseignant ne voit pas la liste « à placer »', not exists (select 1 from public.list_pending_placements(current_setting('t.s')::uuid)));
reset role;
select pg_temp.ok('tables de fin d''année illisibles depuis le navigateur',
  not has_table_privilege('authenticated', 'public.year_end_decisions', 'select')
  and not has_table_privilege('authenticated', 'public.pending_placements', 'select'));
set role anon;
select pg_temp.raises('visiteur : rien', $q$select public.close_school_year(current_setting('t.s')::uuid, true)$q$, 'permission denied');
reset role;
drop table t_cards;
