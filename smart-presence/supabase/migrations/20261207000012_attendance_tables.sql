-- =====================================================================
-- SMART PRESENCE — Étape 6a : tableau de présence d'une classe pour un jour
--
-- Choix validés par Paul (2026-12-07) :
--   * corrigent tout : secrétariat, administrateurs, propriétaire ;
--     l'enseignant de la classe écrit seulement le motif d'une absence ou d'un retard ;
--   * élève non scanné : « Pas encore arrivé » jusqu'à l'heure de retard + 2 h,
--     puis « Absent » (jours passés : « Absent ») ;
--   * jours passés : corrections pendant 7 jours, ensuite propriétaire et administrateurs seuls.
-- Chaque correction est inscrite au journal (avant / après).
-- =====================================================================

-- Le tableau : un élève par ligne, statut calculé pour ceux qui n'ont pas été scannés
create function public.class_day_table(p_class uuid, p_day date)
returns table (n int, student_id uuid, last_name text, post_name text, first_name text, matricule text,
               scanned_at timestamptz, status text, reason text, source text)
language plpgsql stable security definer set search_path = '' as $$
declare v_school uuid; v_year uuid; v_tz text; v_late time; v_today date; v_default text;
begin
  select c.school_id, c.year_id, s.timezone, s.late_time into v_school, v_year, v_tz, v_late
  from public.classes c join public.schools s on s.id = c.school_id where c.id = p_class;
  if v_school is null or not (private.has_role(v_school, '{proprietaire,administrateur,secretariat}')
                              or (private.has_role(v_school, '{enseignant}') and private.teaches(p_class))) then
    raise exception 'Réservé à la direction, au secrétariat et aux enseignants de la classe';
  end if;
  v_today := (now() at time zone v_tz)::date;
  v_default := case
    when p_day < v_today then 'absent'
    when p_day = v_today and (now() at time zone v_tz) >= p_day + v_late + interval '2 hours' then 'absent'
    else 'pas_encore' end;

  return query
  select (row_number() over (order by e.rank, private.sort_key(s.last_name), private.sort_key(s.first_name)))::int,
         s.id, s.last_name, s.post_name, s.first_name, e.matricule,
         a.scanned_at, coalesce(a.status::text, v_default), a.reason, a.source
  from public.enrollments e
  join public.students s on s.id = e.student_id
  left join public.attendance a on a.enrollment_id = e.id and a.day = p_day
  where e.class_id = p_class and e.year_id = v_year
    and (e.created_at at time zone v_tz)::date <= p_day                          -- déjà inscrit ce jour-là
    and (s.status = 'actif' or (s.left_at at time zone v_tz)::date > p_day)      -- pas encore parti
  order by 1;
end $$;

-- Délai de correction : 7 jours pour le secrétariat et les enseignants, sans limite pour la direction
create function private.can_correct_day(p_school uuid, p_day date) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_day <= (now() at time zone s.timezone)::date
     and (private.has_role(p_school, '{proprietaire,administrateur}')
          or p_day >= (now() at time zone s.timezone)::date - 7)
  from public.schools s where s.id = p_school
$$;

create function private.attendance_target(p_class uuid, p_student uuid, out school_id uuid, out year_id uuid,
                                          out enrollment_id uuid, out tz text)
language sql stable security definer set search_path = '' as $$
  select e.school_id, e.year_id, e.id, s.timezone
  from public.enrollments e
  join public.school_years y on y.id = e.year_id and y.status = 'active'
  join public.schools s on s.id = e.school_id
  where e.class_id = p_class and e.student_id = p_student
$$;

