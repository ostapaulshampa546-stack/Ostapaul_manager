-- =====================================================================
-- SMART PRESENCE — Étape 4e : une même personne dans deux écoles
--
-- Choix validé par Paul : un enseignant peut travailler dans deux écoles.
-- Si le numéro ajouté a déjà un compte, l'école envoie une INVITATION :
-- la personne doit l'accepter elle-même depuis son compte (protège contre
-- une erreur de numéro). Elle garde son mot de passe et sa double
-- authentification. Rien ne change pour la réinitialisation : une école ne
-- peut pas réinitialiser le compte d'une personne qui travaille ailleurs.
-- =====================================================================

create table private.school_invites (
  id           uuid primary key default gen_random_uuid(),
  school_id    uuid not null references public.schools(id) on delete cascade,
  user_id      uuid not null references auth.users(id) on delete cascade,
  role         public.member_role not null,
  full_name    text not null,           -- nom écrit par l'école (affiché dans son équipe)
  requested_by uuid not null references auth.users(id) on delete cascade,
  created_at   timestamptz not null default now(),
  expires_at   timestamptz not null default now() + interval '7 days',
  answered_at  timestamptz,
  answer       text check (answer in ('acceptee', 'refusee', 'annulee'))
);
create unique index on private.school_invites (school_id, user_id) where answered_at is null;
create index on private.school_invites (user_id) where answered_at is null;

-- L'école invite une personne qui a déjà un compte
create function public.invite_existing_member(p_school uuid, p_phone text, p_full_name text, p_role public.member_role)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_phone text := private.normalize_phone(p_phone); v_user uuid; v_id uuid; v_active boolean;
        v_school_name text;
begin
  if not private.can_manage_role(p_school, p_role) then
    raise exception 'Vous ne pouvez pas ajouter une personne avec ce rôle';
  end if;
  if v_phone is null then raise exception 'Numéro invalide : format +243 suivi de 9 chiffres'; end if;
  if length(trim(coalesce(p_full_name, ''))) not between 2 and 120 then
    raise exception 'Nom complet : 2 à 120 caractères';
  end if;
  select user_id into v_user from public.profiles where phone = v_phone;
  if v_user is null then raise exception 'Ce numéro n''a pas encore de compte'; end if;
  select active into v_active from public.school_members where school_id = p_school and user_id = v_user;
  if v_active then raise exception 'Cette personne fait déjà partie de l''équipe'; end if;
  if v_active is false then
    raise exception 'Cette personne est déjà dans l''équipe, mais désactivée : réactivez-la depuis sa fiche';
  end if;
  if exists (select 1 from private.school_invites
             where school_id = p_school and user_id = v_user and answered_at is null and expires_at > now()) then
    raise exception 'Une invitation est déjà en attente pour cette personne';
  end if;
  -- même limite que les créations de comptes : 30 ajouts par heure et par école
  if (select count(*) from private.member_invites where school_id = p_school and created_at > now() - interval '1 hour')
     + (select count(*) from private.school_invites where school_id = p_school and created_at > now() - interval '1 hour')
     >= 30 then
    raise exception 'Trop de comptes créés en une heure : réessayez plus tard';
  end if;
  -- une invitation expirée non répondue est close
  update private.school_invites set answered_at = now(), answer = 'annulee'
  where school_id = p_school and user_id = v_user and answered_at is null;

  insert into private.school_invites (school_id, user_id, role, full_name, requested_by)
  values (p_school, v_user, p_role, trim(p_full_name), auth.uid()) returning id into v_id;
  select name into v_school_name from public.schools where id = p_school;
  insert into public.notifications (user_id, school_id, message)
  values (v_user, null, 'L''école « ' || v_school_name || ' » vous invite à rejoindre son équipe. Répondez depuis votre compte.');
  perform private.log(p_school, 'membre.invitation', v_user::text,
                      jsonb_build_object('role', p_role, 'nom', trim(p_full_name)));
  return v_id;
end $$;

-- Mes invitations en attente (pour la personne connectée)
create function public.my_school_invites()
returns table (invite_id uuid, school_name text, role public.member_role, invited_by text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select i.id, s.name, i.role, p.full_name, i.created_at
  from private.school_invites i
  join public.schools s on s.id = i.school_id
  left join public.profiles p on p.user_id = i.requested_by
  where i.user_id = auth.uid() and i.answered_at is null and i.expires_at > now()
    and not private.password_pending()
  order by i.created_at
$$;

-- La personne accepte ou refuse
create function public.answer_school_invite(p_invite uuid, p_accept boolean) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v private.school_invites;
begin
  if auth.uid() is null or private.password_pending() then raise exception 'Connectez-vous d''abord'; end if;
  select * into v from private.school_invites
  where id = p_invite and user_id = auth.uid() and answered_at is null and expires_at > now() for update;
  if not found then raise exception 'Invitation inconnue, déjà répondue ou expirée'; end if;

  update private.school_invites set answered_at = now(),
         answer = case when p_accept then 'acceptee' else 'refusee' end
  where id = p_invite;
  if p_accept then
    insert into public.school_members (school_id, user_id, role) values (v.school_id, v.user_id, v.role)
    on conflict (school_id, user_id) do nothing;
  end if;
  insert into public.notifications (user_id, school_id, message)
  select a.user_id, a.school_id,
         v.full_name || case when p_accept then ' a accepté' else ' a refusé' end || ' l''invitation à rejoindre l''équipe.'
  from public.school_members a
  where a.school_id = v.school_id and a.active and a.role in ('proprietaire', 'administrateur');
  perform private.log(v.school_id, case when p_accept then 'membre.ajout' else 'membre.invitation_refusee' end,
                      v.user_id::text, jsonb_build_object('role', v.role, 'invitation', v.id));
  return case when p_accept then v.school_id end;
end $$;

-- Invitations en attente d'une école (pour ceux qui gèrent l'équipe)
create function public.list_school_invites(p_school uuid)
returns table (invite_id uuid, full_name text, phone text, role public.member_role, created_at timestamptz, expires_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select i.id, i.full_name, p.phone, i.role, i.created_at, i.expires_at
  from private.school_invites i
  join public.profiles p on p.user_id = i.user_id
  where i.school_id = p_school and i.answered_at is null and i.expires_at > now()
    and private.has_role(p_school, '{proprietaire,administrateur}')
  order by i.created_at
$$;

create function public.cancel_school_invite(p_invite uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v private.school_invites;
begin
  select * into v from private.school_invites where id = p_invite and answered_at is null for update;
  if not found or not private.can_manage_role(v.school_id, v.role) then
    raise exception 'Invitation inconnue ou déjà répondue';
  end if;
  update private.school_invites set answered_at = now(), answer = 'annulee' where id = p_invite;
  perform private.log(v.school_id, 'membre.invitation_annulee', v.user_id::text, jsonb_build_object('invitation', v.id));
end $$;

revoke execute on function public.invite_existing_member(uuid, text, text, public.member_role),
  public.my_school_invites(), public.answer_school_invite(uuid, boolean),
  public.list_school_invites(uuid), public.cancel_school_invite(uuid) from public, anon;
grant execute on function public.invite_existing_member(uuid, text, text, public.member_role),
  public.my_school_invites(), public.answer_school_invite(uuid, boolean),
  public.list_school_invites(uuid), public.cancel_school_invite(uuid) to authenticated;
