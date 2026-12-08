-- Tests de l'étape 3a (comptes) — données FICTIVES uniquement.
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
-- Empreintes fictives de codes : sha256('code-N-utilisateur')
create function pg_temp.codes(p_seed text) returns bytea[] language sql as $$
  select array_agg(extensions.digest('code-' || i || '-' || p_seed, 'sha256') order by i) from generate_series(1, 8) i
$$;
create function pg_temp.code(p_seed text, i int) returns bytea language sql as $$
  select extensions.digest('code-' || i || '-' || p_seed, 'sha256')
$$;

-- ---------------------------------------------------------------- numéros
select pg_temp.ok('numéro : 0812345678 → +243812345678', private.normalize_phone('0812345678') = '+243812345678');
select pg_temp.ok('numéro : 00243 81 234 5678 → +243812345678', private.normalize_phone('00243 81 234 5678') = '+243812345678');
select pg_temp.ok('numéro : +243-81-234-5678 → +243812345678', private.normalize_phone('+243-81-234-5678') = '+243812345678');
select pg_temp.ok('numéro : 812345678 → +243812345678', private.normalize_phone('812345678') = '+243812345678');
select pg_temp.ok('numéro étranger ou incomplet refusé',
  private.normalize_phone('+33612345678') is null and private.normalize_phone('08123') is null);

-- ---------------------------------------------------------------- inscription
insert into auth.users (id) values
  ('00000000-0000-0000-0000-0000000000c1'), ('00000000-0000-0000-0000-0000000000c2'),
  ('00000000-0000-0000-0000-0000000000c3'), ('00000000-0000-0000-0000-0000000000f1');

select private.create_profile('00000000-0000-0000-0000-0000000000c1', '0991111111', 'Directeur Fictif', pg_temp.codes('c1'));
select pg_temp.ok('profil créé avec le numéro normalisé',
  (select phone from public.profiles where user_id = '00000000-0000-0000-0000-0000000000c1') = '+243991111111');
select pg_temp.ok('8 codes de secours enregistrés (empreintes seulement)',
  private.recovery_codes_left('00000000-0000-0000-0000-0000000000c1') = 8);
select pg_temp.ok('numéro déjà pris : indisponible (même écrit autrement)',
  not private.phone_available('+243 99 111 1111'));
select pg_temp.raises('numéro unique : second compte refusé',
  $q$select private.create_profile('00000000-0000-0000-0000-0000000000c2', '+243991111111', 'Autre', pg_temp.codes('c2'))$q$, 'duplicate');
select pg_temp.raises('il faut exactement 8 codes',
  $q$select private.create_profile('00000000-0000-0000-0000-0000000000c2', '0992222222', 'Autre', (pg_temp.codes('c2'))[1:7])$q$, '8 codes');
select pg_temp.raises('8 codes identiques refusés',
  $q$select private.create_profile('00000000-0000-0000-0000-0000000000c2', '0992222222', 'Autre', array_fill(pg_temp.code('c2',1), array[8]))$q$, '8 codes');
select pg_temp.ok('création de compte inscrite au journal',
  exists (select 1 from public.audit_log where action = 'compte.creation' and target = '00000000-0000-0000-0000-0000000000c1'));

-- ---------------------------------------------------------------- codes de secours (niveau 2)
select pg_temp.ok('mauvais code de secours : refusé',
  private.consume_recovery_code('0991111111', pg_temp.code('autre', 1)) is null);
select pg_temp.ok('bon code de secours : accepté',
  private.consume_recovery_code('0991111111', pg_temp.code('c1', 3)) = '00000000-0000-0000-0000-0000000000c1');
select pg_temp.ok('un code ne sert qu''une seule fois',
  private.consume_recovery_code('0991111111', pg_temp.code('c1', 3)) is null);
select pg_temp.ok('il reste 7 codes', private.recovery_codes_left('00000000-0000-0000-0000-0000000000c1') = 7);
select private.record_recovery_reset('00000000-0000-0000-0000-0000000000c1');
select private.replace_recovery_codes('00000000-0000-0000-0000-0000000000c1', pg_temp.codes('c1-bis'));
select pg_temp.ok('après réinitialisation : 8 nouveaux codes', private.recovery_codes_left('00000000-0000-0000-0000-0000000000c1') = 8);
select pg_temp.ok('les anciens codes ne marchent plus',
  private.consume_recovery_code('0991111111', pg_temp.code('c1', 4)) is null);
select pg_temp.ok('réinitialisation niveau 2 inscrite au journal et notifiée',
  exists (select 1 from public.audit_log where action = 'mot_de_passe.reinit_niveau2')
  and exists (select 1 from public.notifications where user_id = '00000000-0000-0000-0000-0000000000c1'));

