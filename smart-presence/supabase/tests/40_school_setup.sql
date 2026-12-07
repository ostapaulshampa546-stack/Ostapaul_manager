-- Tests de l'étape 4a (école, options, classes) — données FICTIVES.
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

insert into auth.users (id) values ('00000000-0000-0000-0000-0000000000e1'), ('00000000-0000-0000-0000-0000000000e2'),
                                   ('00000000-0000-0000-0000-0000000000e3');
insert into public.profiles (user_id, phone, full_name) values
  ('00000000-0000-0000-0000-0000000000e1', '+243970000001', 'Fondateur Fictif'),
  ('00000000-0000-0000-0000-0000000000e2', '+243970000002', 'Secrétaire Fictive');

set role authenticated;
-- ---------------------------------------------------------------- création de l'école
select pg_temp.login('00000000-0000-0000-0000-0000000000e1', 'aal1');
select pg_temp.raises('créer une école exige la double authentification',
  $q$select public.create_school('Complexe scolaire fictif', 2026)$q$, 'double authentification');
select pg_temp.login('00000000-0000-0000-0000-0000000000e3', 'aal2');
select pg_temp.raises('créer une école exige un profil',
  $q$select public.create_school('Sans profil', 2026)$q$, 'Profil');

select pg_temp.login('00000000-0000-0000-0000-0000000000e1', 'aal2');
select set_config('test.school', public.create_school('  Complexe scolaire fictif  ', 2026)::text, false);
select pg_temp.ok('école créée, le créateur en est propriétaire',
  private.my_role(current_setting('test.school')::uuid) = 'proprietaire');
select pg_temp.ok('nom nettoyé, réglages par défaut (07:30, 60 élèves)',
  (select name = 'Complexe scolaire fictif' and late_time = '07:30' and max_class_size = 60
   from public.schools where id = current_setting('test.school')::uuid));
select pg_temp.ok('année 2026-2027 créée : du 1er septembre 2026 au 2 juillet 2027',
  (select label = '2026-2027' and starts_on = '2026-09-01' and ends_on = '2027-07-02' and status = 'active'
   from public.school_years where school_id = current_setting('test.school')::uuid));
select public.create_school('Deuxième école fictive', 2026);
select public.create_school('Troisième école fictive', 2026);
select pg_temp.raises('3 écoles au plus par personne',
  $q$select public.create_school('Quatrième école fictive', 2026)$q$, '3 écoles');

-- ---------------------------------------------------------------- classes
select pg_temp.ok('4e primaire, sections A, B, C : 3 classes créées',
  public.create_classes(current_setting('test.school')::uuid, 'P', 4, array['a', 'B', ' c ']) = 3);
select pg_temp.ok('ajouter C et D : seule D est nouvelle',
  public.create_classes(current_setting('test.school')::uuid, 'P', 4, array['C', 'D']) = 1);
select public.create_classes(current_setting('test.school')::uuid, 'E', 7, array['A', 'B']);
select pg_temp.raises('une 7e ne peut pas être « primaire »',
  $q$select public.create_classes(current_setting('test.school')::uuid, 'P', 7, array['A'])$q$, 'check');
select pg_temp.raises('humanités sans option refusées',
  $q$select public.create_classes(current_setting('test.school')::uuid, 'H', 2, array['A'])$q$, 'check');
select pg_temp.raises('il faut au moins une section',
  $q$select public.create_classes(current_setting('test.school')::uuid, 'P', 1, array[' '])$q$, 'sections');

-- ---------------------------------------------------------------- options des humanités
select set_config('test.option', public.save_option(current_setting('test.school')::uuid, 'ped', 'Pédagogie générale')::text, false);
select pg_temp.ok('option enregistrée en majuscules (PED)',
  (select code from public.humanities_options where id = current_setting('test.option')::uuid) = 'PED');
select public.create_classes(current_setting('test.school')::uuid, 'H', 2, array['A'], current_setting('test.option')::uuid);
select pg_temp.ok('2e humanités PED A créée (code 2H-PED-A)',
  exists (select 1 from public.class_overview where option_code = 'PED' and level = 2 and section = 'A'));
select public.save_option(current_setting('test.school')::uuid, 'PED', 'Pédagogie', false);
select pg_temp.raises('option désactivée : plus de nouvelles classes',
  $q$select public.create_classes(current_setting('test.school')::uuid, 'H', 3, array['A'], current_setting('test.option')::uuid)$q$, 'désactivée');
select pg_temp.raises('code d''option invalide refusé',
  $q$select public.save_option(current_setting('test.school')::uuid, 'P3D!', 'Mauvais')$q$, 'check');

