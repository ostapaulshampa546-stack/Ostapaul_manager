-- Tests de l'étape 4c (élèves, photos, matricules) — données FICTIVES.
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

-- c1 propriétaire, c2 secrétariat, c3 enseignant (4PA), c4 agent de scan, c5 propriétaire d'une autre école
insert into auth.users (id) select ('00000000-0000-0000-0000-000000000cc' || i)::uuid from generate_series(1, 5) i;
insert into public.profiles (user_id, phone, full_name) values
  ('00000000-0000-0000-0000-000000000cc1', '+243972000001', 'Proprio Fictif'),
  ('00000000-0000-0000-0000-000000000cc5', '+243972000005', 'Autre Proprio Fictif');

set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000cc1', 'aal2');
select set_config('t.s', public.create_school('École fictive élèves', 2026)::text, false);
select public.create_classes(current_setting('t.s')::uuid, 'P', 4, array['A', 'B']);
select pg_temp.login('00000000-0000-0000-0000-000000000cc5', 'aal2');
select set_config('t.other', public.create_school('Autre école fictive', 2026)::text, false);
select public.create_classes(current_setting('t.other')::uuid, 'P', 1, array['A']);
reset role;
insert into public.school_members (school_id, user_id, role) values
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-000000000cc2', 'secretariat'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-000000000cc3', 'enseignant'),
  (current_setting('t.s')::uuid, '00000000-0000-0000-0000-000000000cc4', 'agent_scan');
select set_config('t.a', (select id::text from public.classes where school_id = current_setting('t.s')::uuid and section = 'A'), false);
select set_config('t.b', (select id::text from public.classes where school_id = current_setting('t.s')::uuid and section = 'B'), false);
select set_config('t.oa', (select id::text from public.classes where school_id = current_setting('t.other')::uuid), false);
insert into public.class_teachers values (current_setting('t.a')::uuid, '00000000-0000-0000-0000-000000000cc3');
-- l'année doit avoir un libellé court pour les matricules
select pg_temp.ok('année active avec libellé court 26-27',
  (select short_label from public.school_years where school_id = current_setting('t.s')::uuid) = '26-27');

-- ---------------------------------------------------------------- inscription
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000cc2');
select set_config('t.e1', public.add_student(current_setting('t.a')::uuid, '  tshibanda ', 'kalala', 'jean-paul')::text, false);
select pg_temp.ok('le secrétariat inscrit un élève ; nom et postnom en majuscules, prénom soigné',
  (select last_name = 'TSHIBANDA' and post_name = 'KALALA' and first_name = 'Jean-Paul'
   from public.students where id = current_setting('t.e1')::uuid));
select pg_temp.ok('matricule donné par la base : 4PA-001/26-27',
  (select matricule from public.student_overview where student_id = current_setting('t.e1')::uuid) = '4PA-001/26-27');
select set_config('t.e2', public.add_student(current_setting('t.a')::uuid, 'ABEDI', null, 'Marie')::text, false);
select set_config('t.e3', public.add_student(current_setting('t.a')::uuid, 'MBUYI', 'Ngoy', null)::text, false);
select pg_temp.ok('numéros dans l''ordre d''arrivée avant le recalcul',
  (select matricule from public.student_overview where student_id = current_setting('t.e2')::uuid) = '4PA-002/26-27');
select pg_temp.raises('homonyme : confirmation demandée',
  $q$select public.add_student(current_setting('t.b')::uuid, 'Tshibanda', 'KALALA', 'Jean-paul')$q$, 'même nom');
select pg_temp.ok('homonyme confirmé : inscrit',
  public.add_student(current_setting('t.b')::uuid, 'Tshibanda', 'KALALA', 'Jean-paul', true) is not null);
select pg_temp.raises('nom obligatoire',
  $q$select public.add_student(current_setting('t.a')::uuid, '  ', 'X', 'Y')$q$, 'nom de l''élève');
select pg_temp.raises('pas d''inscription dans la classe d''une autre école',
  $q$select public.add_student(current_setting('t.oa')::uuid, 'PIRATE', null, null)$q$, 'Réservé');
reset role;
select pg_temp.ok('inscription inscrite au journal',
  exists (select 1 from public.audit_log where action = 'eleve.inscription' and target = current_setting('t.e1')));
set role authenticated;

select pg_temp.login('00000000-0000-0000-0000-000000000cc3');
select pg_temp.raises('un enseignant n''inscrit pas d''élève',
  $q$select public.add_student(current_setting('t.a')::uuid, 'X', null, null)$q$, 'Réservé');
