-- Tests de l'étape 4e (une personne dans deux écoles) — données FICTIVES.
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

-- e1 propriétaire école A, e2 propriétaire école B, e3 enseignant de A, e4 secrétariat de B, e5 autre compte
insert into auth.users (id) select ('00000000-0000-0000-0000-000000000ee' || i)::uuid from generate_series(1, 5) i;
insert into public.profiles (user_id, phone, full_name)
select ('00000000-0000-0000-0000-000000000ee' || i)::uuid, '+24397400000' || i, 'Personne Fictive ' || i
from generate_series(1, 5) i;
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000ee1', 'aal2');
select set_config('t.a', public.create_school('École fictive A', 2026)::text, false);
select pg_temp.login('00000000-0000-0000-0000-000000000ee2', 'aal2');
select set_config('t.b', public.create_school('École fictive B', 2026)::text, false);
reset role;
insert into public.school_members (school_id, user_id, role) values
  (current_setting('t.a')::uuid, '00000000-0000-0000-0000-000000000ee3', 'enseignant'),
  (current_setting('t.b')::uuid, '00000000-0000-0000-0000-000000000ee4', 'secretariat');
set role authenticated;

-- ---------------------------------------------------------------- invitation
select pg_temp.login('00000000-0000-0000-0000-000000000ee2', 'aal2');
select set_config('t.i', public.invite_existing_member(current_setting('t.b')::uuid, '0974000003', 'Prof Fictif', 'enseignant')::text, false);
select pg_temp.ok('l''école B invite l''enseignant de A (numéro déjà inscrit)', current_setting('t.i') <> '');
select pg_temp.ok('l''invitation est visible dans l''équipe de B, avec son numéro',
  (select phone from public.list_school_invites(current_setting('t.b')::uuid)) = '+243974000003');
select pg_temp.raises('pas deux invitations en attente pour la même personne',
  $q$select public.invite_existing_member(current_setting('t.b')::uuid, '0974000003', 'Prof Fictif', 'enseignant')$q$, 'déjà en attente');
select pg_temp.raises('numéro sans compte : on crée le compte à la place',
  $q$select public.invite_existing_member(current_setting('t.b')::uuid, '0974009999', 'Nouveau', 'enseignant')$q$, 'pas encore de compte');
select pg_temp.raises('déjà membre : refusé',
  $q$select public.invite_existing_member(current_setting('t.b')::uuid, '0974000004', 'Xavier', 'enseignant')$q$, 'déjà partie');
select pg_temp.raises('jamais le rôle de propriétaire',
  $q$select public.invite_existing_member(current_setting('t.b')::uuid, '0974000005', 'X', 'proprietaire')$q$, 'ce rôle');
select pg_temp.login('00000000-0000-0000-0000-000000000ee4');
select pg_temp.raises('le secrétariat n''invite pas',
  $q$select public.invite_existing_member(current_setting('t.b')::uuid, '0974000005', 'X', 'enseignant')$q$, 'ce rôle');
select pg_temp.ok('le secrétariat ne voit pas les invitations',
  (select count(*) from public.list_school_invites(current_setting('t.b')::uuid)) = 0);

-- ---------------------------------------------------------------- avant la réponse
select pg_temp.login('00000000-0000-0000-0000-000000000ee3');
select pg_temp.ok('avant d''accepter : aucun accès à l''école B',
  private.my_role(current_setting('t.b')::uuid) is null);
select pg_temp.ok('la personne voit son invitation (école, rôle, qui invite)',
  (select school_name = 'École fictive B' and role = 'enseignant' and invited_by = 'Personne Fictive 2'
   from public.my_school_invites()));
select pg_temp.ok('elle a reçu un message',
  exists (select 1 from public.notifications where user_id = auth.uid() and message like '%École fictive B%'));
select pg_temp.login('00000000-0000-0000-0000-000000000ee5');
select pg_temp.ok('un autre compte ne voit pas cette invitation', (select count(*) from public.my_school_invites()) = 0);
select pg_temp.raises('ni ne peut l''accepter à sa place',
  $q$select public.answer_school_invite(current_setting('t.i')::uuid, true)$q$, 'Invitation inconnue');
select pg_temp.login('00000000-0000-0000-0000-000000000ee3', 'aal1', true);
select pg_temp.raises('mot de passe provisoire pas encore changé : pas de réponse possible',
  $q$select public.answer_school_invite(current_setting('t.i')::uuid, true)$q$, 'Connectez-vous');

