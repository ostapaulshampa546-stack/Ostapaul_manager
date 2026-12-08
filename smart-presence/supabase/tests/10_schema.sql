-- Tests de l'étape 2 — données FICTIVES uniquement.
\set QUIET on
set client_min_messages = notice;

create function pg_temp.ok(p_name text, p_cond boolean) returns void language plpgsql as $$
begin
  if coalesce(p_cond, false) then raise notice 'PASS %', p_name; else raise notice 'FAIL %', p_name; end if;
end $$;

-- Connexion simulée : utilisateur + niveau (aal1 = mot de passe, aal2 = double authentification)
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

-- ---------------------------------------------------------------- données
insert into auth.users (id) values
  ('00000000-0000-0000-0000-0000000000a1'),  -- propriétaire école A
  ('00000000-0000-0000-0000-0000000000a2'),  -- secrétariat A
  ('00000000-0000-0000-0000-0000000000a3'),  -- enseignant A (4PB seulement)
  ('00000000-0000-0000-0000-0000000000a4'),  -- agent de scan A
  ('00000000-0000-0000-0000-0000000000b1');  -- propriétaire école B

insert into public.profiles (user_id, phone, full_name) values
  ('00000000-0000-0000-0000-0000000000a1', '+243810000001', 'Propriétaire Fictif');

insert into public.schools (id, name) values
  ('10000000-0000-0000-0000-00000000000a', 'École Fictive A'),
  ('10000000-0000-0000-0000-00000000000b', 'École Fictive B');

insert into public.school_members (school_id, user_id, role) values
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a1', 'proprietaire'),
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a2', 'secretariat'),
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a3', 'enseignant'),
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a4', 'agent_scan'),
  ('10000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-0000000000b1', 'proprietaire');

insert into public.school_years (id, school_id, start_year, starts_on, ends_on) values
  ('20000000-0000-0000-0000-00000000000a', '10000000-0000-0000-0000-00000000000a', 2026, '2026-09-01', '2027-07-02'),
  ('20000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-00000000000b', 2026, '2026-09-01', '2027-07-02');

insert into public.humanities_options (id, school_id, code, name) values
  ('30000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', 'PED', 'Pédagogie générale');

insert into public.classes (id, school_id, year_id, cycle, level, option_id, section, capacity) values
  ('40000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', 'P', 4, null, 'B', null),
  ('40000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', 'E', 7, null, 'B', null),
  ('40000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', 'H', 2, '30000000-0000-0000-0000-000000000001', 'A', 2),
  ('40000000-0000-0000-0000-0000000000b1', '10000000-0000-0000-0000-00000000000b', '20000000-0000-0000-0000-00000000000b', 'P', 1, null, 'A', null);

insert into public.class_teachers values
  ('40000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000a3');

-- Élèves de 4PB inscrits dans le désordre (accents, casse)
insert into public.students (id, school_id, last_name, post_name, first_name) values
  ('50000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-00000000000a', 'MUKENDI', 'Kabasele', 'Joël'),
  ('50000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-00000000000a', 'Élonga',  'Bofaya',   'Sarah'),
  ('50000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-00000000000a', 'KABONGO', 'MUKENDI',  'Grâce'),
  ('50000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-00000000000a', 'KABONGO', 'Ilunga',   'Paul'),
  ('50000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-00000000000a', 'TSHIMANGA', null,     'David'),
  ('50000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-00000000000a', 'AMISI',   'Lokombe',  'Ruth'),
  ('50000000-0000-0000-0000-0000000000b1', '10000000-0000-0000-0000-00000000000b', 'NZUZI',   'Mavinga',  'Esther');

insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule)
select '10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a',
       '40000000-0000-0000-0000-000000000001', id, 1, 'x'
from public.students where id in ('50000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000002',
  '50000000-0000-0000-0000-000000000003','50000000-0000-0000-0000-000000000004');
insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule) values
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '40000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000005', 1, 'x'),
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '40000000-0000-0000-0000-000000000003', '50000000-0000-0000-0000-000000000006', 1, 'x'),
  ('10000000-0000-0000-0000-00000000000b', '20000000-0000-0000-0000-00000000000b', '40000000-0000-0000-0000-0000000000b1', '50000000-0000-0000-0000-0000000000b1', 1, 'x');

-- ---------------------------------------------------------------- matricules
select pg_temp.ok('le rang et le matricule ne sont pas choisis par l''appelant',
  not exists (select 1 from public.enrollments where matricule = 'x'));

