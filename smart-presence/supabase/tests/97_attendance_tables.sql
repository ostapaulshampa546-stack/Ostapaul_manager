-- Tests de l'étape 6a (tableau de présence) — données FICTIVES.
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
create function pg_temp.row_of(p_day date, p_student text) returns record language sql as $$
  select status, reason, source, scanned_at from public.class_day_table(current_setting('t.k')::uuid, p_day)
  where student_id = p_student::uuid $$;
create function pg_temp.status_of(p_day date, p_student text) returns text language sql as $$
  select status from public.class_day_table(current_setting('t.k')::uuid, p_day) where student_id = p_student::uuid $$;

-- c1 propriétaire, c2 secrétariat, c3 enseignant de la classe, c4 enseignant d'une autre classe, c5 agent, c6 administrateur
insert into auth.users (id) select ('00000000-0000-0000-0000-0000000cc10' || i)::uuid from generate_series(1, 6) i;
insert into public.profiles (user_id, phone, full_name) values ('00000000-0000-0000-0000-0000000cc101', '+243978000001', 'Proprio Fictif');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000cc101', 'aal2');
select set_config('t.s', public.create_school('École fictive tableaux', 2026)::text, false);
select public.create_classes(current_setting('t.s')::uuid, 'P', 5, array['A', 'B']);
reset role;
select set_config('t.k', (select id::text from public.classes where school_id = current_setting('t.s')::uuid and section = 'A'), false);
select set_config('t.k2', (select id::text from public.classes where school_id = current_setting('t.s')::uuid and section = 'B'), false);
insert into public.school_members (school_id, user_id, role) values
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000cc102', 'secretariat'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000cc103', 'enseignant'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000cc104', 'enseignant'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000cc105', 'agent_scan'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-0000000cc106', 'administrateur');
insert into public.class_teachers (class_id, user_id) values
  (current_setting('t.k')::uuid, '00000000-0000-0000-0000-0000000cc103'),
  (current_setting('t.k2')::uuid, '00000000-0000-0000-0000-0000000cc104');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000cc102');
select set_config('t.e1', public.add_student(current_setting('t.k')::uuid, 'KABEYA', null, 'Ruth')::text, false);
select set_config('t.e2', public.add_student(current_setting('t.k')::uuid, 'MUKENA', null, 'Josué')::text, false);
select set_config('t.e3', public.add_student(current_setting('t.k')::uuid, 'NGOY', null, 'Esther')::text, false);
reset role;
-- inscrits depuis 30 jours (pour tester les jours passés)
update public.enrollments set created_at = now() - interval '30 days' where class_id = current_setting('t.k')::uuid;
update public.schools set late_time = '07:30' where id = current_setting('t.s')::uuid;
-- un scan hier à 07:20 pour KABEYA
insert into public.attendance (school_id, year_id, class_id, enrollment_id, day, scanned_at, status, source)
select e.school_id, e.year_id, e.class_id, e.id, pg_temp.today() - 1, ((pg_temp.today() - 1) + time '07:20') at time zone 'Africa/Kinshasa', 'present', 'scan'
from public.enrollments e where e.student_id = current_setting('t.e1')::uuid;

-- ---------------------------------------------------------------- le tableau
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000cc103');
select pg_temp.ok('l''enseignant voit le tableau de sa classe : 3 élèves, numérotés 1 à 3',
  (select count(*) = 3 and min(n) = 1 and max(n) = 3 from public.class_day_table(current_setting('t.k')::uuid, pg_temp.today() - 1)));
select pg_temp.ok('hier : KABEYA présente (scan de 07:20), les autres absents',
  pg_temp.status_of(pg_temp.today() - 1, current_setting('t.e1')) = 'present'
  and pg_temp.status_of(pg_temp.today() - 1, current_setting('t.e2')) = 'absent');
reset role;
update public.schools set late_time = '23:00' where id = current_setting('t.s')::uuid;
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000cc103');
select pg_temp.ok('aujourd''hui, avant l''heure de retard + 2 h : « pas encore arrivé »',
  pg_temp.status_of(pg_temp.today(), current_setting('t.e2')) = 'pas_encore');
select pg_temp.raises('motif impossible avant que l''élève soit compté absent',
  $q$select public.set_attendance_reason(current_setting('t.k')::uuid, current_setting('t.e2')::uuid, pg_temp.today(), 'Malade')$q$, 'pas encore compté absent');
reset role;
update public.schools set late_time = '07:30' where id = current_setting('t.s')::uuid;
-- élève inscrit hier seulement : n'apparaît pas avant-hier
update public.enrollments set created_at = now() - interval '1 day' where student_id = current_setting('t.e3')::uuid;
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000cc103');
select pg_temp.ok('élève pas encore inscrit ce jour-là : absent du tableau',
  pg_temp.status_of(pg_temp.today() - 5, current_setting('t.e3')) is null
  and (select count(*) from public.class_day_table(current_setting('t.k')::uuid, pg_temp.today() - 5)) = 2);
select pg_temp.login('00000000-0000-0000-0000-0000000cc104');
select pg_temp.raises('un enseignant d''une autre classe ne voit pas ce tableau',
  $q$select * from public.class_day_table(current_setting('t.k')::uuid, pg_temp.today())$q$, 'Réservé');
select pg_temp.login('00000000-0000-0000-0000-0000000cc105');
select pg_temp.raises('l''agent de scan ne voit pas les tableaux',
  $q$select * from public.class_day_table(current_setting('t.k')::uuid, pg_temp.today())$q$, 'Réservé');