-- ---------------------------------------------------------------- acceptation
select pg_temp.login('00000000-0000-0000-0000-000000000ee3');
select pg_temp.ok('elle accepte : la fonction renvoie l''école',
  public.answer_school_invite(current_setting('t.i')::uuid, true) = current_setting('t.b')::uuid);
select pg_temp.ok('elle est enseignante dans les DEUX écoles',
  private.my_role(current_setting('t.a')::uuid) = 'enseignant' and private.my_role(current_setting('t.b')::uuid) = 'enseignant');
select pg_temp.raises('on ne répond pas deux fois',
  $q$select public.answer_school_invite(current_setting('t.i')::uuid, false)$q$, 'déjà répondue');
select pg_temp.login('00000000-0000-0000-0000-000000000ee2', 'aal2');
select pg_temp.ok('le propriétaire de B est prévenu',
  exists (select 1 from public.notifications where user_id = auth.uid() and message like '%a accepté%'));
select pg_temp.raises('l''école B ne peut pas réinitialiser son mot de passe (elle travaille aussi dans A)',
  $q$select public.authorize_member_password_reset(current_setting('t.b')::uuid, '00000000-0000-0000-0000-000000000ee3')$q$, 'autre école');
select pg_temp.raises('ni retirer sa double authentification',
  $q$select public.authorize_member_mfa_reset(current_setting('t.b')::uuid, '00000000-0000-0000-0000-000000000ee3')$q$, 'autre école');
reset role;
select pg_temp.ok('acceptation inscrite au journal de B',
  exists (select 1 from public.audit_log where school_id = current_setting('t.b')::uuid and action = 'membre.ajout'
          and target = '00000000-0000-0000-0000-000000000ee3'));

-- ---------------------------------------------------------------- refus, annulation, expiration
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000ee1', 'aal2');
select set_config('t.j', public.invite_existing_member(current_setting('t.a')::uuid, '0974000005', 'Agent Fictif', 'agent_scan')::text, false);
select pg_temp.login('00000000-0000-0000-0000-000000000ee5');
select pg_temp.ok('elle refuse : aucun accès', public.answer_school_invite(current_setting('t.j')::uuid, false) is null
  and private.my_role(current_setting('t.a')::uuid) is null);
select pg_temp.login('00000000-0000-0000-0000-000000000ee1', 'aal2');
select set_config('t.k', public.invite_existing_member(current_setting('t.a')::uuid, '0974000005', 'Agent Fictif', 'agent_scan')::text, false);
select public.cancel_school_invite(current_setting('t.k')::uuid);
select pg_temp.login('00000000-0000-0000-0000-000000000ee5');
select pg_temp.raises('invitation annulée par l''école : plus acceptable',
  $q$select public.answer_school_invite(current_setting('t.k')::uuid, true)$q$, 'Invitation inconnue');
select pg_temp.login('00000000-0000-0000-0000-000000000ee2', 'aal2');
select pg_temp.raises('une autre école ne peut pas annuler l''invitation de A',
  $q$select public.cancel_school_invite(current_setting('t.k')::uuid)$q$, 'Invitation inconnue');
select pg_temp.login('00000000-0000-0000-0000-000000000ee1', 'aal2');
select set_config('t.l', public.invite_existing_member(current_setting('t.a')::uuid, '0974000005', 'Agent Fictif', 'agent_scan')::text, false);
reset role;
update private.school_invites set expires_at = now() - interval '1 minute' where id = current_setting('t.l')::uuid;
set role authenticated;
select pg_temp.login('00000000-0000-0000-0000-000000000ee5');
select pg_temp.raises('invitation de plus de 7 jours : expirée',
  $q$select public.answer_school_invite(current_setting('t.l')::uuid, true)$q$, 'expirée');
select pg_temp.login('00000000-0000-0000-0000-000000000ee1', 'aal2');
select pg_temp.ok('après expiration, l''école peut inviter de nouveau',
  public.invite_existing_member(current_setting('t.a')::uuid, '0974000005', 'Agent Fictif', 'agent_scan') is not null);
reset role;
set role anon;
select pg_temp.raises('visiteur : rien', $q$select * from public.my_school_invites()$q$, 'permission denied');
reset role;