select private.recalculate_matricules('20000000-0000-0000-0000-00000000000a');

select pg_temp.ok('4PB : ordre alphabétique nom, postnom, prénom (accents ignorés)',
  (select string_agg(s.last_name || ' ' || coalesce(s.post_name,'') || '=' || e.matricule, ', ' order by e.rank)
   from public.enrollments e join public.students s on s.id = e.student_id
   where e.class_id = '40000000-0000-0000-0000-000000000001')
  = 'Élonga Bofaya=4PB-001/26-27, KABONGO Ilunga=4PB-002/26-27, KABONGO MUKENDI=4PB-003/26-27, MUKENDI Kabasele=4PB-004/26-27');
select pg_temp.ok('format Éducation de base : 7EB-001/26-27',
  exists (select 1 from public.enrollments where matricule = '7EB-001/26-27'));
select pg_temp.ok('format Humanités : 2H-PED-A-001/26-27',
  exists (select 1 from public.enrollments where matricule = '2H-PED-A-001/26-27'));
select pg_temp.ok('l''autre école n''est pas touchée par le recalcul',
  (select matricule from public.enrollments where student_id = '50000000-0000-0000-0000-0000000000b1') = '1PA-001/26-27');

select private.freeze_matricules('20000000-0000-0000-0000-00000000000a');
select pg_temp.raises('après le gel, un matricule ne peut plus changer',
  $q$update public.enrollments set rank = 9 where class_id = '40000000-0000-0000-0000-000000000001' and rank = 1$q$, 'figés');
select pg_temp.raises('après le gel, le recalcul est refusé',
  $q$select private.recalculate_matricules('20000000-0000-0000-0000-00000000000a')$q$, 'déjà figée');

insert into public.students (id, school_id, last_name, post_name, first_name) values
  ('50000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-00000000000a', 'ABEDI', 'Kasongo', 'Marie');
insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule) values
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '40000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000007', 1, 'x');
select pg_temp.ok('un nouvel élève reçoit le numéro suivant (même si son nom commence par A)',
  (select matricule from public.enrollments where student_id = '50000000-0000-0000-0000-000000000007') = '4PB-005/26-27');

-- ---------------------------------------------------------------- effectif
insert into public.students (id, school_id, last_name) values
  ('50000000-0000-0000-0000-000000000008', '10000000-0000-0000-0000-00000000000a', 'BOLAMBA'),
  ('50000000-0000-0000-0000-000000000009', '10000000-0000-0000-0000-00000000000a', 'LUSAMBA');
insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule) values
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '40000000-0000-0000-0000-000000000003', '50000000-0000-0000-0000-000000000008', 1, 'x');
select pg_temp.raises('effectif maximum de la classe respecté',
  $q$insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule) values
     ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '40000000-0000-0000-0000-000000000003', '50000000-0000-0000-0000-000000000009', 1, 'x')$q$,
  'Classe complète');
select pg_temp.raises('un élève de l''école B ne peut pas entrer dans une classe de l''école A',
  $q$insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule) values
     ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '40000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-0000000000b1', 1, 'x')$q$,
  'n''appartient pas');
