-- =====================================================================
-- SMART PRESENCE — Étape 4c : les élèves et leurs photos
--
-- Inscription, correction des noms, changement de classe, départ.
-- Matricules : recalcul alphabétique puis gel (propriétaire).
-- Photos : seulement après l'accord écrit des parents (nom de la personne
-- enregistré). Fichiers dans un espace PRIVÉ : aucun lien public, le serveur
-- les remet un par un, après avoir vérifié les droits.
--
-- Qui peut gérer les élèves : propriétaire, administrateurs, secrétariat.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Accord pour la photo : qui l'a donné, qui l'a enregistré
-- ---------------------------------------------------------------------
alter table public.students
  add column photo_consent_by text check (photo_consent_by is null or length(trim(photo_consent_by)) between 2 and 120),
  add column photo_consent_recorded_by uuid references auth.users(id),
  add column left_at timestamptz,
  add constraint students_consent_complete check ((photo_consent_at is null) = (photo_consent_by is null));

create index on public.students (school_id, status);
create index on public.enrollments (class_id);

-- Espace de stockage privé des photos (seulement sur Supabase, pas dans les essais locaux)
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('photos-eleves', 'photos-eleves', false, 512000, array['image/jpeg'])
    on conflict (id) do update set public = false, file_size_limit = 512000, allowed_mime_types = array['image/jpeg'];
  end if;
end $$;

