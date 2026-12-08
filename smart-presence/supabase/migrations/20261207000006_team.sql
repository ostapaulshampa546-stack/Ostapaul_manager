-- =====================================================================
-- SMART PRESENCE — Étape 4b : l'équipe de l'école
--
-- Choix validé par Paul : l'administrateur crée le compte du membre
-- (numéro + nom + rôle). Un mot de passe provisoire est affiché une seule
-- fois ; la personne doit le changer à sa première connexion.
--
-- Qui gère qui :
--   propriétaire   → administrateurs, secrétariat, enseignants, agents de scan
--   administrateur → secrétariat, enseignants, agents de scan
--   Personne ne se gère soi-même. Le propriétaire n'est géré par personne ici.
--
-- Mot de passe provisoire : drapeau "must_change_password" placé par le serveur
-- dans app_metadata (que seul le serveur peut écrire) ; il arrive dans le jeton
-- de connexion. Tant qu'il est présent, la base ne donne AUCUN droit.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Aucun droit tant que le mot de passe provisoire n'est pas changé
-- ---------------------------------------------------------------------
create function private.password_pending() returns boolean
language sql stable set search_path = '' as $$
  select coalesce(auth.jwt() -> 'app_metadata' ->> 'must_change_password', 'false') = 'true'
$$;

create or replace function private.my_role(p_school uuid) returns public.member_role
language sql stable security definer set search_path = '' as $$
  select m.role from public.school_members m
  where m.school_id = p_school and m.user_id = auth.uid() and m.active
    and not private.password_pending()
    and (m.role not in ('proprietaire', 'administrateur')
         or coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2')
$$;

-- Le rôle p_role peut-il être donné / retiré par la personne connectée ?
create function private.can_manage_role(p_school uuid, p_role public.member_role) returns boolean
language sql stable security definer set search_path = '' as $$
  select case private.my_role(p_school)
    when 'proprietaire'   then p_role <> 'proprietaire'
    when 'administrateur' then p_role in ('secretariat', 'enseignant', 'agent_scan')
    else false end
$$;

-- Rôle actuel d'un membre (actif ou non)
create function private.member_role_of(p_school uuid, p_user uuid) returns public.member_role
language sql stable security definer set search_path = '' as $$
  select role from public.school_members where school_id = p_school and user_id = p_user
$$;

-- Notification à la personne et à tous les propriétaires / administrateurs de ses écoles
create function private.notify_member_and_admins(p_user uuid, p_message text) returns void
language sql security definer set search_path = '' as $$
  insert into public.notifications (user_id, school_id, message)
  select distinct on (x.user_id) x.user_id, x.school_id, p_message from (
    select p_user as user_id, null::uuid as school_id
    union all
    select a.user_id, a.school_id from public.school_members t
    join public.school_members a on a.school_id = t.school_id
    where t.user_id = p_user and a.active and a.role in ('proprietaire', 'administrateur')
  ) x;
$$;

-- ---------------------------------------------------------------------
-- 2. Ajout d'un membre : autorisation (par l'administrateur connecté),
--    puis création du compte par le serveur, puis rattachement.
-- ---------------------------------------------------------------------
create table private.member_invites (
  id           uuid primary key default gen_random_uuid(),
  school_id    uuid not null references public.schools(id) on delete cascade,
  phone        text not null,
  full_name    text not null,
  role         public.member_role not null,
  requested_by uuid not null references auth.users(id) on delete cascade,
  created_at   timestamptz not null default now(),
  expires_at   timestamptz not null default now() + interval '10 minutes',
  used_at      timestamptz,
  user_id      uuid references auth.users(id) on delete set null
);
create index on private.member_invites (school_id, created_at);

