-- =====================================================================
-- SMART PRESENCE — Étape 2 : structure de la base
-- Écoles, équipe et rôles, années, options, classes, élèves,
-- inscriptions (matricules), cartes, présences, tentatives de scan,
-- journal impossible à modifier.
--
-- Règle de sécurité : le navigateur ne peut QUE LIRE (et seulement les
-- données de son école, selon son rôle). Toute écriture passe par des
-- fonctions serveur contrôlées (schéma "private", appelées par les
-- fonctions publiques des étapes suivantes).
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;
create extension if not exists unaccent with schema extensions;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Types
-- ---------------------------------------------------------------------
create type public.member_role as enum
  ('proprietaire', 'administrateur', 'secretariat', 'enseignant', 'agent_scan');
create type public.school_cycle as enum ('P', 'E', 'H');   -- Primaire, Éducation de base (7e-8e), Humanités
create type public.attendance_status as enum ('present', 'retard', 'absent');
create type public.scan_result as enum
  ('present', 'retard', 'deja_enregistre', 'carte_expiree', 'carte_inconnue', 'carte_revoquee');

-- ---------------------------------------------------------------------
-- Profils (numéro de téléphone unique, jamais d'e-mail montré)
-- ---------------------------------------------------------------------
create table public.profiles (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  phone      text not null unique check (phone ~ '^\+243[0-9]{9}$'),
  full_name  text not null check (length(trim(full_name)) between 2 and 120),
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- Écoles et réglages
-- ---------------------------------------------------------------------
create table public.schools (
  id             uuid primary key default gen_random_uuid(),
  name           text not null check (length(trim(name)) between 2 and 120),
  late_time      time not null default '07:30',          -- heure de retard, modifiable
  max_class_size int  not null default 60 check (max_class_size between 1 and 200),
  timezone       text not null default 'Africa/Kinshasa' -- Africa/Lubumbashi pour l'Est
                 check (timezone in ('Africa/Kinshasa', 'Africa/Lubumbashi')),
  created_at     timestamptz not null default now()
);

create table public.school_members (
  school_id  uuid not null references public.schools(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  role       public.member_role not null,
  active     boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (school_id, user_id)
);
create index on public.school_members (user_id);

-- ---------------------------------------------------------------------
-- Années scolaires
-- ---------------------------------------------------------------------
create table public.school_years (
  id                   uuid primary key default gen_random_uuid(),
  school_id            uuid not null references public.schools(id) on delete cascade,
  start_year           int  not null check (start_year between 2024 and 2100),
  label                text generated always as (start_year::text || '-' || (start_year + 1)::text) stored,  -- 2026-2027
  short_label          text generated always as (lpad((start_year % 100)::text, 2, '0') || '-' || lpad(((start_year + 1) % 100)::text, 2, '0')) stored, -- 26-27
  starts_on            date not null,
  ends_on              date not null,
  status               text not null default 'active' check (status in ('active', 'archivee')),
  matricules_frozen_at timestamptz,   -- après cette date, les matricules ne bougent plus
  archived_at          timestamptz,
  unique (school_id, start_year),
  check (ends_on > starts_on)
);
create unique index school_years_one_active on public.school_years (school_id) where status = 'active';

-- ---------------------------------------------------------------------
-- Options des humanités (liste libre, propre à chaque école)
-- ---------------------------------------------------------------------
create table public.humanities_options (
  id        uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  code      text not null check (code ~ '^[A-Z]{2,6}$'),     -- ex. PED
  name      text not null check (length(trim(name)) between 2 and 80), -- ex. Pédagogie générale
  active    boolean not null default true,
  unique (school_id, code)
);

-- ---------------------------------------------------------------------
-- Classes (créées pour une année)
-- ---------------------------------------------------------------------
create table public.classes (
  id        uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  year_id   uuid not null references public.school_years(id) on delete cascade,
  cycle     public.school_cycle not null,
  level     int  not null,
  option_id uuid references public.humanities_options(id),
  section   text not null check (section ~ '^[A-Z]{1,2}$'),
  capacity  int check (capacity between 1 and 200),          -- sinon : réglage de l'école
  check (
    (cycle = 'P' and level between 1 and 6 and option_id is null) or
    (cycle = 'E' and level between 7 and 8 and option_id is null) or
    (cycle = 'H' and level between 1 and 4 and option_id is not null)
  ),
  unique nulls not distinct (year_id, cycle, level, option_id, section)
);
create index on public.classes (school_id, year_id);

create table public.class_teachers (
  class_id uuid not null references public.classes(id) on delete cascade,
  user_id  uuid not null references auth.users(id) on delete cascade,
  primary key (class_id, user_id)
);

-- ---------------------------------------------------------------------
-- Élèves : "id" est l'identifiant interne caché, il ne change jamais
-- ---------------------------------------------------------------------
create table public.students (
  id                uuid primary key default gen_random_uuid(),
  school_id         uuid not null references public.schools(id) on delete cascade,
  last_name         text not null check (length(trim(last_name)) between 1 and 60),   -- nom
  post_name         text check (post_name is null or length(trim(post_name)) between 1 and 60), -- postnom
  first_name        text check (first_name is null or length(trim(first_name)) between 1 and 60), -- prénom
  photo_path        text,             -- stockage privé, lien temporaire
  photo_consent_at  timestamptz,      -- accord du directeur et des parents
  status            text not null default 'actif' check (status in ('actif', 'parti')),
  created_at        timestamptz not null default now(),
  check (photo_path is null or photo_consent_at is not null)
);
create index on public.students (school_id);

-- Inscription d'un élève dans une classe pour une année (porte le matricule)
create table public.enrollments (
  id         uuid primary key default gen_random_uuid(),
  school_id  uuid not null references public.schools(id) on delete cascade,
  year_id    uuid not null references public.school_years(id) on delete cascade,
  class_id   uuid not null references public.classes(id),          -- classe actuelle
  numbered_class_id uuid not null references public.classes(id),   -- classe où le numéro a été donné
  student_id uuid not null references public.students(id) on delete cascade,
  rank       int  not null check (rank between 1 and 999),
  matricule  text not null,
  created_at timestamptz not null default now(),
  unique (student_id, year_id),
  constraint enrollments_rank_unique unique (numbered_class_id, rank) deferrable initially deferred,
  constraint enrollments_matricule_unique unique (year_id, matricule) deferrable initially deferred
);
create index on public.enrollments (class_id);

-- ---------------------------------------------------------------------
-- Cartes : seul le HACHÉ du jeton est gardé
-- ---------------------------------------------------------------------
create table public.cards (
  id             uuid primary key default gen_random_uuid(),
  school_id      uuid not null references public.schools(id) on delete cascade,
  enrollment_id  uuid not null references public.enrollments(id) on delete cascade,
  token_hash     bytea not null unique check (length(token_hash) = 32),  -- SHA-256
  issued_at      timestamptz not null default now(),
  expires_at     timestamptz not null,
  revoked_at     timestamptz,
  revoked_reason text
);
create unique index cards_one_active on public.cards (enrollment_id) where revoked_at is null;

-- ---------------------------------------------------------------------
-- Présences : une ligne par élève et par jour
-- ---------------------------------------------------------------------
create table public.attendance (
  id            uuid primary key default gen_random_uuid(),
  school_id     uuid not null references public.schools(id) on delete cascade,
  year_id       uuid not null references public.school_years(id) on delete cascade,
  class_id      uuid not null references public.classes(id),
  enrollment_id uuid not null references public.enrollments(id) on delete cascade,
  day           date not null,
  scanned_at    timestamptz,               -- colonne "Heure"
  status        public.attendance_status not null,  -- colonne "Statut"
  reason        text check (reason is null or length(reason) <= 200), -- colonne "Motif"
  source        text not null default 'scan' check (source in ('scan', 'hors_ligne', 'manuel')),
  recorded_by   uuid references auth.users(id),
  device_id     text,
  created_at    timestamptz not null default now(),
  unique (enrollment_id, day)
);
create index on public.attendance (class_id, day);

-- Toutes les tentatives de scan (y compris cartes inconnues) : limites et contrôle
create table public.scan_events (
  id          bigint generated always as identity primary key,
  school_id   uuid references public.schools(id) on delete cascade,
  card_id     uuid references public.cards(id) on delete set null,
  result      public.scan_result not null,
  scanned_by  uuid references auth.users(id),
  device_id   text,
  offline     boolean not null default false,
  scanned_at  timestamptz not null,
  received_at timestamptz not null default now()
);
create index on public.scan_events (scanned_by, received_at);

-- ---------------------------------------------------------------------
-- Journal des actions sensibles : ajout seulement
-- ---------------------------------------------------------------------
create table public.audit_log (
  id        bigint generated always as identity primary key,
  school_id uuid references public.schools(id) on delete set null,
  actor_id  uuid,
  action    text not null,
  target    text,
  details   jsonb not null default '{}'::jsonb,
  at        timestamptz not null default now()
);
create index on public.audit_log (school_id, at desc);

create function private.audit_log_immutable() returns trigger language plpgsql as $$
begin
  raise exception 'Le journal ne peut pas être modifié ni effacé';
end $$;
create trigger audit_log_no_update before update or delete on public.audit_log
  for each row execute function private.audit_log_immutable();
create trigger audit_log_no_truncate before truncate on public.audit_log
  for each statement execute function private.audit_log_immutable();

create function private.log(p_school uuid, p_action text, p_target text, p_details jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = '' as $$
  insert into public.audit_log (school_id, actor_id, action, target, details)
  values (p_school, auth.uid(), p_action, p_target, coalesce(p_details, '{}'::jsonb));
$$;

-- =====================================================================
-- Matricules
-- Format : niveau + cycle + section + "-" + rang (3 chiffres) + "/" + année
--   Primaire          4PB-014/26-27
--   Éducation de base 7EB-006/26-27
--   Humanités         2H-PED-A-021/26-27
-- =====================================================================
create function private.class_code(p_class uuid) returns text
language sql stable security definer set search_path = '' as $$
  select case c.cycle
           when 'H' then c.level || 'H-' || o.code || '-' || c.section
           else c.level || c.cycle::text || c.section
         end
  from public.classes c left join public.humanities_options o on o.id = c.option_id
  where c.id = p_class
$$;

create function private.format_matricule(p_class uuid, p_rank int) returns text
language sql stable security definer set search_path = '' as $$
  select private.class_code(p_class) || '-' || lpad(p_rank::text, 3, '0') || '/' || y.short_label
  from public.classes c join public.school_years y on y.id = c.year_id
  where c.id = p_class
$$;

-- Clé de tri alphabétique : sans accents, sans casse, espaces nettoyés
create function private.sort_key(p text) returns text
language sql stable set search_path = '' as $$
  select upper(regexp_replace(extensions.unaccent(coalesce(trim(p), '')), '\s+', ' ', 'g'))
$$;

-- Avant une insertion : contrôle de l'effectif et numéro suivant de la classe
create function private.enrollment_before_insert() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_cap int; v_count int; v_school uuid; v_year uuid;
begin
  select c.school_id, c.year_id, coalesce(c.capacity, s.max_class_size)
    into v_school, v_year, v_cap
  from public.classes c join public.schools s on s.id = c.school_id
  where c.id = new.class_id
  for update of c;  -- évite deux numéros identiques en même temps

  if v_school is distinct from new.school_id or v_year is distinct from new.year_id then
    raise exception 'La classe n''appartient pas à cette école ou à cette année';
  end if;
  if (select school_id from public.students where id = new.student_id) is distinct from new.school_id then
    raise exception 'L''élève n''appartient pas à cette école';
  end if;

  select count(*) into v_count from public.enrollments where class_id = new.class_id;
  if v_count >= v_cap then
    raise exception 'Classe complète (% élèves maximum)', v_cap;
  end if;

  new.numbered_class_id := new.class_id;
  select coalesce(max(rank), 0) + 1 into new.rank from public.enrollments where numbered_class_id = new.class_id;
  new.matricule := private.format_matricule(new.class_id, new.rank);
  return new;
end $$;
create trigger enrollments_before_insert before insert on public.enrollments
  for each row execute function private.enrollment_before_insert();

-- Après le gel : rang, matricule, classe et élève ne changent plus
create function private.enrollment_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_frozen timestamptz; v_status text;
begin
  select matricules_frozen_at, status into v_frozen, v_status from public.school_years where id = old.year_id;
  if v_status = 'archivee' then
    raise exception 'Année archivée : lecture seule';
  end if;
  if tg_op = 'UPDATE' and v_frozen is not null and
     (new.rank, new.matricule, new.numbered_class_id, new.student_id, new.year_id)
       is distinct from (old.rank, old.matricule, old.numbered_class_id, old.student_id, old.year_id) then
    raise exception 'Matricules figés pour cette année : modification impossible';
  end if;
  if tg_op = 'DELETE' and v_frozen is not null then
    raise exception 'Matricules figés pour cette année : suppression impossible';
  end if;
  return coalesce(new, old);
end $$;
create trigger enrollments_guard before update or delete on public.enrollments
  for each row execute function private.enrollment_guard();

-- Changement de classe en cours d'année.
-- Après le gel : l'élève GARDE son matricule (décision du 2026-12-06).
-- Avant le gel : il reçoit un numéro provisoire dans la nouvelle classe.
create function private.enrollment_class_change() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_cap int; v_count int; v_school uuid; v_year uuid; v_frozen timestamptz;
begin
  select c.school_id, c.year_id, coalesce(c.capacity, s.max_class_size)
    into v_school, v_year, v_cap
  from public.classes c join public.schools s on s.id = c.school_id
  where c.id = new.class_id
  for update of c;
  if v_school is distinct from old.school_id or v_year is distinct from old.year_id then
    raise exception 'La nouvelle classe doit être dans la même école et la même année';
  end if;
  select count(*) into v_count from public.enrollments where class_id = new.class_id;
  if v_count >= v_cap then
    raise exception 'Classe complète (% élèves maximum)', v_cap;
  end if;

  select matricules_frozen_at into v_frozen from public.school_years where id = old.year_id;
  if v_frozen is null then
    new.numbered_class_id := new.class_id;
    select coalesce(max(rank), 0) + 1 into new.rank from public.enrollments where numbered_class_id = new.class_id;
    new.matricule := private.format_matricule(new.class_id, new.rank);
  end if;
  return new;
end $$;
create trigger enrollments_class_change before update of class_id on public.enrollments
  for each row when (new.class_id is distinct from old.class_id)
  execute function private.enrollment_class_change();

create function private.change_class(p_enrollment uuid, p_class uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_old uuid;
begin
  select school_id, class_id into v_school, v_old from public.enrollments where id = p_enrollment;
  if v_school is null then raise exception 'Inscription introuvable'; end if;
  update public.enrollments set class_id = p_class where id = p_enrollment;
  perform private.log(v_school, 'eleve.changement_classe', p_enrollment::text,
                      jsonb_build_object('de', v_old, 'vers', p_class));
end $$;

-- Recalcul : par classe, ordre alphabétique (nom, postnom, prénom), puis figé
create function private.recalculate_matricules(p_year uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare v_n int; v_school uuid;
begin
  select school_id into v_school from public.school_years
  where id = p_year and status = 'active' and matricules_frozen_at is null
  for update;
  if v_school is null then
    raise exception 'Année introuvable, archivée ou déjà figée';
  end if;

  with ordered as (
    select e.id,
           row_number() over (
             partition by e.class_id
             order by private.sort_key(s.last_name), private.sort_key(s.post_name),
                      private.sort_key(s.first_name), s.created_at, s.id
           ) as new_rank
    from public.enrollments e join public.students s on s.id = e.student_id
    where e.year_id = p_year
  )
  update public.enrollments e
     set rank = o.new_rank, numbered_class_id = e.class_id,
         matricule = private.format_matricule(e.class_id, o.new_rank::int)
  from ordered o where o.id = e.id;
  get diagnostics v_n = row_count;

  perform private.log(v_school, 'matricules.recalcul', p_year::text, jsonb_build_object('eleves', v_n));
  return v_n;
end $$;

create function private.freeze_matricules(p_year uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_school uuid;
begin
  update public.school_years set matricules_frozen_at = now()
  where id = p_year and status = 'active' and matricules_frozen_at is null
  returning school_id into v_school;
  if v_school is null then
    raise exception 'Année introuvable, archivée ou déjà figée';
  end if;
  perform private.log(v_school, 'matricules.gel', p_year::text);
end $$;

-- Une année archivée est en lecture seule (présences)
create function private.attendance_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select status from public.school_years where id = coalesce(new.year_id, old.year_id)) = 'archivee' then
    raise exception 'Année archivée : lecture seule';
  end if;
  return coalesce(new, old);
end $$;
create trigger attendance_guard before insert or update or delete on public.attendance
  for each row execute function private.attendance_guard();

-- =====================================================================
-- Cartes : le jeton (256 bits) est rendu UNE fois, seul son haché est gardé
-- =====================================================================
create function private.hash_token(p_token text) returns bytea
language sql immutable set search_path = '' as $$
  select extensions.digest(p_token, 'sha256')
$$;

create function private.issue_card(p_enrollment uuid, p_reason text default 'emission')
returns text language plpgsql security definer set search_path = '' as $$
declare v_token text; v_school uuid; v_ends date; v_tz text; v_status text;
begin
  select e.school_id, y.ends_on, s.timezone, y.status into v_school, v_ends, v_tz, v_status
  from public.enrollments e
  join public.school_years y on y.id = e.year_id
  join public.schools s on s.id = e.school_id
  where e.id = p_enrollment;
  if v_school is null then raise exception 'Inscription introuvable'; end if;
  if v_status <> 'active' then raise exception 'Année archivée : aucune nouvelle carte'; end if;

  -- L'ancienne carte (perdue, abîmée) est révoquée tout de suite
  update public.cards set revoked_at = now(), revoked_reason = coalesce(p_reason, 'remplacement')
  where enrollment_id = p_enrollment and revoked_at is null;

  v_token := translate(encode(extensions.gen_random_bytes(32), 'base64'), '+/=', '-_');
  insert into public.cards (school_id, enrollment_id, token_hash, expires_at)
  values (v_school, p_enrollment, private.hash_token(v_token),
          ((v_ends + 1)::timestamp at time zone v_tz));  -- fin du dernier jour de l'année
  perform private.log(v_school, 'carte.emission', p_enrollment::text, jsonb_build_object('motif', p_reason));
  return v_token;
end $$;

create function private.revoke_card(p_card uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_school uuid;
begin
  update public.cards set revoked_at = now(), revoked_reason = p_reason
  where id = p_card and revoked_at is null returning school_id into v_school;
  if v_school is null then raise exception 'Carte introuvable ou déjà révoquée'; end if;
  perform private.log(v_school, 'carte.revocation', p_card::text, jsonb_build_object('motif', p_reason));
end $$;

-- =====================================================================
-- Droits d'accès
-- =====================================================================
create function private.my_role(p_school uuid) returns public.member_role
language sql stable security definer set search_path = '' as $$
  select role from public.school_members
  where school_id = p_school and user_id = auth.uid() and active
$$;

create function private.has_role(p_school uuid, p_roles public.member_role[]) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(private.my_role(p_school) = any(p_roles), false)
$$;

create function private.teaches(p_class uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.class_teachers where class_id = p_class and user_id = auth.uid())
$$;

grant usage on schema private to authenticated;
-- Les autres fonctions "private" ne sont appelables que par les fonctions serveur
revoke execute on all functions in schema private from public, anon;
grant execute on function private.my_role(uuid), private.has_role(uuid, public.member_role[]),
  private.teaches(uuid) to authenticated;

-- Aucune écriture depuis le navigateur ; lecture seulement selon les règles
do $$
declare t text;
begin
  foreach t in array array['profiles','schools','school_members','school_years','humanities_options',
                           'classes','class_teachers','students','enrollments','cards','attendance',
                           'scan_events','audit_log'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

grant select on public.profiles, public.schools, public.school_members, public.school_years,
  public.humanities_options, public.classes, public.class_teachers, public.students,
  public.enrollments, public.attendance, public.audit_log to authenticated;
-- Cartes : le haché n'est jamais lisible
grant select (id, school_id, enrollment_id, issued_at, expires_at, revoked_at, revoked_reason)
  on public.cards to authenticated;

-- Raccourcis de rôles
-- gestion   = propriétaire, administrateur, secrétariat
-- direction = propriétaire, administrateur
create policy profiles_self on public.profiles for select to authenticated
  using (user_id = auth.uid());

create policy schools_members on public.schools for select to authenticated
  using (private.my_role(id) is not null);

create policy members_read on public.school_members for select to authenticated
  using (user_id = auth.uid()
         or private.has_role(school_id, '{proprietaire,administrateur}'));

create policy years_read on public.school_years for select to authenticated
  using (private.my_role(school_id) is not null);

create policy options_read on public.humanities_options for select to authenticated
  using (private.my_role(school_id) is not null);

create policy classes_read on public.classes for select to authenticated
  using (private.has_role(school_id, '{proprietaire,administrateur,secretariat}')
         or (private.has_role(school_id, '{enseignant}') and private.teaches(id)));

create policy class_teachers_read on public.class_teachers for select to authenticated
  using (user_id = auth.uid()
         or exists (select 1 from public.classes c where c.id = class_id
                    and private.has_role(c.school_id, '{proprietaire,administrateur,secretariat}')));

create policy students_read on public.students for select to authenticated
  using (private.has_role(school_id, '{proprietaire,administrateur,secretariat}')
         or (private.has_role(school_id, '{enseignant}') and exists (
               select 1 from public.enrollments e
               where e.student_id = students.id and private.teaches(e.class_id))));

create policy enrollments_read on public.enrollments for select to authenticated
  using (private.has_role(school_id, '{proprietaire,administrateur,secretariat}')
         or (private.has_role(school_id, '{enseignant}') and private.teaches(class_id)));

create policy cards_read on public.cards for select to authenticated
  using (private.has_role(school_id, '{proprietaire,administrateur,secretariat}'));

create policy attendance_read on public.attendance for select to authenticated
  using (private.has_role(school_id, '{proprietaire,administrateur,secretariat}')
         or (private.has_role(school_id, '{enseignant}') and private.teaches(class_id)));

create policy audit_read on public.audit_log for select to authenticated
  using (private.has_role(school_id, '{proprietaire,administrateur}'));
-- scan_events : aucune lecture depuis le navigateur (aucune règle = rien de visible)