select pg_temp.ok('l''enseignant voit les 3 élèves de sa classe seulement',
  (select count(*) from public.student_overview) = 3);
select pg_temp.login('00000000-0000-0000-0000-000000000cc4');
select pg_temp.ok('l''agent de scan ne voit pas la liste des élèves', not exists (select 1 from public.student_overview));
select pg_temp.login('00000000-0000-0000-0000-000000000cc5', 'aal2');
select pg_temp.ok('une autre école ne voit rien',
  not exists (select 1 from public.student_overview where school_id = current_setting('t.s')::uuid));

-- ---------------------------------------------------------------- correction, classe
select pg_temp.login('00000000-0000-0000-0000-000000000cc2');
select public.update_student_names(current_setting('t.e3')::uuid, 'Mbuyi', 'NGOY', 'Grâce');
reset role;
select pg_temp.ok('noms corrigés, avant/après au journal',
  (select first_name from public.students where id = current_setting('t.e3')::uuid) = 'Grâce'
  and exists (select 1 from public.audit_log where action = 'eleve.correction' and details ->> 'apres' = 'MBUYI NGOY Grâce'));
set role authenticated;
select public.move_student(current_setting('t.e3')::uuid, current_setting('t.b')::uuid);
select pg_temp.ok('avant le gel, changement de classe → numéro dans la nouvelle classe (4PB)',
  (select matricule from public.student_overview where student_id = current_setting('t.e3')::uuid) like '4PB-%');
select pg_temp.raises('pas de changement vers une autre école',
  $q$select public.move_student(current_setting('t.e3')::uuid, current_setting('t.oa')::uuid)$q$, 'même école');
select public.move_student(current_setting('t.e3')::uuid, current_setting('t.a')::uuid);

-- ---------------------------------------------------------------- recalcul et gel
select pg_temp.raises('le secrétariat ne recalcule pas les matricules',
  $q$select public.recalculate_school_matricules(current_setting('t.s')::uuid)$q$, 'Réservé');
select pg_temp.login('00000000-0000-0000-0000-000000000cc1', 'aal2');
select public.recalculate_school_matricules(current_setting('t.s')::uuid);
select pg_temp.ok('recalcul : ordre alphabétique (ABEDI 001, MBUYI 002, TSHIBANDA 003)',
  (select string_agg(last_name || ' ' || matricule, ', ' order by rank) from public.student_overview
   where class_id = current_setting('t.a')::uuid)
  = 'ABEDI 4PA-001/26-27, MBUYI 4PA-002/26-27, TSHIBANDA 4PA-003/26-27');

select pg_temp.login('00000000-0000-0000-0000-000000000cc1', 'aal2');
select set_config('t.e5', public.add_student(current_setting('t.a')::uuid, 'ZOLA', null, 'Ruth')::text, false);
select public.delete_student(current_setting('t.e5')::uuid);
select pg_temp.ok('avant le gel : erreur de saisie supprimée',
  not exists (select 1 from public.students where id = current_setting('t.e5')::uuid));

reset role;
insert into public.school_members (school_id, user_id, role)
values (current_setting('t.s')::uuid, '00000000-0000-0000-0000-000000000cc5', 'administrateur');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000cc5', 'aal2');
select pg_temp.raises('un administrateur ne fige pas les matricules',
  $q$select public.freeze_school_matricules(current_setting('t.s')::uuid)$q$, 'Réservé au propriétaire');
select pg_temp.login('00000000-0000-0000-0000-000000000cc1', 'aal2');
select public.freeze_school_matricules(current_setting('t.s')::uuid);
select pg_temp.ok('matricules figés', (select matricules_frozen_at is not null from public.school_years
  where school_id = current_setting('t.s')::uuid));
select pg_temp.raises('après le gel : plus de recalcul',
  $q$select public.recalculate_school_matricules(current_setting('t.s')::uuid)$q$, 'figée');
select pg_temp.raises('après le gel : plus de suppression',
  $q$select public.delete_student(current_setting('t.e2')::uuid)$q$, 'figés');
select public.move_student(current_setting('t.e2')::uuid, current_setting('t.b')::uuid);
select pg_temp.ok('après le gel : changement de classe, matricule gardé',
  (select matricule || ' ' || (class_id = current_setting('t.b')::uuid) from public.student_overview
   where student_id = current_setting('t.e2')::uuid) = '4PA-001/26-27 true');
