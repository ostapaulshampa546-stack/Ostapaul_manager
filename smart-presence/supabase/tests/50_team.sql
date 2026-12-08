-- Tests de l'étape 4b (équipe) — données FICTIVES.
\set QUIET on
set client_min_messages = notice;
reset role;
select set_config('request.jwt.claims', '', false);

create function pg_temp.ok(p_name text, p_cond boolean) returns void language plpgsql as $$
begin
  if coalesce(p_cond, false) then raise notice 'PASS %', p_name; else raise notice 'FAIL %', p_name; end if;
end $$;
create function pg_temp.login(p_user uuid, p_aal text default 'aal1', p_pending boolean default false) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user, 'aal', p_aal, 'role', 'authenticated',
    'app_metadata', json_build_object('must_change_password', p_pending))::text, false);
$$;
create function pg_temp.raises(p_name text, p_sql text, p_expect text) returns void language plpgsql as $$
begin
  execute p_sql;
  raise notice 'FAIL % (aucune erreur)', p_name;
exception when others then
  if sqlerrm ilike '%' || p_expect || '%' then raise notice 'PASS %', p_name;
  else raise notice 'FAIL % (erreur inattendue : %)', p_name, sqlerrm; end if;
end $$;
create function pg_temp.hashes(p_seed text) returns text[] language sql as $$
  select array_agg(encode(sha256((p_seed || i)::bytea), 'hex')) from generate_series(1, 8) i $$;

-- Personnes fictives : f1 propriétaire, f2 et f5 administrateurs, f3 secrétariat, f4 enseignant
insert into auth.users (id) select ('00000000-0000-0000-0000-000000000bf' || i)::uuid from generate_series(1, 5) i;
insert into public.profiles (user_id, phone, full_name)
select ('00000000-0000-0000-0000-000000000bf' || i)::uuid, '+24397100000' || i, 'Membre Fictif ' || i
from generate_series(1, 5) i;