-- ---------------------------------------------------------------- blocage après mots de passe faux
select private.record_attempt('connexion', '0993333333', null, '\x01', false) from generate_series(1, 4);
select pg_temp.ok('4 mots de passe faux : encore autorisé',
  (private.rate_check('connexion', '0993333333', null, '\x01') ->> 'allowed')::boolean);
select private.record_attempt('connexion', '0993333333', null, '\x01', false);
select pg_temp.ok('5 mots de passe faux : bloqué environ 15 minutes',
  (select not (r ->> 'allowed')::boolean and (r ->> 'retry_after_seconds')::int between 890 and 900
   from private.rate_check('connexion', '+243993333333', null, '\x02') r));
select pg_temp.ok('le blocage d''un numéro ne bloque pas les autres',
  (private.rate_check('connexion', '0994444444', null, '\x02') ->> 'allowed')::boolean);
select private.record_attempt('connexion', '0995555555', null, '\x03', false) from generate_series(1, 4);
select private.record_attempt('connexion', '0995555555', null, '\x03', true);
select private.record_attempt('connexion', '0995555555', null, '\x03', false) from generate_series(1, 4);
select pg_temp.ok('une connexion réussie remet le compteur à zéro',
  (private.rate_check('connexion', '0995555555', null, '\x03') ->> 'allowed')::boolean);
select private.record_attempt('connexion', '09960000' || lpad(i::text, 2, '0'), null, '\x04', false) from generate_series(1, 30) i;
select pg_temp.ok('30 échecs depuis une même adresse (numéros différents) : adresse bloquée',
  not (private.rate_check('connexion', '0997777777', null, '\x04') ->> 'allowed')::boolean);
select pg_temp.ok('numéro bloqué : les codes de secours sont bloqués aussi',
  private.rate_check('code_secours', '0993333333', null, '\x09') ->> 'allowed' = 'false');

-- ---------------------------------------------------------------- limite d'inscriptions
select private.record_attempt('inscription', null, '\xaa', '\x05', true) from generate_series(1, 3);
select pg_temp.ok('3 inscriptions par appareil et par heure, puis blocage',
  not (private.rate_check('inscription', null, '\xaa', '\x05') ->> 'allowed')::boolean);
select pg_temp.ok('un autre appareil sur la même adresse peut s''inscrire',
  (private.rate_check('inscription', null, '\xbb', '\x05') ->> 'allowed')::boolean);
select private.record_attempt('inscription', null, ('\x' || lpad(to_hex(i), 2, '0'))::bytea, '\x06', true) from generate_series(1, 20) i;
select pg_temp.ok('20 inscriptions par adresse et par heure, puis blocage',
  not (private.rate_check('inscription', null, '\xcc', '\x06') ->> 'allowed')::boolean);

-- ---------------------------------------------------------------- niveau 1 : un administrateur réinitialise
-- École A (essais de 10_schema) : a1 propriétaire, a2 secrétariat ; b1 propriétaire de B
insert into public.school_members (school_id, user_id, role) values
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000c3', 'administrateur'),
  ('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000b1', 'enseignant');

set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000000a1', 'aal1');
select pg_temp.raises('niveau 1 : refusé sans double authentification',
  $q$select public.authorize_member_password_reset('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a2')$q$, 'double authentification');
select pg_temp.login('00000000-0000-0000-0000-0000000000a1', 'aal2');
select pg_temp.ok('niveau 1 : le propriétaire réinitialise le secrétariat',
  public.authorize_member_password_reset('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a2') is not null);
select pg_temp.raises('niveau 1 : pas pour son propre compte',
  $q$select public.authorize_member_password_reset('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a1')$q$, 'propre mot de passe');
select pg_temp.raises('niveau 1 : pas pour une personne qui dirige une autre école',
  $q$select public.authorize_member_password_reset('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000b1')$q$, 'autre école');
select pg_temp.login('00000000-0000-0000-0000-0000000000a2');
select pg_temp.raises('niveau 1 : le secrétariat ne peut pas réinitialiser',
  $q$select public.authorize_member_password_reset('10000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-0000000000a3')$q$, 'Réservé');
select pg_temp.ok('la personne concernée voit sa notification',
  (select count(*) from public.notifications) = 1);
select pg_temp.login('00000000-0000-0000-0000-0000000000c3', 'aal2');
select pg_temp.ok('l''autre administrateur est prévenu aussi',
  exists (select 1 from public.notifications where message like '%administrateur de l''école%'));
select pg_temp.ok('on ne voit pas les notifications des autres',
  (select count(*) from public.notifications where user_id <> '00000000-0000-0000-0000-0000000000c3') = 0);
reset role;
select pg_temp.ok('niveau 1 : inscrit au journal de l''école',
  exists (select 1 from public.audit_log where action = 'mot_de_passe.reinit_niveau1'
          and school_id = '10000000-0000-0000-0000-00000000000a' and actor_id = '00000000-0000-0000-0000-0000000000a1'));