-- ---------------------------------------------------------------- motif (enseignant)
select pg_temp.login('00000000-0000-0000-0000-0000000cc103');
select public.set_attendance_reason(current_setting('t.k')::uuid, current_setting('t.e2')::uuid, pg_temp.today() - 1, '  Malade (mot des parents) ');
select pg_temp.ok('l''enseignant écrit le motif d''une absence',
  (select status = 'absent' and reason = 'Malade (mot des parents)' and source = 'manuel'
   from pg_temp.row_of(pg_temp.today() - 1, current_setting('t.e2')) as (status text, reason text, source text, scanned_at timestamptz)));
select pg_temp.raises('pas de motif pour un élève présent',
  $q$select public.set_attendance_reason(current_setting('t.k')::uuid, current_setting('t.e1')::uuid, pg_temp.today() - 1, 'x')$q$, 'présent');
select pg_temp.raises('l''enseignant ne marque pas présent',
  $q$select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e2')::uuid, pg_temp.today() - 1, 'present', '08:00')$q$, 'Réservé');
select pg_temp.raises('l''enseignant ne corrige pas un jour de plus de 7 jours',
  $q$select public.set_attendance_reason(current_setting('t.k')::uuid, current_setting('t.e2')::uuid, pg_temp.today() - 8, 'x')$q$, 'trop ancien');
select pg_temp.raises('motif de plus de 200 caractères refusé',
  $q$select public.set_attendance_reason(current_setting('t.k')::uuid, current_setting('t.e2')::uuid, pg_temp.today() - 1, repeat('a', 201))$q$, '200');
select pg_temp.login('00000000-0000-0000-0000-0000000cc104');
select pg_temp.raises('enseignant d''une autre classe : pas de motif',
  $q$select public.set_attendance_reason(current_setting('t.k')::uuid, current_setting('t.e2')::uuid, pg_temp.today() - 1, 'x')$q$, 'Réservé');

-- ---------------------------------------------------------------- corrections (secrétariat, direction)
select pg_temp.login('00000000-0000-0000-0000-0000000cc102');
select pg_temp.raises('« retard » n''existe plus',
  $q$select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e3')::uuid, pg_temp.today() - 1, 'retard', '08:10')$q$, 'Statut inconnu');
select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e3')::uuid, pg_temp.today() - 1, 'present', '08:10', 'Carte oubliée');
select pg_temp.ok('carte oubliée : le secrétariat marque « présent » à 08:10, heure de Kinshasa',
  (select status = 'present' and source = 'manuel' and reason = 'Carte oubliée'
          and scanned_at = ((pg_temp.today() - 1) + time '08:10') at time zone 'Africa/Kinshasa'
   from pg_temp.row_of(pg_temp.today() - 1, current_setting('t.e3')) as (status text, reason text, source text, scanned_at timestamptz)));
select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e1')::uuid, pg_temp.today() - 1, 'absent', null, 'Erreur de scan');
select pg_temp.ok('un scan peut être corrigé (présent → absent)', pg_temp.status_of(pg_temp.today() - 1, current_setting('t.e1')) = 'absent');
select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e1')::uuid, pg_temp.today() - 1, 'automatique');
select pg_temp.ok('« automatique » : la correction est retirée, le calcul revient (absent hier)',
  pg_temp.status_of(pg_temp.today() - 1, current_setting('t.e1')) = 'absent'
  and (select source from pg_temp.row_of(pg_temp.today() - 1, current_setting('t.e1')) as (status text, reason text, source text, scanned_at timestamptz)) is null);
select pg_temp.raises('présent sans heure : refusé',
  $q$select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e1')::uuid, pg_temp.today() - 1, 'present')$q$, 'heure');
select pg_temp.raises('statut inconnu refusé',
  $q$select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e1')::uuid, pg_temp.today() - 1, 'malade')$q$, 'Statut');
select pg_temp.raises('jour dans le futur refusé',
  $q$select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e1')::uuid, pg_temp.today() + 1, 'absent')$q$, 'futur');
select pg_temp.raises('secrétariat : pas de correction après 7 jours',
  $q$select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e1')::uuid, pg_temp.today() - 8, 'absent')$q$, 'trop ancien');
select pg_temp.login('00000000-0000-0000-0000-0000000cc106', 'aal2');
select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e1')::uuid, pg_temp.today() - 8, 'present', '07:05');
select pg_temp.ok('administrateur : correction possible après 7 jours',
  pg_temp.status_of(pg_temp.today() - 8, current_setting('t.e1')) = 'present');
select pg_temp.login('00000000-0000-0000-0000-0000000cc105');
select pg_temp.raises('l''agent de scan ne corrige pas',
  $q$select public.set_attendance(current_setting('t.k')::uuid, current_setting('t.e1')::uuid, pg_temp.today() - 1, 'absent')$q$, 'Réservé');
reset role;
select pg_temp.ok('chaque correction est au journal, avec avant / après',
  (select count(*) from public.audit_log where school_id = current_setting('t.s')::uuid and action in ('presence.correction', 'presence.motif')) = 5
  and exists (select 1 from public.audit_log where action = 'presence.correction' and details -> 'avant' ->> 'source' = 'scan'));

-- ---------------------------------------------------------------- élève parti
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000cc102');
select public.set_student_left(current_setting('t.e2')::uuid, true);
select pg_temp.ok('élève parti aujourd''hui : encore dans le tableau d''hier, plus dans celui d''aujourd''hui',
  pg_temp.status_of(pg_temp.today() - 1, current_setting('t.e2')) = 'absent'
  and pg_temp.status_of(pg_temp.today(), current_setting('t.e2')) is null);
reset role;
set role anon;
select pg_temp.raises('visiteur : rien', $q$select * from public.class_day_table(current_setting('t.k')::uuid, current_date)$q$, 'permission denied');
reset role;