set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000bf1', 'aal2');
select set_config('test.s', public.create_school('École fictive équipe', 2026)::text, false);
select public.create_classes(current_setting('test.s')::uuid, 'P', 1, array['A', 'B']);
reset role;
insert into public.school_members (school_id, user_id, role) values
  (current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf2', 'administrateur'),
  (current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf5', 'administrateur'),
  (current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf3', 'secretariat'),
  (current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf4', 'enseignant');
select set_config('test.a', (select id::text from public.classes where school_id = current_setting('test.s')::uuid and section = 'A'), false);
select set_config('test.b', (select id::text from public.classes where school_id = current_setting('test.s')::uuid and section = 'B'), false);

-- ---------------------------------------------------------------- ajout d'un membre
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000bf2', 'aal2');
select pg_temp.raises('un administrateur ne crée pas d''administrateur',
  $q$select public.authorize_new_member(current_setting('test.s')::uuid, '0971000099', 'Nouvel Admin', 'administrateur')$q$, 'ce rôle');
select pg_temp.raises('personne ne crée de propriétaire',
  $q$select public.authorize_new_member(current_setting('test.s')::uuid, '0971000099', 'Nouveau', 'proprietaire')$q$, 'ce rôle');
select pg_temp.raises('numéro déjà utilisé refusé',
  $q$select public.authorize_new_member(current_setting('test.s')::uuid, '+243971000003', 'Doublon', 'enseignant')$q$, 'déjà un compte');
select pg_temp.raises('numéro invalide refusé',
  $q$select public.authorize_new_member(current_setting('test.s')::uuid, '12345', 'Mauvais Numero', 'enseignant')$q$, 'Numéro invalide');
select set_config('test.inv', public.authorize_new_member(current_setting('test.s')::uuid, '0971000099', '  Enseignant Nouveau ', 'enseignant')::text, false);
select pg_temp.ok('l''administrateur autorise l''ajout d''un enseignant', current_setting('test.inv') <> '');
select set_config('test.inv2', public.authorize_new_member(current_setting('test.s')::uuid, '0971000098', 'Agent Nouveau', 'agent_scan')::text, false);
select pg_temp.raises('l''autorisation ne rattache rien elle-même (relais serveur interdit)',
  $q$select public.sp_srv_complete_new_member(current_setting('test.inv')::uuid, '00000000-0000-0000-0000-000000000bf4')$q$, 'permission denied');

select pg_temp.login('00000000-0000-0000-0000-000000000bf3');
select pg_temp.raises('le secrétariat n''ajoute personne',
  $q$select public.authorize_new_member(current_setting('test.s')::uuid, '0971000097', 'Pirate', 'agent_scan')$q$, 'ce rôle');
select pg_temp.login('00000000-0000-0000-0000-000000000bf1', 'aal1');
select pg_temp.raises('le propriétaire sans double authentification n''ajoute personne',
  $q$select public.authorize_new_member(current_setting('test.s')::uuid, '0971000097', 'Pirate', 'agent_scan')$q$, 'ce rôle');

-- Le serveur crée le compte puis rattache
reset role;
set role service_role;
select pg_temp.ok('le serveur lit le numéro et le nom autorisés',
  (select public.sp_srv_invite_details(current_setting('test.inv')::uuid) ->> 'phone') = '+243971000099');
reset role;
insert into auth.users (id, raw_app_meta_data) values ('00000000-0000-0000-0000-000000000bf6', '{"must_change_password": true}');
set role service_role;
select public.sp_srv_create_profile('00000000-0000-0000-0000-000000000bf6', '+243971000099', 'Enseignant Nouveau', pg_temp.hashes('f6'));
select public.sp_srv_complete_new_member(current_setting('test.inv')::uuid, '00000000-0000-0000-0000-000000000bf6');
select pg_temp.ok('nouveau membre rattaché comme enseignant',
  (select role from public.school_members where user_id = '00000000-0000-0000-0000-000000000bf6') = 'enseignant');
select pg_temp.ok('ajout inscrit au journal au nom de l''administrateur',
  exists (select 1 from public.audit_log where action = 'membre.ajout'
          and actor_id = '00000000-0000-0000-0000-000000000bf2' and details ->> 'role' = 'enseignant'));
select pg_temp.raises('une autorisation ne sert qu''une fois',
  $q$select public.sp_srv_complete_new_member(current_setting('test.inv')::uuid, '00000000-0000-0000-0000-000000000bf6')$q$, 'déjà utilisée');
select pg_temp.raises('le compte doit correspondre au numéro autorisé',
  $q$select public.sp_srv_complete_new_member(current_setting('test.inv2')::uuid, '00000000-0000-0000-0000-000000000bf4')$q$, 'ne correspond pas');

-- ---------------------------------------------------------------- mot de passe provisoire
reset role;
insert into public.class_teachers (class_id, user_id) values (current_setting('test.a')::uuid, '00000000-0000-0000-0000-000000000bf6');
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000bf6', 'aal1', true);
select pg_temp.ok('mot de passe provisoire non changé : aucun droit, rien de visible',
  private.my_role(current_setting('test.s')::uuid) is null and not exists (select 1 from public.classes));
select pg_temp.login('00000000-0000-0000-0000-000000000bf6', 'aal1', false);
select pg_temp.ok('après changement : enseignant, voit sa classe seulement',
  private.my_role(current_setting('test.s')::uuid) = 'enseignant' and (select count(*) from public.classes) = 1);
reset role;
delete from public.class_teachers where user_id = '00000000-0000-0000-0000-000000000bf6';
set role authenticated;

-- ---------------------------------------------------------------- rôles
select pg_temp.login('00000000-0000-0000-0000-000000000bf2', 'aal2');
select pg_temp.raises('un administrateur ne change pas le rôle d''un autre administrateur',
  $q$select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf5', 'secretariat')$q$, 'ce rôle');
select pg_temp.raises('un administrateur ne touche pas au propriétaire',
  $q$select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf1', 'enseignant')$q$, 'ce rôle');
select pg_temp.raises('un administrateur ne promeut pas en administrateur',
  $q$select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf3', 'administrateur')$q$, 'ce rôle');
select pg_temp.raises('personne ne change son propre rôle',
  $q$select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf2', 'secretariat')$q$, 'propre rôle');
select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf3', 'agent_scan');
select pg_temp.ok('secrétariat devenu agent de scan, inscrit au journal',
  (select role from public.school_members where school_id = current_setting('test.s')::uuid and user_id = '00000000-0000-0000-0000-000000000bf3') = 'agent_scan'
  and exists (select 1 from public.audit_log where action = 'membre.role' and details ->> 'apres' = 'agent_scan'));
select pg_temp.login('00000000-0000-0000-0000-000000000bf1', 'aal2');
select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf3', 'secretariat');
select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf5', 'secretariat');
select pg_temp.ok('le propriétaire gère les administrateurs',
  (select role from public.school_members where school_id = current_setting('test.s')::uuid and user_id = '00000000-0000-0000-0000-000000000bf5') = 'secretariat');
select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf5', 'administrateur');

-- ---------------------------------------------------------------- classes d'un enseignant
select pg_temp.login('00000000-0000-0000-0000-000000000bf2', 'aal2');
select public.set_teacher_classes(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf4',
  array[current_setting('test.a')::uuid, current_setting('test.b')::uuid]);
select pg_temp.ok('enseignant affecté à 2 classes',
  (select count(*) from public.class_teachers where user_id = '00000000-0000-0000-0000-000000000bf4') = 2);
select public.set_teacher_classes(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf4',
  array[current_setting('test.b')::uuid]);
select pg_temp.ok('la nouvelle liste remplace l''ancienne (1 classe)',
  (select array_agg(class_id) from public.class_teachers where user_id = '00000000-0000-0000-0000-000000000bf4')
  = array[current_setting('test.b')::uuid]);
select pg_temp.raises('seul un enseignant reçoit des classes',
  $q$select public.set_teacher_classes(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf3', array[current_setting('test.a')::uuid])$q$, 'pas enseignant');
select pg_temp.raises('classe d''une autre école refusée',
  $q$select public.set_teacher_classes(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf4', array[gen_random_uuid()])$q$, 'Classe inconnue');
select pg_temp.login('00000000-0000-0000-0000-000000000bf4');
select pg_temp.ok('l''enseignant voit sa classe', (select count(*) from public.classes) = 1);
select pg_temp.login('00000000-0000-0000-0000-000000000bf2', 'aal2');
select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf4', 'agent_scan');
select pg_temp.ok('un ancien enseignant perd ses classes',
  not exists (select 1 from public.class_teachers where user_id = '00000000-0000-0000-0000-000000000bf4'));
select public.change_member_role(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf4', 'enseignant');

-- ---------------------------------------------------------------- désactivation
select public.set_member_active(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf3', false);
select pg_temp.login('00000000-0000-0000-0000-000000000bf3');
select pg_temp.ok('membre désactivé : plus aucun droit', private.my_role(current_setting('test.s')::uuid) is null);
select pg_temp.login('00000000-0000-0000-0000-000000000bf2', 'aal2');
select public.set_member_active(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf3', true);
select pg_temp.ok('membre réactivé', (select active from public.school_members where user_id = '00000000-0000-0000-0000-000000000bf3'));
select pg_temp.raises('un administrateur ne désactive pas le propriétaire',
  $q$select public.set_member_active(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf1', false)$q$, 'ce membre');
select pg_temp.raises('personne ne se désactive soi-même',
  $q$select public.set_member_active(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf2', false)$q$, 'vous-même');

-- ---------------------------------------------------------------- liste de l'équipe
reset role;
insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-000000000bf2');
insert into auth.sessions (user_id) values ('00000000-0000-0000-0000-000000000bf2');
set role authenticated;
select pg_temp.ok('liste : 6 membres, propriétaire en premier',
  (select count(*) from public.list_members(current_setting('test.s')::uuid)) = 6
  and (select role from public.list_members(current_setting('test.s')::uuid) limit 1) = 'proprietaire');
select pg_temp.ok('liste : double authentification et première connexion indiquées',
  (select mfa_active from public.list_members(current_setting('test.s')::uuid) where user_id = '00000000-0000-0000-0000-000000000bf2')
  and (select first_login_pending from public.list_members(current_setting('test.s')::uuid) where user_id = '00000000-0000-0000-0000-000000000bf6'));
select pg_temp.login('00000000-0000-0000-0000-000000000bf3');
select pg_temp.raises('le secrétariat ne voit pas la liste de l''équipe',
  $q$select * from public.list_members(current_setting('test.s')::uuid)$q$, 'Réservé');

-- ---------------------------------------------------------------- mot de passe oublié niveau 1
select pg_temp.login('00000000-0000-0000-0000-000000000bf2', 'aal2');
select pg_temp.raises('un administrateur ne réinitialise pas un autre administrateur',
  $q$select public.authorize_member_password_reset(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf5')$q$, 'ce membre');
select pg_temp.raises('un administrateur ne réinitialise pas le propriétaire',
  $q$select public.authorize_member_password_reset(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf1')$q$, 'ce membre');
select set_config('test.r', public.authorize_member_password_reset(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf6')::text, false);
reset role; set role service_role;
select pg_temp.ok('le serveur retrouve la personne visée par la réinitialisation',
  public.sp_srv_level1_reset_target(current_setting('test.r')::uuid) = '00000000-0000-0000-0000-000000000bf6');
reset role; set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000bf1', 'aal2');
select pg_temp.ok('le propriétaire réinitialise un administrateur',
  public.authorize_member_password_reset(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf5') is not null);

-- ---------------------------------------------------------------- double authentification perdue
select pg_temp.login('00000000-0000-0000-0000-000000000bf2', 'aal2');
select pg_temp.raises('un administrateur ne retire pas la double authentification du propriétaire',
  $q$select public.authorize_member_mfa_reset(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf1')$q$, 'ce membre');
select pg_temp.raises('ni la sienne',
  $q$select public.authorize_member_mfa_reset(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf2')$q$, 'propre');
select pg_temp.login('00000000-0000-0000-0000-000000000bf1', 'aal2');
select set_config('test.m', public.authorize_member_mfa_reset(current_setting('test.s')::uuid, '00000000-0000-0000-0000-000000000bf2')::text, false);
select pg_temp.raises('le retrait lui-même est réservé au serveur',
  $q$select public.sp_srv_complete_mfa_reset(current_setting('test.m')::uuid)$q$, 'permission denied');
reset role; set role service_role;
select public.sp_srv_complete_mfa_reset(current_setting('test.m')::uuid);
reset role;
select pg_temp.ok('double authentification retirée et sessions fermées',
  not exists (select 1 from auth.mfa_factors where user_id = '00000000-0000-0000-0000-000000000bf2')
  and not exists (select 1 from auth.sessions where user_id = '00000000-0000-0000-0000-000000000bf2'));
set role service_role;
select pg_temp.raises('une autorisation de retrait ne sert qu''une fois',
  $q$select public.sp_srv_complete_mfa_reset(current_setting('test.m')::uuid)$q$, 'expiré');
select pg_temp.ok('la personne est prévenue et c''est inscrit au journal',
  exists (select 1 from public.notifications where user_id = '00000000-0000-0000-0000-000000000bf2' and message ilike '%double authentification%')
  and exists (select 1 from public.audit_log where action = 'double_auth.retrait' and target = '00000000-0000-0000-0000-000000000bf2'));

-- ---------------------------------------------------------------- visiteur
reset role;
set role anon;
select pg_temp.raises('visiteur : aucun ajout de membre',
  $q$select public.authorize_new_member(current_setting('test.s')::uuid, '0971000096', 'Pirate', 'agent_scan')$q$, 'permission denied');
reset role;
