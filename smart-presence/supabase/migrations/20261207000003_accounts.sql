-- =====================================================================
-- SMART PRESENCE — Étape 3a : comptes et sécurité de connexion
--
-- Principe : aucun mot de passe ni code de secours n'arrive dans la base.
-- Le serveur envoie seulement des empreintes HMAC-SHA256 calculées avec un
-- secret serveur (absent de la base). Même une copie volée de la base ne
-- permet pas de retrouver les codes.
--
-- Fonctions "private.*" : appelables seulement par le serveur (service_role).
-- Fonctions "public.*"  : appelables par un utilisateur connecté, qui
--                         vérifient elles-mêmes ses droits.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Double authentification obligatoire : propriétaire et administrateur
--    n'ont AUCUN droit tant que la connexion n'est pas au niveau aal2.
-- ---------------------------------------------------------------------
create or replace function private.my_role(p_school uuid) returns public.member_role
language sql stable security definer set search_path = '' as $$
  select m.role from public.school_members m
  where m.school_id = p_school and m.user_id = auth.uid() and m.active
    and (m.role not in ('proprietaire', 'administrateur')
         or coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2')
$$;

-- ---------------------------------------------------------------------
-- 2. Tables privées (jamais lisibles depuis le navigateur)
-- ---------------------------------------------------------------------
create table private.platform_admins (           -- équipe SMART PRESENCE (niveau 3)
  user_id uuid primary key references auth.users(id) on delete cascade
);

create table private.recovery_codes (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users(id) on delete cascade,
  code_hash  bytea not null check (length(code_hash) = 32),
  used_at    timestamptz,
  created_at timestamptz not null default now(),
  unique (user_id, code_hash)
);

create table private.auth_attempts (
  id          bigint generated always as identity primary key,
  kind        text not null check (kind in ('connexion', 'inscription', 'code_secours')),
  phone       text,
  device_hash bytea,
  ip_hash     bytea,
  success     boolean not null,
  at          timestamptz not null default now()
);
create index on private.auth_attempts (phone, at desc);
create index on private.auth_attempts (device_hash, at desc);
create index on private.auth_attempts (ip_hash, at desc);

create table private.password_resets (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references auth.users(id) on delete cascade,
  level         int  not null check (level between 1 and 3),
  requested_by  uuid references auth.users(id),
  school_id     uuid references public.schools(id) on delete set null,
  status        text not null default 'approuvee'
                check (status in ('approuvee', 'effectuee', 'contestee', 'annulee')),
  scheduled_for timestamptz not null default now(),   -- niveau 3 : +48 heures
  documents     text,                                 -- niveau 3 : pièces vérifiées
  created_at    timestamptz not null default now(),
  done_at       timestamptz
);
create index on private.password_resets (status, scheduled_for);

-- Notifications (ex. : « le mot de passe de X va être réinitialisé »)
create table public.notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users(id) on delete cascade,
  school_id  uuid references public.schools(id) on delete cascade,
  message    text not null,
  created_at timestamptz not null default now(),
  read_at    timestamptz
);
create index on public.notifications (user_id, created_at desc);
alter table public.notifications enable row level security;
revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;
create policy notifications_own on public.notifications for select to authenticated
  using (user_id = auth.uid());