select pg_temp.raises('une classe des humanités doit avoir une option',
  $q$insert into public.classes (school_id, year_id, cycle, level, section) values
     ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', 'H', 1, 'A')$q$, 'check');
select pg_temp.raises('pas de photo sans accord enregistré',
  $q$update public.students set photo_path = 'x.jpg' where id = '50000000-0000-0000-0000-000000000001'$q$, 'check');

-- ---------------------------------------------------------------- cartes
create temp table t_token as
select private.issue_card(e.id) as token, e.id as enrollment_id
from public.enrollments e where e.student_id = '50000000-0000-0000-0000-000000000003';

select pg_temp.ok('le jeton fait 256 bits (43 caractères, sans nom ni matricule)',
  (select length(token) = 43 and token ~ '^[A-Za-z0-9_-]+$' from t_token));
select pg_temp.ok('seul le haché SHA-256 du jeton est enregistré',
  (select c.token_hash = extensions.digest(t.token, 'sha256') from public.cards c join t_token t using (enrollment_id)));
select pg_temp.ok('le jeton en clair n''apparaît nulle part dans la carte',
  (select position(t.token in c::text) = 0 from public.cards c join t_token t using (enrollment_id)));
select pg_temp.ok('expiration : fin du 2 juillet 2027 (heure de Kinshasa)',
  (select expires_at = timestamptz '2027-07-03 00:00:00+01' from public.cards c join t_token t using (enrollment_id)));

select private.issue_card(enrollment_id, 'perdue') from t_token;
select pg_temp.ok('carte perdue : l''ancienne est révoquée, une seule carte active',
  (select count(*) filter (where revoked_at is null) = 1 and count(*) = 2
   from public.cards c join t_token t using (enrollment_id)));

-- ---------------------------------------------------------------- journal
select pg_temp.ok('le journal a enregistré recalcul, gel et cartes',
  (select count(*) >= 4 from public.audit_log where school_id = '10000000-0000-0000-0000-00000000000a'));
select pg_temp.raises('le journal ne peut pas être modifié (même par l''administrateur de la base)',
  $q$update public.audit_log set action = 'falsifié'$q$, 'ne peut pas');
select pg_temp.raises('le journal ne peut pas être effacé',
  $q$delete from public.audit_log$q$, 'ne peut pas');

-- ---------------------------------------------------------------- accès depuis le navigateur
-- Secrétariat de l'école A
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000000a2');
select pg_temp.ok('secrétariat A : voit les élèves de son école',
  (select count(*) from public.students) = 9);
select pg_temp.ok('secrétariat A : ne voit aucun élève de l''école B',
  not exists (select 1 from public.students where school_id = '10000000-0000-0000-0000-00000000000b'));
select pg_temp.raises('navigateur : aucune écriture directe (élève)',
  $q$insert into public.students (school_id, last_name) values ('10000000-0000-0000-0000-00000000000a', 'PIRATE')$q$, 'permission denied');
select pg_temp.raises('navigateur : aucune modification directe (présence)',
  $q$update public.attendance set status = 'present'$q$, 'permission denied');
select pg_temp.raises('navigateur : le haché du jeton n''est jamais lisible',
  $q$select token_hash from public.cards$q$, 'permission denied');
select pg_temp.raises('navigateur : les fonctions serveur internes sont interdites',
  $q$select private.issue_card('00000000-0000-0000-0000-000000000000')$q$, 'permission denied');
select pg_temp.ok('secrétariat : ne lit pas le journal (réservé à la direction)',
  (select count(*) from public.audit_log) = 0);

-- Enseignant A : seulement sa classe 4PB
select pg_temp.login('00000000-0000-0000-0000-0000000000a3');
select pg_temp.ok('enseignant : voit seulement sa classe',
  (select count(*) from public.classes) = 1);
select pg_temp.ok('enseignant : voit seulement les élèves de sa classe (5)',
  (select count(*) from public.students) = 5);
select pg_temp.ok('enseignant : ne voit pas les cartes',
  (select count(*) from public.cards) = 0);

-- Agent de scan : rien à lire (le scan passera par la fonction serveur)
select pg_temp.login('00000000-0000-0000-0000-0000000000a4');
select pg_temp.ok('agent de scan : ne voit aucune liste d''élèves',
  (select count(*) from public.students) = 0);

-- Propriétaire B
select pg_temp.login('00000000-0000-0000-0000-0000000000b1');
select pg_temp.ok('propriétaire sans double authentification : ne voit rien',
  not exists (select 1 from public.schools));
select pg_temp.login('00000000-0000-0000-0000-0000000000b1', 'aal2');
select pg_temp.ok('propriétaire B : voit seulement son école',
  (select string_agg(name, ',') from public.schools) = 'École Fictive B');
select pg_temp.ok('propriétaire B : ne voit pas le journal de l''école A',
  not exists (select 1 from public.audit_log where school_id = '10000000-0000-0000-0000-00000000000a'));

-- Inconnu (non connecté)
reset role;
set role anon;
select pg_temp.raises('visiteur non connecté : aucun accès',
  $q$select * from public.students$q$, 'permission denied');
reset role;
select set_config('request.jwt.claims', '', false);

-- ---------------------------------------------------------------- archivage
update public.school_years set status = 'archivee', archived_at = now()
where id = '20000000-0000-0000-0000-00000000000b';
select pg_temp.raises('année archivée : aucune présence ajoutée',
  $q$insert into public.attendance (school_id, year_id, class_id, enrollment_id, day, status)
     select school_id, year_id, class_id, id, '2027-01-10', 'present' from public.enrollments
     where year_id = '20000000-0000-0000-0000-00000000000b'$q$, 'lecture seule');
select pg_temp.raises('année archivée : aucune nouvelle carte',
  $q$select private.issue_card(id) from public.enrollments where year_id = '20000000-0000-0000-0000-00000000000b'$q$, 'archivée');

-- ---------------------------------------------------------------- changement de classe après le gel
select private.change_class(id, '40000000-0000-0000-0000-000000000002')
from public.enrollments where matricule = '4PB-002/26-27';
select pg_temp.ok('changement de classe après le gel : l''élève garde son matricule',
  (select class_id = '40000000-0000-0000-0000-000000000002' from public.enrollments where matricule = '4PB-002/26-27'));
insert into public.students (id, school_id, last_name) values
  ('50000000-0000-0000-0000-000000000010', '10000000-0000-0000-0000-00000000000a', 'BAKAJIKA'),
  ('50000000-0000-0000-0000-000000000011', '10000000-0000-0000-0000-00000000000a', 'MBUYI');
insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule) values
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '40000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000010', 1, 'x'),
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-00000000000a', '40000000-0000-0000-0000-000000000002', '50000000-0000-0000-0000-000000000011', 1, 'x');
select pg_temp.ok('le numéro libéré n''est pas redonné : nouvel élève en 4PB = 4PB-006',
  (select matricule from public.enrollments where student_id = '50000000-0000-0000-0000-000000000010') = '4PB-006/26-27');
