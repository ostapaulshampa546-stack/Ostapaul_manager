-- =====================================================================
-- SMART PRESENCE — Plus de « retard » (décision de Paul, 2026-12-07)
--
-- Seulement Présent / Absent, et le motif pour les absences.
--   * à l'entrée comme en classe, un élève scanné est présent (l'heure d'arrivée reste visible) ;
--   * en classe : arrivé après la fin de l'appel → présent (n'est plus absent) ;
--   * « heure de retard » devient « heure de début des cours » : un élève non scanné
--     est absent 2 h après (contrôle à l'entrée), règle inchangée.
-- =====================================================================

update public.attendance set status = 'present' where status = 'retard';
alter table public.attendance add constraint attendance_sans_retard check (status <> 'retard');

create or replace function private.record_scan(p_school uuid, p_token text, p_at timestamptz, p_device text, p_offline boolean,
                                    p_call_class uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_card public.cards; v_res public.scan_result; v_tz text; v_day date;
  v_status public.attendance_status; v_enr record; v_att public.attendance; v_first timestamptz;
begin
  select timezone into v_tz from public.schools where id = p_school;

  if p_token ~ '^[A-Za-z0-9_-]{43}$' then
    select * into v_card from public.cards where token_hash = private.hash_token(p_token);
  end if;
  if v_card.id is null or v_card.school_id <> p_school then
    insert into public.scan_events (school_id, card_id, result, scanned_by, device_id, offline, scanned_at)
    values (p_school, null, 'carte_inconnue', auth.uid(), p_device, p_offline, p_at);
    return jsonb_build_object('result', 'carte_inconnue');
  end if;

  select e.id, e.year_id, e.class_id, e.matricule, s.id as student_id, s.last_name, s.post_name, s.first_name,
         s.photo_path, c.cycle, c.level, c.section, o.code as option_code, y.status as year_status
  into v_enr
  from public.enrollments e
  join public.students s on s.id = e.student_id
  join public.classes c on c.id = e.class_id
  left join public.humanities_options o on o.id = c.option_id
  join public.school_years y on y.id = e.year_id
  where e.id = v_card.enrollment_id;

  -- appel d'une classe : seuls ses élèves (rien n'est enregistré pour un autre)
  if p_call_class is not null and v_enr.class_id <> p_call_class then
    raise exception 'Élève d''une autre classe (%) : pas pris pendant cet appel',
      private.class_code(v_enr.class_id);
  end if;

  if v_card.revoked_at is not null and v_card.revoked_at <= p_at then
    v_res := 'carte_revoquee';
  elsif v_card.expires_at <= p_at or v_enr.year_status <> 'active' then
    v_res := 'carte_expiree';
  else
    v_day := (p_at at time zone v_tz)::date;
    -- plus de « retard » (décision de Paul) : un élève scanné est présent, avec son heure d'arrivée
    v_status := 'present';
    insert into public.attendance (school_id, year_id, class_id, enrollment_id, day, scanned_at, status, source,
                                   recorded_by, device_id)
    values (p_school, v_enr.year_id, v_enr.class_id, v_enr.id, v_day, p_at, v_status,
            case when p_offline then 'hors_ligne' else 'scan' end, auth.uid(), p_device)
    on conflict (enrollment_id, day) do nothing
    returning * into v_att;
    if v_att.id is not null then
      v_res := v_status::text::public.scan_result;
      v_first := p_at;
    else
      select * into v_att from public.attendance where enrollment_id = v_enr.id and day = v_day for update;
      if v_att.status = 'absent' or (v_att.source <> 'manuel' and v_att.scanned_at > p_at) then
        update public.attendance set scanned_at = p_at, status = v_status,
               source = case when p_offline then 'hors_ligne' else 'scan' end,
               recorded_by = auth.uid(), device_id = p_device
        where id = v_att.id;
        v_res := v_status::text::public.scan_result;
        v_first := p_at;
      else
        v_res := 'deja_enregistre';
        v_first := v_att.scanned_at;
        v_status := v_att.status;
      end if;
    end if;
  end if;

  insert into public.scan_events (school_id, card_id, result, scanned_by, device_id, offline, scanned_at)
  values (p_school, v_card.id, v_res, auth.uid(), p_device, p_offline, p_at);

  return jsonb_build_object(
    'result', v_res,
    'student_id', v_enr.student_id,
    'last_name', v_enr.last_name, 'post_name', v_enr.post_name, 'first_name', v_enr.first_name,
    'matricule', v_enr.matricule,
    'cycle', v_enr.cycle, 'level', v_enr.level, 'section', v_enr.section, 'option_code', v_enr.option_code,
    'photo_path', v_enr.photo_path,
    'status', v_status,
    'first_at', v_first,
    'revoked_reason', case when v_res = 'carte_revoquee' then v_card.revoked_reason end);
end $$;
revoke execute on function private.record_scan(uuid, text, timestamptz, text, boolean, uuid) from public, anon, authenticated;

create or replace function public.set_attendance(p_class uuid, p_student uuid, p_day date, p_status text,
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
  if p_status not in ('present', 'absent', 'automatique') then raise exception 'Statut inconnu'; end if;
  if length(coalesce(v_reason, '')) > 200 then raise exception 'Motif : 200 caractères au plus'; end if;
  if p_status = 'present' and p_time is null then raise exception 'Indiquez l''heure d''arrivée'; end if;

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

-- Motif : seulement pour une absence (aussi l'enseignant de la classe)
create or replace function public.set_attendance_reason(p_class uuid, p_student uuid, p_day date, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare t record; v_old public.attendance; v_reason text := nullif(trim(coalesce(p_reason, '')), '');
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
    if private.default_status(p_class, p_day) <> 'absent' then
      raise exception 'L''élève n''est pas encore compté absent (attendez la fin de l''appel, ou 2 h après le début des cours)';
    end if;
    insert into public.attendance (school_id, year_id, class_id, enrollment_id, day, status, reason, source, recorded_by)
    values (t.school_id, t.year_id, p_class, t.enrollment_id, p_day, 'absent', v_reason, 'manuel', auth.uid());
  else
    if v_old.status <> 'absent' then raise exception 'L''élève est présent : pas de motif à écrire'; end if;
    update public.attendance set reason = v_reason where id = v_old.id;
  end if;
  perform private.log(t.school_id, 'presence.motif', p_student::text,
                      jsonb_build_object('jour', p_day, 'avant', v_old.reason, 'apres', v_reason));
end $$;

-- Compteur du scan : « retard » reste à 0 (colonne gardée pour les téléphones déjà ouverts)
create or replace function public.scan_today(p_school uuid)
returns table (present int, retard int, total int)
language plpgsql stable security definer set search_path = '' as $$
declare v_tz text;
begin
  if not private.can_scan(p_school) then
    raise exception 'Réservé à l''agent de scan, au secrétariat et à la direction';
  end if;
  select timezone into v_tz from public.schools where id = p_school;
  return query
  select count(*) filter (where a.status = 'present')::int, 0,
         (select count(*)::int from public.enrollments e join public.students s on s.id = e.student_id
          join public.school_years y on y.id = e.year_id and y.status = 'active'
          where e.school_id = p_school and s.status = 'actif')
  from public.attendance a
  join public.school_years y on y.id = a.year_id and y.status = 'active'
  where a.school_id = p_school and a.day = (now() at time zone v_tz)::date;
end $$;