create function private.can_manage_students(p_school uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.has_role(p_school, '{proprietaire,administrateur,secretariat}')
$$;

-- Nom propre : espaces nettoyés, MAJUSCULES pour nom et postnom (usage scolaire en RDC)
create function private.clean_name(p text, p_upper boolean) returns text
language sql immutable set search_path = '' as $$
  select nullif(case when p_upper then upper(regexp_replace(trim(coalesce(p, '')), '\s+', ' ', 'g'))
                     else initcap(regexp_replace(trim(coalesce(p, '')), '\s+', ' ', 'g')) end, '')
$$;

-- ---------------------------------------------------------------------
-- 2. Inscription d'un élève dans une classe de l'année active
-- ---------------------------------------------------------------------
create function public.add_student(p_class uuid, p_last_name text, p_post_name text, p_first_name text,
                                   p_confirm_homonym boolean default false)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_year uuid; v_student uuid; v_last text; v_post text; v_first text; v_twin text;
begin
  select c.school_id, c.year_id into v_school, v_year
  from public.classes c join public.school_years y on y.id = c.year_id
  where c.id = p_class and y.status = 'active';
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  v_last := private.clean_name(p_last_name, true);
  v_post := private.clean_name(p_post_name, true);
  v_first := private.clean_name(p_first_name, false);
  if v_last is null then raise exception 'Le nom de l''élève est obligatoire'; end if;

  -- Homonyme dans l'école : on demande confirmation (évite les doublons par erreur)
  select private.class_code(e.class_id) into v_twin
  from public.students s join public.enrollments e on e.student_id = s.id and e.year_id = v_year
  where s.school_id = v_school and s.status = 'actif'
    and private.sort_key(s.last_name) = private.sort_key(v_last)
    and private.sort_key(s.post_name) = private.sort_key(v_post)
    and private.sort_key(s.first_name) = private.sort_key(v_first)
  limit 1;
  if v_twin is not null and not p_confirm_homonym then
    raise exception 'Un élève du même nom est déjà inscrit (classe %). Si c''est une autre personne, cochez « C''est un autre élève ».', v_twin;
  end if;

  insert into public.students (school_id, last_name, post_name, first_name)
  values (v_school, v_last, v_post, v_first) returning id into v_student;
  insert into public.enrollments (school_id, year_id, class_id, student_id, rank, matricule)
  values (v_school, v_year, p_class, v_student, 1, 'provisoire');   -- rang et matricule calculés par la base
  perform private.log(v_school, 'eleve.inscription', v_student::text,
    jsonb_build_object('classe', private.class_code(p_class), 'nom', concat_ws(' ', v_last, v_post, v_first)));
  return v_student;
end $$;

-- Correction des noms (le matricule ne change pas ; l'ordre est refait au recalcul)
create function public.update_student_names(p_student uuid, p_last_name text, p_post_name text, p_first_name text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_old text; v_last text := private.clean_name(p_last_name, true);
begin
  select school_id, concat_ws(' ', last_name, post_name, first_name) into v_school, v_old
  from public.students where id = p_student;
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  if v_last is null then raise exception 'Le nom de l''élève est obligatoire'; end if;
  update public.students set last_name = v_last, post_name = private.clean_name(p_post_name, true),
         first_name = private.clean_name(p_first_name, false)
  where id = p_student;
  perform private.log(v_school, 'eleve.correction', p_student::text, jsonb_build_object('avant', v_old,
    'apres', concat_ws(' ', v_last, private.clean_name(p_post_name, true), private.clean_name(p_first_name, false))));
end $$;

-- Changement de classe (après le gel, l'élève garde son matricule)
create function public.move_student(p_student uuid, p_class uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_enrollment uuid;
begin
  select e.school_id, e.id into v_school, v_enrollment
  from public.enrollments e join public.school_years y on y.id = e.year_id and y.status = 'active'
  where e.student_id = p_student;
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  if (select status from public.students where id = p_student) <> 'actif' then
    raise exception 'Cet élève a quitté l''école';
  end if;
  perform private.change_class(v_enrollment, p_class);
end $$;

-- Départ de l'école (ou retour) : ses cartes valides sont révoquées au départ
create function public.set_student_left(p_student uuid, p_left boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; r record;
begin
  select school_id into v_school from public.students where id = p_student;
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  update public.students set status = case when p_left then 'parti' else 'actif' end,
         left_at = case when p_left then now() end
  where id = p_student;
  if p_left then
    for r in select c.id from public.cards c join public.enrollments e on e.id = c.enrollment_id
             where e.student_id = p_student and c.revoked_at is null loop
      perform private.revoke_card(r.id, 'depart');
    end loop;
  end if;
  perform private.log(v_school, case when p_left then 'eleve.depart' else 'eleve.retour' end, p_student::text);
end $$;

-- Suppression (erreur de saisie seulement) : avant le gel, sans présence ni carte.
-- Renvoie le chemin de la photo, que le serveur efface ensuite.
create function public.delete_student(p_student uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_photo text; v_name text;
begin
  select school_id, photo_path, concat_ws(' ', last_name, post_name, first_name)
    into v_school, v_photo, v_name from public.students where id = p_student;
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  if exists (select 1 from public.attendance a join public.enrollments e on e.id = a.enrollment_id where e.student_id = p_student)
     or exists (select 1 from public.cards c join public.enrollments e on e.id = c.enrollment_id where e.student_id = p_student) then
    raise exception 'Cet élève a déjà une carte ou des présences : utilisez « A quitté l''école »';
  end if;
  delete from public.students where id = p_student;   -- refusé par la base si les matricules sont figés
  perform private.log(v_school, 'eleve.suppression', p_student::text, jsonb_build_object('nom', v_name));
  return v_photo;
end $$;

-- ---------------------------------------------------------------------
-- 3. Matricules : recalcul alphabétique (avant le gel), puis gel par le propriétaire
-- ---------------------------------------------------------------------
create function public.recalculate_school_matricules(p_school uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare v_year uuid;
begin
  if not private.has_role(p_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs';
  end if;
  select id into v_year from public.school_years where school_id = p_school and status = 'active';
  return private.recalculate_matricules(v_year);
end $$;

create function public.freeze_school_matricules(p_school uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare v_year uuid;
begin
  if not private.has_role(p_school, '{proprietaire}') then
    raise exception 'Réservé au propriétaire';
  end if;
  select id into v_year from public.school_years where school_id = p_school and status = 'active';
  perform private.recalculate_matricules(v_year);     -- dernier classement alphabétique
  perform private.freeze_matricules(v_year);
end $$;

-- ---------------------------------------------------------------------
-- 4. Photos
-- ---------------------------------------------------------------------
create function public.record_photo_consent(p_student uuid, p_given_by text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_by text := regexp_replace(trim(coalesce(p_given_by, '')), '\s+', ' ', 'g');
begin
  select school_id into v_school from public.students where id = p_student;
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  if length(v_by) not between 2 and 120 then
    raise exception 'Écrivez le nom du parent ou du tuteur qui a signé l''accord';
  end if;
  update public.students set photo_consent_at = now(), photo_consent_by = v_by, photo_consent_recorded_by = auth.uid()
  where id = p_student;
  perform private.log(v_school, 'photo.accord', p_student::text, jsonb_build_object('donne_par', v_by));
end $$;

-- Retrait de l'accord : la photo est retirée. Renvoie le chemin du fichier à effacer.
create function public.withdraw_photo_consent(p_student uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_photo text;
begin
  select school_id, photo_path into v_school, v_photo from public.students where id = p_student;
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  update public.students set photo_path = null, photo_consent_at = null, photo_consent_by = null,
         photo_consent_recorded_by = null where id = p_student;
  perform private.log(v_school, 'photo.retrait_accord', p_student::text);
  return v_photo;
end $$;

create table private.photo_uploads (
  id           uuid primary key default gen_random_uuid(),
  student_id   uuid not null references public.students(id) on delete cascade,
  path         text not null unique,
  requested_by uuid not null references auth.users(id) on delete cascade,
  created_at   timestamptz not null default now(),
  done_at      timestamptz
);

-- Autorisation d'envoyer une photo : exige l'accord. Le chemin est choisi par la base.
create function public.authorize_photo_upload(p_student uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_consent timestamptz; v_id uuid; v_path text;
begin
  select school_id, photo_consent_at into v_school, v_consent from public.students where id = p_student;
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  if v_consent is null then raise exception 'Enregistrez d''abord l''accord des parents pour la photo'; end if;
  if (select count(*) from private.photo_uploads
      where requested_by = auth.uid() and created_at > now() - interval '1 hour') >= 300 then
    raise exception 'Trop de photos envoyées en une heure : réessayez plus tard';
  end if;
  v_path := v_school || '/' || p_student || '/' || gen_random_uuid() || '.jpg';
  insert into private.photo_uploads (student_id, path, requested_by) values (p_student, v_path, auth.uid())
  returning id into v_id;
  return jsonb_build_object('upload', v_id, 'path', v_path);
end $$;

-- Le serveur a déposé le fichier : la photo devient celle de l'élève. Renvoie l'ancien chemin (à effacer).
create function private.complete_photo_upload(p_upload uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare u private.photo_uploads; v_old text; v_school uuid;
begin
  select * into u from private.photo_uploads
  where id = p_upload and done_at is null and created_at > now() - interval '10 minutes' for update;
  if not found then raise exception 'Envoi de photo inconnu ou expiré'; end if;
  select photo_path, school_id into v_old, v_school from public.students where id = u.student_id for update;
  update public.students set photo_path = u.path where id = u.student_id and photo_consent_at is not null;
  if not found then raise exception 'Accord pour la photo retiré entre-temps'; end if;
  update private.photo_uploads set done_at = now() where id = p_upload;
  insert into public.audit_log (school_id, actor_id, action, target)
  values (v_school, u.requested_by, 'photo.enregistrement', u.student_id::text);
  return v_old;
end $$;

-- ---------------------------------------------------------------------
-- 5. Liste des élèves (lecture selon les droits de la personne)
-- ---------------------------------------------------------------------
create view public.student_overview with (security_invoker = true) as
select s.id as student_id, s.school_id, e.id as enrollment_id, e.year_id, e.class_id,
       s.last_name, s.post_name, s.first_name, e.rank, e.matricule, s.status,
       (s.photo_path is not null) as has_photo, s.photo_consent_at, s.photo_consent_by, s.created_at
from public.students s
join public.enrollments e on e.student_id = s.id
join public.school_years y on y.id = e.year_id and y.status = 'active';
revoke all on public.student_overview from anon, authenticated;
grant select on public.student_overview to authenticated;

-- ---------------------------------------------------------------------
-- 6. Relais serveur et droits
-- ---------------------------------------------------------------------
create function public.sp_srv_complete_photo_upload(p_upload uuid) returns text
language sql security definer set search_path = '' as $$ select private.complete_photo_upload(p_upload) $$;

revoke execute on function private.can_manage_students(uuid), private.clean_name(text, boolean),
  private.complete_photo_upload(uuid) from public, anon, authenticated;

revoke execute on function public.add_student(uuid, text, text, text, boolean),
  public.update_student_names(uuid, text, text, text), public.move_student(uuid, uuid),
  public.set_student_left(uuid, boolean), public.delete_student(uuid),
  public.recalculate_school_matricules(uuid), public.freeze_school_matricules(uuid),
  public.record_photo_consent(uuid, text), public.withdraw_photo_consent(uuid),
  public.authorize_photo_upload(uuid) from public, anon;
grant execute on function public.add_student(uuid, text, text, text, boolean),
  public.update_student_names(uuid, text, text, text), public.move_student(uuid, uuid),
  public.set_student_left(uuid, boolean), public.delete_student(uuid),
  public.recalculate_school_matricules(uuid), public.freeze_school_matricules(uuid),
  public.record_photo_consent(uuid, text), public.withdraw_photo_consent(uuid),
  public.authorize_photo_upload(uuid) to authenticated;

revoke execute on function public.sp_srv_complete_photo_upload(uuid) from public, anon, authenticated;
grant execute on function public.sp_srv_complete_photo_upload(uuid) to service_role;
