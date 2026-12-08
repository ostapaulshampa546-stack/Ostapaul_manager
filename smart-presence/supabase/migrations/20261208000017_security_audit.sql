-- Étape 9 — Audit de sécurité : corrections de la base
-- 1. Six fonctions internes étaient appelables par tout le monde (droit donné par défaut à leur création).
--    Elles ne servent qu'à l'intérieur des fonctions serveur : on ferme.
revoke execute on function private.attendance_target(uuid, uuid), private.can_call(uuid),
  private.can_correct_day(uuid, date), private.can_scan(uuid), private.default_status(uuid, date),
  private.scan_allowed(uuid, uuid) from public, anon, authenticated;

-- Pour la suite : aucune nouvelle fonction n'est appelable par défaut ; chaque droit est donné à la main.
alter default privileges in schema public revoke execute on functions from public, anon;
alter default privileges in schema private revoke execute on functions from public, anon, authenticated;

-- 2. Tables internes : règles d'accès activées (aucune règle = aucune lecture), en plus de l'absence de droits.
alter table private.auth_attempts enable row level security;
alter table private.member_invites enable row level security;
alter table private.mfa_resets enable row level security;
alter table private.offline_scan_receipts enable row level security;
alter table private.password_resets enable row level security;
alter table private.photo_uploads enable row level security;
alter table private.platform_admins enable row level security;
alter table private.recovery_codes enable row level security;
alter table private.school_invites enable row level security;

-- 3. Ménage des traces techniques (le journal des actions, lui, n'est jamais effacé)
create function private.purge_old_rows() returns void language sql security definer set search_path = '' as $$
  delete from private.offline_scan_receipts where created_at < now() - interval '60 days';
  delete from private.auth_attempts where at < now() - interval '90 days';
$$;
revoke execute on function private.purge_old_rows() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('sp-menage-nocturne', '17 1 * * *', 'select private.purge_old_rows()');
  end if;
end $$;