select private.complete_password_reset(id) from private.password_resets where level = 1;
select pg_temp.ok('niveau 1 : le serveur confirme le changement',
  (select status from private.password_resets where level = 1) = 'effectuee');

-- ---------------------------------------------------------------- niveau 3 : lettre du directeur, 48 heures
insert into private.platform_admins values ('00000000-0000-0000-0000-0000000000f1');
insert into public.profiles (user_id, phone, full_name) values
  ('00000000-0000-0000-0000-0000000000a2', '+243990000002', 'Secrétaire Fictive');
select pg_temp.raises('niveau 3 : réservé à l''équipe SMART PRESENCE',
  $q$select private.schedule_platform_reset('0990000002', '00000000-0000-0000-0000-0000000000a1', 'Lettre signée et cachetée, carte d''électeur vérifiée')$q$, 'Réservé');
select pg_temp.raises('niveau 3 : les pièces vérifiées doivent être décrites',
  $q$select private.schedule_platform_reset('0990000002', '00000000-0000-0000-0000-0000000000f1', '')$q$, 'pièces');
select set_config('test.reset', private.schedule_platform_reset('0990000002', '00000000-0000-0000-0000-0000000000f1',
  'Lettre signée et cachetée du directeur, carte d''électeur vérifiée')::text, false);
select pg_temp.ok('niveau 3 : prévu dans 48 heures',
  (select scheduled_for between now() + interval '47 hours 59 minutes' and now() + interval '48 hours 1 minute'
   from private.password_resets where id = current_setting('test.reset')::uuid));
select pg_temp.ok('niveau 3 : tous les administrateurs de l''école sont prévenus',
  (select count(distinct user_id) from public.notifications where message like '%48 heures%') = 3);
select pg_temp.raises('niveau 3 : impossible d''exécuter avant 48 heures',
  $q$select private.complete_password_reset(current_setting('test.reset')::uuid)$q$, 'pas encore');
select pg_temp.ok('niveau 3 : rien à exécuter avant l''échéance',
  not exists (select 1 from private.due_platform_resets()));

set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000000c2');
select pg_temp.raises('niveau 3 : un inconnu ne peut pas contester',
  $q$select public.contest_password_reset(current_setting('test.reset')::uuid)$q$, 'Seule');
select pg_temp.login('00000000-0000-0000-0000-0000000000c3', 'aal2');
select public.contest_password_reset(current_setting('test.reset')::uuid);
reset role;
select pg_temp.ok('niveau 3 : un administrateur conteste, la demande est bloquée',
  (select status from private.password_resets where id = current_setting('test.reset')::uuid) = 'contestee');

create temp table t_reset2 as
select private.schedule_platform_reset('0990000002', '00000000-0000-0000-0000-0000000000f1',
  'Nouvelle lettre signée et cachetée, pièce d''identité vérifiée') as id;
update private.password_resets set scheduled_for = now() - interval '1 minute' where id = (select id from t_reset2);
select pg_temp.ok('niveau 3 : après 48 heures, la demande est à exécuter',
  (select reset_id from private.due_platform_resets()) = (select id from t_reset2));
select private.complete_password_reset((select id from t_reset2));
select pg_temp.ok('niveau 3 : exécutée et inscrite au journal',
  exists (select 1 from public.audit_log where action = 'mot_de_passe.reinit_effectuee'
          and details ->> 'niveau' = '3'));

-- ---------------------------------------------------------------- cloisonnement
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-0000000000a1', 'aal2');
select pg_temp.raises('navigateur : codes de secours illisibles',
  $q$select * from private.recovery_codes$q$, 'permission denied');
select pg_temp.raises('navigateur : tentatives de connexion illisibles',
  $q$select * from private.auth_attempts$q$, 'permission denied');
select pg_temp.raises('navigateur : création de compte interdite',
  $q$select private.create_profile(gen_random_uuid(), '0998888888', 'Pirate', pg_temp.codes('x'))$q$, 'permission denied');
select pg_temp.raises('navigateur : réinitialisation niveau 3 interdite',
  $q$select private.schedule_platform_reset('0990000002', '00000000-0000-0000-0000-0000000000f1', 'xxxxxxxxxxxxxxxx')$q$, 'permission denied');
reset role;
set role anon;
select pg_temp.raises('visiteur : aucune réinitialisation',
  $q$select public.authorize_member_password_reset(gen_random_uuid(), gen_random_uuid())$q$, 'permission denied');
reset role;
set role service_role;
select pg_temp.ok('le serveur (service_role) peut vérifier les limites',
  (private.rate_check('connexion', '0991111111', null, null) ->> 'allowed') is not null);
reset role;