-- Secrétariat et direction : présent (carte oubliée), retard, absent, ou retour au calcul automatique
create function public.set_attendance(p_class uuid, p_student uuid, p_day date, p_status text,
                                      p_time time default null, p_reason text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare t record; v_old public.attendance; v_at timestamptz; v_reason text := nullif(trim(coalesce(p_reason, '')), '');
begin
  select * into t from private.attendance_target(p_class, p_student);
  if t.enrollment_id is null or not private.has_role(t.school_id, '{proprietaire,administrateur,secretariat}') then
    raise exception 'Réservé à la direction et au secrétariat';
  end if;
  if not private.can_correct_day(t.school_id, p_day) then
    raise exception 'Jour trop ancien (plus de 7 jours) ou dans le futur : seuls le propriétaire et les administrateurs corrigent';
  end if;
  if p_status not in ('present', 'retard', 'absent', 'automatique') then raise exception 'Statut inconnu'; end if;
  if length(coalesce(v_reason, '')) > 200 then raise exception 'Motif : 200 caractères au plus'; end if;
  if p_status in ('present', 'retard') and p_time is null then raise exception 'Indiquez l''heure d''arrivée'; end if;

  select * into v_old from public.attendance where enrollment_id = t.enrollment_id and day = p_day for update;
  if p_status = 'automatique' then
    delete from public.attendance where id = v_old.id;
  else
    v_at := case when p_status = 'absent' then null else (p_day + p_time) at time zone t.tz end;
    insert into public.attendance (school_id, year_id, class_id, enrollment_id, day, scanned_at, status, reason, source, recorded_by)
    values (t.school_id, t.year_id, p_class, t.enrollment_id, p_day, v_at, p_status::public.attendance_status,
            v_reason, 'manuel', auth.uid())
    on conflict (enrollment_id, day) do update
      set scanned_at = excluded.scanned_at, status = excluded.status, reason = excluded.reason,
          source = 'manuel', recorded_by = auth.uid(), device_id = null;
  end if;
  perform private.log(t.school_id, 'presence.correction', p_student::text, jsonb_build_object(
    'jour', p_day,
    'avant', case when v_old.id is null then null else jsonb_build_object('statut', v_old.status, 'heure', v_old.scanned_at,
             'motif', v_old.reason, 'source', v_old.source) end,
    'apres', jsonb_build_object('statut', p_status, 'heure', v_at, 'motif', v_reason)));
end $$;

-- Motif d'une absence ou d'un retard (aussi l'enseignant de la classe)
create function public.set_attendance_reason(p_class uuid, p_student uuid, p_day date, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare t record; v_old public.attendance; v_reason text := nullif(trim(coalesce(p_reason, '')), '');
        v_tz text; v_late time;
begin
  select * into t from private.attendance_target(p_class, p_student);
  if t.enrollment_id is null or not (private.has_role(t.school_id, '{proprietaire,administrateur,secretariat}')
                                     or (private.has_role(t.school_id, '{enseignant}') and private.teaches(p_class))) then
    raise exception 'Réservé à la direction, au secrétariat et aux enseignants de la classe';
  end if;
  if not private.can_correct_day(t.school_id, p_day) then
    raise exception 'Jour trop ancien (plus de 7 jours) ou dans le futur : seuls le propriétaire et les administrateurs corrigent';
  end if;
  if length(coalesce(v_reason, '')) > 200 then raise exception 'Motif : 200 caractères au plus'; end if;

  select * into v_old from public.attendance where enrollment_id = t.enrollment_id and day = p_day for update;
  if v_old.id is null then
    -- pas scanné : le motif n'a de sens que si l'élève est absent
    select timezone, late_time into v_tz, v_late from public.schools where id = t.school_id;
    if (now() at time zone v_tz) < p_day + v_late + interval '2 hours' then
      raise exception 'L''élève n''est pas encore compté absent : attendez %', to_char(v_late + interval '2 hours', 'HH24:MI');
    end if;
    insert into public.attendance (school_id, year_id, class_id, enrollment_id, day, status, reason, source, recorded_by)
    values (t.school_id, t.year_id, p_class, t.enrollment_id, p_day, 'absent', v_reason, 'manuel', auth.uid());
  else
    if v_old.status = 'present' then raise exception 'L''élève est présent : pas de motif à écrire'; end if;
    update public.attendance set reason = v_reason where id = v_old.id;
  end if;
  perform private.log(t.school_id, 'presence.motif', p_student::text,
                      jsonb_build_object('jour', p_day, 'avant', v_old.reason, 'apres', v_reason));
end $$;

revoke execute on function public.class_day_table(uuid, date), public.set_attendance(uuid, uuid, date, text, time, text),
  public.set_attendance_reason(uuid, uuid, date, text) from public, anon;
grant execute on function public.class_day_table(uuid, date), public.set_attendance(uuid, uuid, date, text, time, text),
  public.set_attendance_reason(uuid, uuid, date, text) to authenticated;