select pg_temp.ok('nouvel élève en 7EB = 7EB-002 (l''élève arrivé garde 4PB-002)',
  (select matricule from public.enrollments where student_id = '50000000-0000-0000-0000-000000000011') = '7EB-002/26-27');
select pg_temp.raises('changement vers une classe complète refusé',
  $q$select private.change_class(id, '40000000-0000-0000-0000-000000000003') from public.enrollments where matricule = '4PB-001/26-27'$q$,
  'Classe complète');
select pg_temp.raises('changement vers une classe d''une autre école refusé',
  $q$select private.change_class(id, '40000000-0000-0000-0000-0000000000b1') from public.enrollments where matricule = '4PB-001/26-27'$q$,
  'même école');
select pg_temp.ok('le changement de classe est inscrit au journal',
  exists (select 1 from public.audit_log where action = 'eleve.changement_classe'));

-- ---------------------------------------------------------------- nouvelle année : nouveau matricule
update public.school_years set status = 'archivee', archived_at = now()
where id = '20000000-0000-0000-0000-00000000000a';
insert into public.school_years (id, school_id, start_year, starts_on, ends_on) values
  ('20000000-0000-0000-0000-0000000000a2', '10000000-0000-0000-0000-00000000000a', 2027, '2027-09-01', '2028-07-01');
insert into public.classes (id, school_id, year_id, cycle, level, section) values
  ('40000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-0000000000a2', 'P', 5, 'B');
-- Passage en 5PB de deux élèves de 4PB (KABONGO MUKENDI avait 4PB-003, ABEDI avait 4PB-005)
insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule) values
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-0000000000a2', '40000000-0000-0000-0000-000000000005', '50000000-0000-0000-0000-000000000003', 1, 'x'),
  ('10000000-0000-0000-0000-00000000000a', '20000000-0000-0000-0000-0000000000a2', '40000000-0000-0000-0000-000000000005', '50000000-0000-0000-0000-000000000007', 1, 'x');
select private.recalculate_matricules('20000000-0000-0000-0000-0000000000a2');
select pg_temp.ok('nouvelle année : nouveau matricule selon la nouvelle classe et l''ordre alphabétique',
  (select string_agg(matricule, ',' order by rank) from public.enrollments
   where year_id = '20000000-0000-0000-0000-0000000000a2') = '5PB-001/27-28,5PB-002/27-28');
select pg_temp.ok('ABEDI (4PB-005 l''an dernier) devient 5PB-001/27-28',
  (select matricule from public.enrollments where student_id = '50000000-0000-0000-0000-000000000007'
     and year_id = '20000000-0000-0000-0000-0000000000a2') = '5PB-001/27-28');
select pg_temp.ok('l''ancien matricule reste dans l''historique de l''année archivée',
  (select matricule from public.enrollments where student_id = '50000000-0000-0000-0000-000000000003'
     and year_id = '20000000-0000-0000-0000-00000000000a') = '4PB-003/26-27');
select pg_temp.ok('l''identifiant interne de l''élève ne change pas (un seul élève, deux années)',
  (select count(distinct year_id) = 2 and count(distinct student_id) = 1 from public.enrollments
   where student_id = '50000000-0000-0000-0000-000000000003'));
select pg_temp.raises('l''année archivée reste en lecture seule',
  $q$update public.enrollments set rank = 50 where year_id = '20000000-0000-0000-0000-00000000000a'$q$, 'lecture seule');
