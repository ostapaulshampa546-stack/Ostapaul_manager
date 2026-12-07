-- =====================================================================
-- SMART PRESENCE — Étape 3b : fonctions-relais pour le serveur
-- Le schéma "private" n'est pas exposé par Supabase. Ces relais (préfixe sp_srv_)
-- sont appelables UNIQUEMENT avec la clé serveur (service_role), jamais depuis
-- le navigateur. Les empreintes arrivent en hexadécimal (64 caractères).
-- =====================================================================

create function private.hex32(p text) returns bytea
language plpgsql immutable set search_path = '' as $$
begin
  if p is null then return null; end if;
  if p !~ '^[0-9a-f]{64}$' then raise exception 'Empreinte invalide'; end if;
  return decode(p, 'hex');
end $$;

create function public.sp_srv_rate_check(p_kind text, p_phone text, p_device text, p_ip text)
returns jsonb language sql security definer set search_path = '' as $$
  select private.rate_check(p_kind, p_phone, private.hex32(p_device), private.hex32(p_ip))
$$;

create function public.sp_srv_record_attempt(p_kind text, p_phone text, p_device text, p_ip text, p_success boolean)
returns void language sql security definer set search_path = '' as $$
  select private.record_attempt(p_kind, p_phone, private.hex32(p_device), private.hex32(p_ip), p_success)
$$;

create function public.sp_srv_phone_available(p_phone text) returns boolean
language sql security definer set search_path = '' as $$
  select private.phone_available(p_phone)
$$;

create function public.sp_srv_create_profile(p_user uuid, p_phone text, p_full_name text, p_code_hashes text[])
returns void language sql security definer set search_path = '' as $$
  select private.create_profile(p_user, p_phone, p_full_name,
    (select array_agg(private.hex32(h)) from unnest(p_code_hashes) h))
$$;

create function public.sp_srv_consume_recovery_code(p_phone text, p_code_hash text) returns uuid
language sql security definer set search_path = '' as $$
  select private.consume_recovery_code(p_phone, private.hex32(p_code_hash))
$$;

create function public.sp_srv_replace_recovery_codes(p_user uuid, p_code_hashes text[]) returns void
language sql security definer set search_path = '' as $$
  select private.replace_recovery_codes(p_user,
    (select array_agg(private.hex32(h)) from unnest(p_code_hashes) h))
$$;

create function public.sp_srv_recovery_codes_left(p_user uuid) returns int
language sql security definer set search_path = '' as $$
  select private.recovery_codes_left(p_user)
$$;

create function public.sp_srv_record_recovery_reset(p_user uuid) returns uuid
language sql security definer set search_path = '' as $$
  select private.record_recovery_reset(p_user)
$$;

create function public.sp_srv_complete_password_reset(p_reset uuid) returns void
language sql security definer set search_path = '' as $$
  select private.complete_password_reset(p_reset)
$$;

-- Après un changement de mot de passe : toutes les sessions ouvertes sont fermées
create function public.sp_srv_revoke_sessions(p_user uuid) returns void
language sql security definer set search_path = '' as $$
  delete from auth.sessions where user_id = p_user;
$$;

-- Droits : serveur seulement
do $$
declare f text;
begin
  for f in select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname like 'sp\_srv\_%' loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
end $$;
revoke execute on function private.hex32(text) from public, anon, authenticated;