select pg_temp.ok('vue des classes : effectif par défaut 60, 0 élève',
  (select bool_and(capacity = 60 and students = 0) and count(*) = 7 from public.class_overview
   where school_id = current_setting('test.school')::uuid));

-- ---------------------------------------------------------------- réglages
select public.update_school_settings(current_setting('test.school')::uuid, 'Complexe scolaire fictif', '07:45', 50, 'Africa/Lubumbashi');
select pg_temp.ok('réglages modifiés (retard 07:45, 50 élèves, Lubumbashi)',
  (select late_time = '07:45' and max_class_size = 50 and timezone = 'Africa/Lubumbashi'
   from public.schools where id = current_setting('test.school')::uuid));
select pg_temp.ok('réglages inscrits au journal avec l''avant et l''après',
  exists (select 1 from public.audit_log where action = 'ecole.reglages'
          and details -> 'avant' ->> 'retard' = '07:30:00' and details -> 'apres' ->> 'retard' = '07:45:00'));
select pg_temp.raises('effectif maximum hors limites refusé',
  $q$select public.update_school_settings(current_setting('test.school')::uuid, 'X Y', '07:30', 500, 'Africa/Kinshasa')$q$, 'check');

-- ---------------------------------------------------------------- effectif, suppression
reset role;
insert into public.students (id, school_id, last_name)
values ('50000000-0000-0000-0000-0000000000e1', current_setting('test.school')::uuid, 'ELEVE');
insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule)
select c.school_id, c.year_id, c.id, '50000000-0000-0000-0000-0000000000e1', 1, 'x'
from public.classes c where c.school_id = current_setting('test.school')::uuid and c.cycle = 'P' and c.section = 'A';
set role authenticated;

select pg_temp.raises('une classe avec élèves ne peut pas être supprimée',
  $q$select public.delete_class(id) from public.classes where school_id = current_setting('test.school')::uuid and cycle = 'P' and section = 'A'$q$, 'a des élèves');
select pg_temp.raises('effectif propre inférieur au nombre d''élèves refusé',
  $q$select public.set_class_capacity(id, 0) from public.classes where school_id = current_setting('test.school')::uuid and cycle = 'P' and section = 'A'$q$, 'compte déjà');
select public.set_class_capacity(id, 40) from public.classes where school_id = current_setting('test.school')::uuid and cycle = 'P' and section = 'B';
select pg_temp.ok('effectif propre d''une classe : 40',
  (select capacity from public.class_overview where school_id = current_setting('test.school')::uuid and cycle = 'P' and section = 'B') = 40);
select public.delete_class(id) from public.classes where school_id = current_setting('test.school')::uuid and cycle = 'P' and section = 'D';
select pg_temp.ok('classe vide supprimée et inscrite au journal',
  not exists (select 1 from public.classes where school_id = current_setting('test.school')::uuid and section = 'D')
  and exists (select 1 from public.audit_log where action = 'classe.suppression' and target = '4PD'));

-- ---------------------------------------------------------------- droits
reset role;
insert into public.school_members (school_id, user_id, role)
values (current_setting('test.school')::uuid, '00000000-0000-0000-0000-0000000000e2', 'secretariat');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000000e2');
select pg_temp.raises('le secrétariat ne crée pas de classes',
  $q$select public.create_classes(current_setting('test.school')::uuid, 'P', 1, array['A'])$q$, 'Réservé');
select pg_temp.raises('le secrétariat ne change pas les réglages',
  $q$select public.update_school_settings(current_setting('test.school')::uuid, 'Pirate', '09:00', 60, 'Africa/Kinshasa')$q$, 'Réservé');
select pg_temp.ok('le secrétariat voit les classes',
  (select count(*) from public.class_overview where school_id = current_setting('test.school')::uuid) = 6);
select pg_temp.login('00000000-0000-0000-0000-0000000000e1', 'aal1');
select pg_temp.raises('le propriétaire sans double authentification ne peut rien modifier',
  $q$select public.create_classes(current_setting('test.school')::uuid, 'P', 1, array['A'])$q$, 'Réservé');
select pg_temp.login('00000000-0000-0000-0000-0000000000a1', 'aal2');
select pg_temp.raises('le propriétaire d''une autre école ne peut rien modifier ici',
  $q$select public.save_option(current_setting('test.school')::uuid, 'HACK', 'Pirate')$q$, 'Réservé');
select pg_temp.ok('ni voir les classes d''une autre école',
  not exists (select 1 from public.class_overview where school_id = current_setting('test.school')::uuid));
reset role;
set role anon;
select pg_temp.raises('visiteur : aucune création d''école',
  $q$select public.create_school('Pirate', 2026)$q$, 'permission denied');
reset role;