create function public.authorize_new_member(p_school uuid, p_phone text, p_full_name text, p_role public.member_role)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_phone text := private.normalize_phone(p_phone); v_id uuid;
begin
  if not private.can_manage_role(p_school, p_role) then
    raise exception 'Vous ne pouvez pas ajouter une personne avec ce rôle';
  end if;
  if v_phone is null then raise exception 'Numéro invalide : format +243 suivi de 9 chiffres'; end if;
  if length(trim(coalesce(p_full_name, ''))) not between 2 and 120 then
    raise exception 'Nom complet : 2 à 120 caractères';
  end if;
  if exists (select 1 from public.profiles where phone = v_phone) then
    raise exception 'Ce numéro a déjà un compte SMART PRESENCE';
  end if;
  if (select count(*) from private.member_invites
      where school_id = p_school and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'Trop de comptes créés en une heure : réessayez plus tard';
  end if;
  insert into private.member_invites (school_id, phone, full_name, role, requested_by)
  values (p_school, v_phone, trim(p_full_name), p_role, auth.uid()) returning id into v_id;
  return v_id;
end $$;

-- Appelé par le serveur une fois le compte et le profil créés
create function private.complete_new_member(p_invite uuid, p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v private.member_invites;
begin
  select * into v from private.member_invites
  where id = p_invite and used_at is null and expires_at > now() for update;
  if not found then raise exception 'Autorisation d''ajout inconnue, déjà utilisée ou expirée'; end if;
  if not exists (select 1 from public.profiles where user_id = p_user and phone = v.phone) then
    raise exception 'Le compte créé ne correspond pas au numéro autorisé';
  end if;
  insert into public.school_members (school_id, user_id, role) values (v.school_id, p_user, v.role);
  update private.member_invites set used_at = now(), user_id = p_user where id = p_invite;
  insert into public.audit_log (school_id, actor_id, action, target, details)
  values (v.school_id, v.requested_by, 'membre.ajout', p_user::text,
          jsonb_build_object('role', v.role, 'nom', v.full_name));
end $$;

-- Infos de l'autorisation, pour le serveur (numéro et nom à utiliser)
create function private.invite_details(p_invite uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('phone', phone, 'full_name', full_name, 'role', role, 'school_id', school_id)
  from private.member_invites where id = p_invite and used_at is null and expires_at > now()
$$;

-- ---------------------------------------------------------------------
-- 3. Changer le rôle, désactiver / réactiver un membre
-- ---------------------------------------------------------------------
create function public.change_member_role(p_school uuid, p_user uuid, p_role public.member_role)
returns void language plpgsql security definer set search_path = '' as $$
declare v_old public.member_role := private.member_role_of(p_school, p_user);
begin
  if p_user = auth.uid() then raise exception 'Vous ne pouvez pas changer votre propre rôle'; end if;
  if v_old is null then raise exception 'Cette personne n''est pas membre de cette école'; end if;
  if not private.can_manage_role(p_school, v_old) or not private.can_manage_role(p_school, p_role) then
    raise exception 'Vous ne pouvez pas donner ou retirer ce rôle';
  end if;
  if v_old = p_role then return; end if;
  update public.school_members set role = p_role where school_id = p_school and user_id = p_user;
  -- Un ancien enseignant ne garde pas ses classes
  if v_old = 'enseignant' then
    delete from public.class_teachers ct using public.classes c
    where ct.class_id = c.id and c.school_id = p_school and ct.user_id = p_user;
  end if;
  perform private.log(p_school, 'membre.role', p_user::text, jsonb_build_object('avant', v_old, 'apres', p_role));
end $$;

create function public.set_member_active(p_school uuid, p_user uuid, p_active boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare v_role public.member_role := private.member_role_of(p_school, p_user);
begin
  if p_user = auth.uid() then raise exception 'Vous ne pouvez pas vous désactiver vous-même'; end if;
  if v_role is null then raise exception 'Cette personne n''est pas membre de cette école'; end if;
  if not private.can_manage_role(p_school, v_role) then
    raise exception 'Vous ne pouvez pas gérer ce membre';
  end if;
  update public.school_members set active = p_active where school_id = p_school and user_id = p_user;
  perform private.log(p_school, case when p_active then 'membre.reactivation' else 'membre.desactivation' end,
                      p_user::text, jsonb_build_object('role', v_role));
end $$;

-- ---------------------------------------------------------------------
-- 4. Classes d'un enseignant (année active) : la liste remplace l'ancienne
-- ---------------------------------------------------------------------
create function public.set_teacher_classes(p_school uuid, p_user uuid, p_classes uuid[])
returns void language plpgsql security definer set search_path = '' as $$
declare v_year uuid; v_classes uuid[] := coalesce(p_classes, '{}');
begin
  if not private.has_role(p_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs';
  end if;
  if private.member_role_of(p_school, p_user) is distinct from 'enseignant' then
    raise exception 'Cette personne n''est pas enseignant dans cette école';
  end if;
  select id into v_year from public.school_years where school_id = p_school and status = 'active';
  if exists (select 1 from unnest(v_classes) x
             where not exists (select 1 from public.classes c
                               where c.id = x and c.school_id = p_school and c.year_id = v_year)) then
    raise exception 'Classe inconnue pour cette école et cette année';
  end if;
  delete from public.class_teachers ct using public.classes c
  where ct.class_id = c.id and c.school_id = p_school and c.year_id = v_year
    and ct.user_id = p_user and not (ct.class_id = any (v_classes));
  insert into public.class_teachers (class_id, user_id)
  select x, p_user from unnest(v_classes) x on conflict do nothing;
  perform private.log(p_school, 'enseignant.classes', p_user::text,
    jsonb_build_object('classes', (select coalesce(jsonb_agg(private.class_code(x)), '[]') from unnest(v_classes) x)));
end $$;

-- ---------------------------------------------------------------------
-- 5. Liste de l'équipe (propriétaire et administrateurs)
-- ---------------------------------------------------------------------
create function public.list_members(p_school uuid)
returns table (user_id uuid, full_name text, phone text, role public.member_role, active boolean,
               created_at timestamptz, mfa_active boolean, first_login_pending boolean, class_ids uuid[])
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.has_role(p_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs';
  end if;
  return query
  select m.user_id, p.full_name, p.phone, m.role, m.active, m.created_at,
         exists (select 1 from auth.mfa_factors f where f.user_id = m.user_id and f.status::text = 'verified'),
         coalesce(u.raw_app_meta_data ->> 'must_change_password', 'false') = 'true',
         coalesce((select array_agg(ct.class_id) from public.class_teachers ct
                   join public.classes c on c.id = ct.class_id
                   where ct.user_id = m.user_id and c.school_id = p_school), '{}')
  from public.school_members m
  join public.profiles p on p.user_id = m.user_id
  join auth.users u on u.id = m.user_id
  where m.school_id = p_school
  order by m.active desc, array_position(array['proprietaire','administrateur','secretariat','enseignant','agent_scan'], m.role::text),
           p.full_name;
end $$;

-- ---------------------------------------------------------------------
-- 6. Mot de passe oublié niveau 1 : on ne réinitialise que ceux que l'on gère
--    (un administrateur ne peut pas réinitialiser le propriétaire ni un autre administrateur)
-- ---------------------------------------------------------------------
create or replace function public.authorize_member_password_reset(p_school uuid, p_target uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_reset uuid; v_me uuid := auth.uid();
begin
  if not private.has_role(p_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs (avec double authentification)';
  end if;
  if p_target = v_me then
    raise exception 'Vous ne pouvez pas réinitialiser votre propre mot de passe ici';
  end if;
  if not exists (select 1 from public.school_members where school_id = p_school and user_id = p_target) then
    raise exception 'Cette personne n''est pas membre de cette école';
  end if;
  if not private.can_manage_role(p_school, private.member_role_of(p_school, p_target)) then
    raise exception 'Vous ne pouvez pas réinitialiser le mot de passe de ce membre';
  end if;
  if exists (select 1 from public.school_members t
             where t.user_id = p_target
               and not private.has_role(t.school_id, '{proprietaire,administrateur}')) then
    raise exception 'Cette personne travaille aussi dans une autre école : réinitialisation impossible ici';
  end if;

  insert into private.password_resets (user_id, level, requested_by, school_id)
  values (p_target, 1, v_me, p_school) returning id into v_reset;
  perform private.announce_reset(v_reset,
    'Le mot de passe de ce compte a été réinitialisé par un administrateur de l''école.',
    'mot_de_passe.reinit_niveau1');
  return v_reset;
end $$;

-- Utilisée par le serveur juste après l'autorisation : la demande est récente, de niveau 1
create function private.level1_reset_target(p_reset uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select user_id from private.password_resets
  where id = p_reset and level = 1 and status = 'approuvee' and created_at > now() - interval '10 minutes'
$$;

-- ---------------------------------------------------------------------
-- 7. Retrait de la double authentification (téléphone perdu) par un administrateur
--    Mêmes règles que le niveau 1. Le propriétaire : seulement par SMART PRESENCE.
-- ---------------------------------------------------------------------
create table private.mfa_resets (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users(id) on delete cascade,
  requested_by uuid references auth.users(id),
  school_id    uuid references public.schools(id) on delete set null,
  created_at   timestamptz not null default now(),
  done_at      timestamptz
);

create function public.authorize_member_mfa_reset(p_school uuid, p_target uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_me uuid := auth.uid(); r record;
begin
  if not private.has_role(p_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs (avec double authentification)';
  end if;
  if p_target = v_me then raise exception 'Vous ne pouvez pas retirer votre propre double authentification ici'; end if;
  if not exists (select 1 from public.school_members where school_id = p_school and user_id = p_target) then
    raise exception 'Cette personne n''est pas membre de cette école';
  end if;
  if not private.can_manage_role(p_school, private.member_role_of(p_school, p_target)) then
    raise exception 'Vous ne pouvez pas retirer la double authentification de ce membre';
  end if;
  if exists (select 1 from public.school_members t
             where t.user_id = p_target
               and not private.has_role(t.school_id, '{proprietaire,administrateur}')) then
    raise exception 'Cette personne travaille aussi dans une autre école : retrait impossible ici';
  end if;

  insert into private.mfa_resets (user_id, requested_by, school_id) values (p_target, v_me, p_school)
  returning id into v_id;
  perform private.notify_member_and_admins(p_target,
    'La double authentification de ce compte a été retirée par un administrateur de l''école. Activez-la de nouveau.');
  for r in select distinct school_id from public.school_members where user_id = p_target loop
    perform private.log(r.school_id, 'double_auth.retrait', p_target::text, jsonb_build_object('demande', v_id));
  end loop;
  return v_id;
end $$;

-- Le serveur exécute : suppression des facteurs et fermeture des sessions
create function private.complete_mfa_reset(p_reset uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_user uuid;
begin
  update private.mfa_resets set done_at = now()
  where id = p_reset and done_at is null and created_at > now() - interval '10 minutes'
  returning user_id into v_user;
  if v_user is null then raise exception 'Retrait non autorisé ou expiré'; end if;
  delete from auth.mfa_factors where user_id = v_user;
  delete from auth.sessions where user_id = v_user;
end $$;

-- Premier mot de passe choisi par la personne : inscrit au journal de ses écoles
create function private.record_first_password(p_user uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select distinct school_id from public.school_members where user_id = p_user loop
    insert into public.audit_log (school_id, actor_id, action, target)
    values (r.school_id, p_user, 'mot_de_passe.premier_choix', p_user::text);
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- 8. Relais pour le serveur (service_role seulement)
-- ---------------------------------------------------------------------
create function public.sp_srv_invite_details(p_invite uuid) returns jsonb
language sql security definer set search_path = '' as $$ select private.invite_details(p_invite) $$;
create function public.sp_srv_complete_new_member(p_invite uuid, p_user uuid) returns void
language sql security definer set search_path = '' as $$ select private.complete_new_member(p_invite, p_user) $$;
create function public.sp_srv_level1_reset_target(p_reset uuid) returns uuid
language sql security definer set search_path = '' as $$ select private.level1_reset_target(p_reset) $$;
create function public.sp_srv_complete_mfa_reset(p_reset uuid) returns void
language sql security definer set search_path = '' as $$ select private.complete_mfa_reset(p_reset) $$;
create function public.sp_srv_record_first_password(p_user uuid) returns void
language sql security definer set search_path = '' as $$ select private.record_first_password(p_user) $$;

-- ---------------------------------------------------------------------
-- 9. Droits d'exécution
-- ---------------------------------------------------------------------
revoke execute on function private.password_pending(), private.can_manage_role(uuid, public.member_role),
  private.member_role_of(uuid, uuid), private.notify_member_and_admins(uuid, text),
  private.complete_new_member(uuid, uuid), private.invite_details(uuid), private.level1_reset_target(uuid),
  private.complete_mfa_reset(uuid), private.record_first_password(uuid) from public, anon, authenticated;
-- my_role et password_pending servent aux règles de lecture (RLS)
grant execute on function private.password_pending() to authenticated;

revoke execute on function public.authorize_new_member(uuid, text, text, public.member_role),
  public.change_member_role(uuid, uuid, public.member_role), public.set_member_active(uuid, uuid, boolean),
  public.set_teacher_classes(uuid, uuid, uuid[]), public.list_members(uuid),
  public.authorize_member_mfa_reset(uuid, uuid) from public, anon;
grant execute on function public.authorize_new_member(uuid, text, text, public.member_role),
  public.change_member_role(uuid, uuid, public.member_role), public.set_member_active(uuid, uuid, boolean),
  public.set_teacher_classes(uuid, uuid, uuid[]), public.list_members(uuid),
  public.authorize_member_mfa_reset(uuid, uuid) to authenticated;

revoke execute on function public.sp_srv_invite_details(uuid), public.sp_srv_complete_new_member(uuid, uuid),
  public.sp_srv_level1_reset_target(uuid), public.sp_srv_complete_mfa_reset(uuid),
  public.sp_srv_record_first_password(uuid) from public, anon, authenticated;
grant execute on function public.sp_srv_invite_details(uuid), public.sp_srv_complete_new_member(uuid, uuid),
  public.sp_srv_level1_reset_target(uuid), public.sp_srv_complete_mfa_reset(uuid),
  public.sp_srv_record_first_password(uuid) to service_role;
