-- Tests des relais serveur (étape 3b) — données FICTIVES.
\set QUIET on
set client_min_messages = notice;
reset role;
select set_config('request.jwt.claims', '', false);

create function pg_temp.ok(p_name text, p_cond boolean) returns void language plpgsql as $$
begin
  if coalesce(p_cond, false) then raise notice 'PASS %', p_name; else raise notice 'FAIL %', p_name; end if;
end $$;
create function pg_temp.raises(p_name text, p_sql text, p_expect text) returns void language plpgsql as $$
begin
  execute p_sql;
  raise notice 'FAIL % (aucune erreur)', p_name;
exception when others then
  if sqlerrm ilike '%' || p_expect || '%' then raise notice 'PASS %', p_name;
  else raise notice 'FAIL % (erreur inattendue : %)', p_name, sqlerrm; end if;
end $$;
create function pg_temp.hex(p text) returns text language sql as $$
  select encode(extensions.digest(p, 'sha256'), 'hex') $$;

insert into auth.users (id) values ('00000000-0000-0000-0000-0000000000d1');
insert into auth.sessions (user_id) values ('00000000-0000-0000-0000-0000000000d1'), ('00000000-0000-0000-0000-0000000000d1');

set role service_role;
select public.sp_srv_create_profile('00000000-0000-0000-0000-0000000000d1', '0821234567', 'Serveur Fictif',
  array(select pg_temp.hex('d1-' || i) from generate_series(1, 8) i));
select pg_temp.ok('serveur : création du profil avec empreintes hexadécimales',
  public.sp_srv_recovery_codes_left('00000000-0000-0000-0000-0000000000d1') = 8);
select pg_temp.ok('serveur : numéro maintenant indisponible', not public.sp_srv_phone_available('+243821234567'));
select pg_temp.ok('serveur : code de secours accepté une fois',
  public.sp_srv_consume_recovery_code('0821234567', pg_temp.hex('d1-5')) = '00000000-0000-0000-0000-0000000000d1'
  and public.sp_srv_consume_recovery_code('0821234567', pg_temp.hex('d1-5')) is null);
select public.sp_srv_record_attempt('connexion', '0821234567', pg_temp.hex('appareil'), pg_temp.hex('adresse'), false);
select pg_temp.ok('serveur : limites consultables',
  (public.sp_srv_rate_check('connexion', '0821234567', null, pg_temp.hex('adresse')) ->> 'allowed')::boolean);
select pg_temp.raises('serveur : empreinte mal formée refusée',
  $q$select public.sp_srv_rate_check('connexion', '0821234567', 'pas-hex', null)$q$, 'Empreinte invalide');
select public.sp_srv_revoke_sessions('00000000-0000-0000-0000-0000000000d1');
reset role;
select pg_temp.ok('après changement de mot de passe : sessions fermées',
  not exists (select 1 from auth.sessions where user_id = '00000000-0000-0000-0000-0000000000d1'));

set role authenticated;
select pg_temp.raises('navigateur connecté : relais serveur interdits',
  $q$select public.sp_srv_phone_available('0821234567')$q$, 'permission denied');
select pg_temp.raises('navigateur connecté : fermeture de sessions interdite',
  $q$select public.sp_srv_revoke_sessions('00000000-0000-0000-0000-0000000000d1')$q$, 'permission denied');
reset role;
set role anon;
select pg_temp.raises('visiteur : création de profil interdite',
  $q$select public.sp_srv_create_profile(gen_random_uuid(), '0829999999', 'Pirate', array[]::text[])$q$, 'permission denied');
reset role;