-- ---------------------------------------------------------------------
-- 3. Numéro de téléphone : formats acceptés → +243XXXXXXXXX
--    0812345678 · 812345678 · 243812345678 · 00243 812 345 678 · +243-81-234-5678
-- ---------------------------------------------------------------------
create function private.normalize_phone(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare d text := regexp_replace(coalesce(p, ''), '[\s().\-]', '', 'g');
begin
  if d ~ '^\+243[0-9]{9}$' then return d; end if;
  if d ~ '^00243[0-9]{9}$' then return '+' || substr(d, 3); end if;
  if d ~ '^243[0-9]{9}$'   then return '+' || d; end if;
  if d ~ '^0[0-9]{9}$'     then return '+243' || substr(d, 2); end if;
  if d ~ '^[0-9]{9}$'      then return '+243' || d; end if;
  return null;
end $$;

-- ---------------------------------------------------------------------
-- 4. Limites : blocage temporaire et limite d'inscriptions
--    Connexion / code de secours : 5 échecs en 15 min pour un numéro → 15 min
--                                  30 échecs en 15 min depuis une adresse → 15 min
--    Inscription : 3 par appareil et par heure, 20 par adresse et par heure
--    (adresse large : en RDC, beaucoup de téléphones partagent la même adresse)
-- ---------------------------------------------------------------------
create function private.rate_check(p_kind text, p_phone text, p_device bytea, p_ip bytea)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_phone text := private.normalize_phone(p_phone);
  v_since timestamptz;
  v_until timestamptz;
begin
  if p_kind in ('connexion', 'code_secours') then
    -- échecs comptés depuis la dernière réussite, sur 15 minutes
    select greatest(now() - interval '15 minutes',
                    coalesce(max(at) filter (where success), '-infinity'))
      into v_since
    from private.auth_attempts where phone = v_phone and kind in ('connexion', 'code_secours');

    select min(at) + interval '15 minutes' into v_until from (
      select at from private.auth_attempts
      where phone = v_phone and kind in ('connexion', 'code_secours') and not success and at > v_since
      order by at desc limit 5) last5
    having count(*) >= 5;

    if v_until is null and p_ip is not null then
      select min(at) + interval '15 minutes' into v_until from (
        select at from private.auth_attempts
        where ip_hash = p_ip and kind in ('connexion', 'code_secours') and not success
          and at > now() - interval '15 minutes'
        order by at desc limit 30) last30
      having count(*) >= 30;
    end if;

  elsif p_kind = 'inscription' then
    if p_device is not null then
      select min(at) + interval '1 hour' into v_until from (
        select at from private.auth_attempts
        where kind = 'inscription' and device_hash = p_device and at > now() - interval '1 hour'
        order by at desc limit 3) d
      having count(*) >= 3;
    end if;
    if v_until is null and p_ip is not null then
      select min(at) + interval '1 hour' into v_until from (
        select at from private.auth_attempts
        where kind = 'inscription' and ip_hash = p_ip and at > now() - interval '1 hour'
        order by at desc limit 20) i
      having count(*) >= 20;
    end if;
  else
    raise exception 'Type de tentative inconnu';
  end if;

  if v_until is not null and v_until > now() then
    return jsonb_build_object('allowed', false,
      'retry_after_seconds', ceil(extract(epoch from v_until - now()))::int);
  end if;
  return jsonb_build_object('allowed', true, 'retry_after_seconds', 0);
end $$;

create function private.record_attempt(p_kind text, p_phone text, p_device bytea, p_ip bytea, p_success boolean)
returns void language sql security definer set search_path = '' as $$
  insert into private.auth_attempts (kind, phone, device_hash, ip_hash, success)
  values (p_kind, private.normalize_phone(p_phone), p_device, p_ip, p_success);
$$;

-- ---------------------------------------------------------------------
-- 5. Création du profil (après création du compte par le serveur)
--    + 8 codes de secours (empreintes seulement)
-- ---------------------------------------------------------------------
create function private.check_code_hashes(p_hashes bytea[]) returns void
language plpgsql immutable set search_path = '' as $$
begin
  if coalesce(array_length(p_hashes, 1), 0) <> 8
     or exists (select 1 from unnest(p_hashes) h where h is null or length(h) <> 32)
     or (select count(distinct h) from unnest(p_hashes) h) <> 8 then
    raise exception 'Il faut exactement 8 codes de secours différents';
  end if;
end $$;

create function private.phone_available(p_phone text) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.normalize_phone(p_phone) is not null
     and not exists (select 1 from public.profiles where phone = private.normalize_phone(p_phone))
$$;

create function private.create_profile(p_user uuid, p_phone text, p_full_name text, p_code_hashes bytea[])
returns void language plpgsql security definer set search_path = '' as $$
declare v_phone text := private.normalize_phone(p_phone);
begin
  if v_phone is null then raise exception 'Numéro invalide : format +243 suivi de 9 chiffres'; end if;
  perform private.check_code_hashes(p_code_hashes);
  insert into public.profiles (user_id, phone, full_name) values (p_user, v_phone, trim(p_full_name));
  insert into private.recovery_codes (user_id, code_hash) select p_user, unnest(p_code_hashes);
  insert into public.audit_log (school_id, actor_id, action, target)
  values (null, p_user, 'compte.creation', p_user::text);
end $$;

-- ---------------------------------------------------------------------
-- 6. Codes de secours (niveau 2)
-- ---------------------------------------------------------------------
-- Rend l'utilisateur si le code est bon (le code est alors consommé), sinon null.
create function private.consume_recovery_code(p_phone text, p_code_hash bytea)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_user uuid; v_code bigint;
begin
  select user_id into v_user from public.profiles where phone = private.normalize_phone(p_phone);
  if v_user is null then return null; end if;
  update private.recovery_codes set used_at = now()
  where id = (select id from private.recovery_codes
              where user_id = v_user and code_hash = p_code_hash and used_at is null
              for update limit 1)
  returning id into v_code;
  if v_code is null then return null; end if;
  insert into public.audit_log (actor_id, action, target) values (v_user, 'code_secours.utilise', v_user::text);
  return v_user;
end $$;

-- Remplace tous les codes (après une réinitialisation de niveau 2, ou à la demande)
create function private.replace_recovery_codes(p_user uuid, p_code_hashes bytea[])
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.check_code_hashes(p_code_hashes);
  delete from private.recovery_codes where user_id = p_user;
  insert into private.recovery_codes (user_id, code_hash) select p_user, unnest(p_code_hashes);
  insert into public.audit_log (actor_id, action, target) values (p_user, 'codes_secours.renouveles', p_user::text);
end $$;

create function private.recovery_codes_left(p_user uuid) returns int
language sql stable security definer set search_path = '' as $$
  select count(*)::int from private.recovery_codes where user_id = p_user and used_at is null
$$;

-- ---------------------------------------------------------------------
-- 7. Réinitialisations de mot de passe
-- ---------------------------------------------------------------------
-- Prévient le compte concerné et tous les propriétaires/administrateurs de ses écoles,
-- et inscrit l'action au journal de chacune de ses écoles.
create function private.announce_reset(p_reset uuid, p_message text, p_action text)
returns void language plpgsql security definer set search_path = '' as $$
declare r record; v_user uuid; v_level int;
begin
  select user_id, level into v_user, v_level from private.password_resets where id = p_reset;
  insert into public.notifications (user_id, school_id, message)
  select distinct on (x.user_id) x.user_id, x.school_id, p_message from (
    select v_user as user_id, null::uuid as school_id
    union all
    select a.user_id, a.school_id from public.school_members t
    join public.school_members a on a.school_id = t.school_id
    where t.user_id = v_user and a.active and a.role in ('proprietaire', 'administrateur')
  ) x;
  for r in select distinct school_id from public.school_members where user_id = v_user loop
    insert into public.audit_log (school_id, actor_id, action, target, details)
    values (r.school_id, auth.uid(), p_action, v_user::text,
            jsonb_build_object('demande', p_reset, 'niveau', v_level));
  end loop;
  if not found then
    insert into public.audit_log (actor_id, action, target, details)
    values (auth.uid(), p_action, v_user::text, jsonb_build_object('demande', p_reset, 'niveau', v_level));
  end if;
end $$;

-- Niveau 1 : un propriétaire/administrateur (double authentification faite)
-- autorise la réinitialisation d'un membre de son école.
-- Appelée par l'utilisateur connecté ; le serveur change ensuite le mot de passe.
create function public.authorize_member_password_reset(p_school uuid, p_target uuid)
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
  -- Le même compte sert dans toutes ses écoles : il faut être administrateur de chacune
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

-- Niveau 2 : enregistrement (le serveur a vérifié le code de secours)
create function private.record_recovery_reset(p_user uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_reset uuid;
begin
  insert into private.password_resets (user_id, level, requested_by, status, done_at)
  values (p_user, 2, p_user, 'effectuee', now()) returning id into v_reset;
  perform private.announce_reset(v_reset,
    'Le mot de passe de ce compte a été changé avec un code de secours.',
    'mot_de_passe.reinit_niveau2');
  return v_reset;
end $$;

-- Niveau 3 : demande vérifiée par l'équipe SMART PRESENCE
-- (lettre signée et cachetée du directeur + pièce d'identité) → exécution dans 48 h
create function private.schedule_platform_reset(p_phone text, p_admin uuid, p_documents text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_user uuid; v_reset uuid;
begin
  if not exists (select 1 from private.platform_admins where user_id = p_admin) then
    raise exception 'Réservé à l''équipe SMART PRESENCE';
  end if;
  if coalesce(length(trim(p_documents)), 0) < 10 then
    raise exception 'Décrire les pièces vérifiées (lettre, cachet, pièce d''identité)';
  end if;
  select user_id into v_user from public.profiles where phone = private.normalize_phone(p_phone);
  if v_user is null then raise exception 'Aucun compte pour ce numéro'; end if;

  insert into private.password_resets (user_id, level, requested_by, scheduled_for, documents)
  values (v_user, 3, p_admin, now() + interval '48 hours', p_documents) returning id into v_reset;
  perform private.announce_reset(v_reset,
    'Une demande de réinitialisation du mot de passe a été acceptée par SMART PRESENCE. '
    || 'Elle sera faite dans 48 heures. Si vous ne la reconnaissez pas, contestez-la tout de suite.',
    'mot_de_passe.reinit_niveau3_programmee');
  return v_reset;
end $$;

-- Pendant les 48 heures, la personne concernée ou un administrateur de son école peut contester
create function public.contest_password_reset(p_reset uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_user uuid;
begin
  select user_id into v_user from private.password_resets
  where id = p_reset and level = 3 and status = 'approuvee' and scheduled_for > now()
  for update;
  if v_user is null then raise exception 'Demande introuvable ou déjà traitée'; end if;
  if v_user <> auth.uid() and not exists (
       select 1 from public.school_members t where t.user_id = v_user
       and private.has_role(t.school_id, '{proprietaire,administrateur}')) then
    raise exception 'Seule la personne concernée ou un administrateur de son école peut contester';
  end if;
  update private.password_resets set status = 'contestee' where id = p_reset;
  perform private.announce_reset(p_reset,
    'La demande de réinitialisation du mot de passe a été contestée et bloquée.',
    'mot_de_passe.reinit_niveau3_contestee');
end $$;

-- Demandes de niveau 3 arrivées à échéance (le serveur les exécute)
create function private.due_platform_resets() returns table (reset_id uuid, user_id uuid)
language sql stable security definer set search_path = '' as $$
  select id, user_id from private.password_resets
  where level = 3 and status = 'approuvee' and scheduled_for <= now()
$$;

-- Le serveur confirme que le mot de passe a été changé (niveaux 1 et 3)
create function private.complete_password_reset(p_reset uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  update private.password_resets set status = 'effectuee', done_at = now()
  where id = p_reset and status = 'approuvee' and scheduled_for <= now();
  if not found then raise exception 'Réinitialisation non autorisée, contestée ou pas encore à échéance'; end if;
  perform private.announce_reset(p_reset, 'Le mot de passe de ce compte a été réinitialisé.',
                                 'mot_de_passe.reinit_effectuee');
end $$;

-- Lire une notification
create function public.mark_notification_read(p_id uuid) returns void
language sql security definer set search_path = '' as $$
  update public.notifications set read_at = now()
  where id = p_id and user_id = auth.uid() and read_at is null;
$$;

-- ---------------------------------------------------------------------
-- 8. Droits d'exécution
-- ---------------------------------------------------------------------
revoke execute on all functions in schema private from public, anon, authenticated;
grant execute on function private.my_role(uuid), private.has_role(uuid, public.member_role[]),
  private.teaches(uuid) to authenticated;

grant usage on schema private to service_role;
grant execute on function
  private.normalize_phone(text), private.rate_check(text, text, bytea, bytea),
  private.record_attempt(text, text, bytea, bytea, boolean), private.phone_available(text),
  private.create_profile(uuid, text, text, bytea[]), private.consume_recovery_code(text, bytea),
  private.replace_recovery_codes(uuid, bytea[]), private.recovery_codes_left(uuid),
  private.record_recovery_reset(uuid), private.schedule_platform_reset(text, uuid, text),
  private.due_platform_resets(), private.complete_password_reset(uuid)
  to service_role;

revoke execute on function public.authorize_member_password_reset(uuid, uuid),
  public.contest_password_reset(uuid), public.mark_notification_read(uuid) from public, anon;
grant execute on function public.authorize_member_password_reset(uuid, uuid),
  public.contest_password_reset(uuid), public.mark_notification_read(uuid) to authenticated;