select set_config('t.e6', public.add_student(current_setting('t.a')::uuid, 'AMISI', null, null)::text, false);
select pg_temp.ok('après le gel : un nouvel élève prend le numéro suivant (004)',
  (select matricule from public.student_overview where student_id = current_setting('t.e6')::uuid) = '4PA-004/26-27');

-- ---------------------------------------------------------------- départ
reset role;
insert into public.cards (school_id, enrollment_id, token_hash, expires_at)
select school_id, id, sha256('jeton-fictif'::bytea), now() + interval '200 days'
from public.enrollments where student_id = current_setting('t.e1')::uuid;
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000cc2');
select pg_temp.raises('élève avec une carte : pas de suppression',
  $q$select public.delete_student(current_setting('t.e1')::uuid)$q$, 'carte');
select public.set_student_left(current_setting('t.e1')::uuid, true);
select pg_temp.ok('départ : élève « parti », carte révoquée',
  (select status from public.students where id = current_setting('t.e1')::uuid) = 'parti'
  and (select revoked_reason from public.cards c join public.enrollments e on e.id = c.enrollment_id
       where e.student_id = current_setting('t.e1')::uuid) = 'depart');
select pg_temp.raises('un élève parti ne change pas de classe',
  $q$select public.move_student(current_setting('t.e1')::uuid, current_setting('t.b')::uuid)$q$, 'quitté');

-- ---------------------------------------------------------------- photos
select pg_temp.raises('pas de photo sans l''accord des parents',
  $q$select public.authorize_photo_upload(current_setting('t.e2')::uuid)$q$, 'accord des parents');
select pg_temp.raises('l''accord exige le nom du parent',
  $q$select public.record_photo_consent(current_setting('t.e2')::uuid, ' ')$q$, 'parent');
select public.record_photo_consent(current_setting('t.e2')::uuid, 'Mama Abedi (mère)');
select pg_temp.ok('accord enregistré avec le nom et la personne qui l''a saisi',
  (select photo_consent_by = 'Mama Abedi (mère)' and photo_consent_recorded_by = '00000000-0000-0000-0000-000000000cc2'
   from public.students where id = current_setting('t.e2')::uuid));
select set_config('t.up', public.authorize_photo_upload(current_setting('t.e2')::uuid)::text, false);
select pg_temp.ok('chemin choisi par la base, dans le dossier de l''école',
  (current_setting('t.up')::jsonb ->> 'path') like current_setting('t.s') || '/' || current_setting('t.e2') || '/%.jpg');
select pg_temp.raises('enregistrer la photo est réservé au serveur',
  $q$select public.sp_srv_complete_photo_upload((current_setting('t.up')::jsonb ->> 'upload')::uuid)$q$, 'permission denied');
reset role; set role service_role;
select pg_temp.ok('le serveur enregistre la photo (pas d''ancienne photo)',
  public.sp_srv_complete_photo_upload((current_setting('t.up')::jsonb ->> 'upload')::uuid) is null);
select pg_temp.raises('un envoi ne sert qu''une fois',
  $q$select public.sp_srv_complete_photo_upload((current_setting('t.up')::jsonb ->> 'upload')::uuid)$q$, 'expiré');
reset role; set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000cc2');
select pg_temp.ok('l''élève a une photo', (select has_photo from public.student_overview where student_id = current_setting('t.e2')::uuid));
select set_config('t.up2', public.authorize_photo_upload(current_setting('t.e2')::uuid)::text, false);
reset role; set role service_role;
select pg_temp.ok('nouvelle photo : l''ancienne est renvoyée pour être effacée',
  public.sp_srv_complete_photo_upload((current_setting('t.up2')::jsonb ->> 'upload')::uuid) = current_setting('t.up')::jsonb ->> 'path');
reset role; set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000cc2');
select pg_temp.ok('retrait de l''accord : le fichier est renvoyé pour effacement',
  public.withdraw_photo_consent(current_setting('t.e2')::uuid) = current_setting('t.up2')::jsonb ->> 'path');
select pg_temp.ok('retrait de l''accord : plus de photo ni d''accord',
  (select not has_photo and photo_consent_at is null from public.student_overview where student_id = current_setting('t.e2')::uuid));
select pg_temp.login('00000000-0000-0000-0000-000000000cc3');
select pg_temp.raises('un enseignant n''enregistre pas d''accord',
  $q$select public.record_photo_consent(current_setting('t.e2')::uuid, 'Quelqu''un')$q$, 'Réservé');
reset role;
set role anon;
select pg_temp.raises('visiteur : aucune inscription',
  $q$select public.add_student(current_setting('t.a')::uuid, 'PIRATE', null, null)$q$, 'permission denied');
reset role;
