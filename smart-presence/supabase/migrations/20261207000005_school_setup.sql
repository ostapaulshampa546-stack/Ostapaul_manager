-- =====================================================================
-- SMART PRESENCE — Étape 4a : création de l'école, réglages, options, classes
-- Fonctions appelées par l'utilisateur connecté (via le serveur de l'application).
-- Chacune vérifie elle-même les droits : rôle dans l'école + double authentification.
-- =====================================================================

-- Création d'une école : le créateur en devient propriétaire.
-- Exige la double authentification (aal2) et un profil. 3 écoles au plus par personne.
create function public.create_school(
  p_name text, p_start_year int, p_starts_on date default null, p_ends_on date default null,
  p_timezone text default 'Africa/Kinshasa'
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_me uuid := auth.uid(); v_school uuid; v_year uuid;
begin
  if v_me is null then raise exception 'Connectez-vous'; end if;
  if coalesce(auth.jwt() ->> 'aal', 'aal1') <> 'aal2' then
    raise exception 'Activez d''abord la double authentification';
  end if;
  if not exists (select 1 from public.profiles where user_id = v_me) then
    raise exception 'Profil introuvable';
  end if;
  if (select count(*) from public.school_members where user_id = v_me and role = 'proprietaire') >= 3 then
    raise exception 'Vous dirigez déjà 3 écoles : contactez SMART PRESENCE pour en ajouter';
  end if;

  insert into public.schools (name, timezone) values (trim(p_name), p_timezone) returning id into v_school;
  insert into public.school_members (school_id, user_id, role) values (v_school, v_me, 'proprietaire');
  insert into public.school_years (school_id, start_year, starts_on, ends_on)
  values (v_school, p_start_year,
          coalesce(p_starts_on, make_date(p_start_year, 9, 1)),       -- 1er septembre
          coalesce(p_ends_on, make_date(p_start_year + 1, 7, 2)))      -- 2 juillet
  returning id into v_year;
  perform private.log(v_school, 'ecole.creation', v_school::text,
                      jsonb_build_object('nom', trim(p_name), 'annee', p_start_year));
  return v_school;
end $$;

-- Réglages : nom, heure de retard, effectif maximum, fuseau
create function public.update_school_settings(
  p_school uuid, p_name text, p_late_time time, p_max_class_size int, p_timezone text
) returns void language plpgsql security definer set search_path = '' as $$
declare v_old jsonb;
begin
  if not private.has_role(p_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs';
  end if;
  select jsonb_build_object('nom', name, 'retard', late_time, 'effectif', max_class_size, 'fuseau', timezone)
    into v_old from public.schools where id = p_school;
  update public.schools set name = trim(p_name), late_time = p_late_time,
         max_class_size = p_max_class_size, timezone = p_timezone
  where id = p_school;
  perform private.log(p_school, 'ecole.reglages', p_school::text, jsonb_build_object('avant', v_old,
    'apres', jsonb_build_object('nom', trim(p_name), 'retard', p_late_time, 'effectif', p_max_class_size, 'fuseau', p_timezone)));
end $$;

-- Options des humanités (liste libre)
create function public.save_option(p_school uuid, p_code text, p_name text, p_active boolean default true)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_code text := upper(trim(p_code));
begin
  if not private.has_role(p_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs';
  end if;
  insert into public.humanities_options (school_id, code, name, active)
  values (p_school, v_code, trim(p_name), p_active)
  on conflict (school_id, code) do update set name = excluded.name, active = excluded.active
  returning id into v_id;
  perform private.log(p_school, 'option.enregistrement', v_code, jsonb_build_object('nom', trim(p_name), 'active', p_active));
  return v_id;
end $$;

-- Création de classes en une fois : ex. 4e primaire, sections A, B, C
create function public.create_classes(
  p_school uuid, p_cycle public.school_cycle, p_level int, p_sections text[], p_option uuid default null
) returns int language plpgsql security definer set search_path = '' as $$
declare v_year uuid; v_n int; v_sections text[];
begin
  if not private.has_role(p_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs';
  end if;
  select id into v_year from public.school_years where school_id = p_school and status = 'active';
  if v_year is null then raise exception 'Aucune année scolaire active'; end if;
  if p_option is not null and not exists (
       select 1 from public.humanities_options where id = p_option and school_id = p_school and active) then
    raise exception 'Option inconnue ou désactivée';
  end if;
  select array_agg(distinct upper(trim(s))) into v_sections from unnest(p_sections) s where trim(s) <> '';
  if coalesce(array_length(v_sections, 1), 0) = 0 or array_length(v_sections, 1) > 26 then
    raise exception 'Choisissez de 1 à 26 sections';
  end if;

  insert into public.classes (school_id, year_id, cycle, level, option_id, section)
  select p_school, v_year, p_cycle, p_level, p_option, s from unnest(v_sections) s
  on conflict do nothing;
  get diagnostics v_n = row_count;
  perform private.log(p_school, 'classes.creation', v_year::text, jsonb_build_object(
    'cycle', p_cycle, 'niveau', p_level, 'option', p_option, 'sections', v_sections, 'creees', v_n));
  return v_n;
end $$;

-- Effectif propre à une classe (null = réglage de l'école)
create function public.set_class_capacity(p_class uuid, p_capacity int) returns void
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_count int;
begin
  select school_id into v_school from public.classes where id = p_class;
  if v_school is null or not private.has_role(v_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs';
  end if;
  select count(*) into v_count from public.enrollments where class_id = p_class;
  if p_capacity is not null and p_capacity < v_count then
    raise exception 'La classe compte déjà % élève(s)', v_count;
  end if;
  update public.classes set capacity = p_capacity where id = p_class;
  perform private.log(v_school, 'classe.effectif', p_class::text, jsonb_build_object('effectif', p_capacity));
end $$;

-- Suppression d'une classe vide seulement
create function public.delete_class(p_class uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_code text;
begin
  select school_id into v_school from public.classes where id = p_class;
  if v_school is null or not private.has_role(v_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs';
  end if;
  if exists (select 1 from public.enrollments where class_id = p_class or numbered_class_id = p_class) then
    raise exception 'Cette classe a des élèves : suppression impossible';
  end if;
  v_code := private.class_code(p_class);
  delete from public.classes where id = p_class;
  perform private.log(v_school, 'classe.suppression', v_code);
end $$;

-- Liste des classes avec leur code et leur effectif (lecture, selon les droits de la personne)
create view public.class_overview with (security_invoker = true) as
select c.id, c.school_id, c.year_id, c.cycle, c.level, c.section, c.option_id, o.code as option_code,
       o.name as option_name, coalesce(c.capacity, s.max_class_size) as capacity,
       (select count(*) from public.enrollments e where e.class_id = c.id)::int as students
from public.classes c
join public.schools s on s.id = c.school_id
left join public.humanities_options o on o.id = c.option_id;
revoke all on public.class_overview from anon, authenticated;
grant select on public.class_overview to authenticated;

-- Droits d'exécution
revoke execute on function public.create_school(text, int, date, date, text),
  public.update_school_settings(uuid, text, time, int, text), public.save_option(uuid, text, text, boolean),
  public.create_classes(uuid, public.school_cycle, int, text[], uuid), public.set_class_capacity(uuid, int),
  public.delete_class(uuid) from public, anon;
grant execute on function public.create_school(text, int, date, date, text),
  public.update_school_settings(uuid, text, time, int, text), public.save_option(uuid, text, text, boolean),
  public.create_classes(uuid, public.school_cycle, int, text[], uuid), public.set_class_capacity(uuid, int),
  public.delete_class(uuid) to authenticated;
