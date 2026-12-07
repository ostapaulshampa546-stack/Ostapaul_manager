-- =====================================================================
-- SMART PRESENCE — Étape 5a : le scan des cartes à l'entrée
--
-- Choix validés par Paul (2026-12-07) :
--   * scannent : agent de scan, secrétariat, administrateurs, propriétaire
--     (pas les enseignants) ;
--   * retard à partir de l'heure de retard + 1 minute (07:30 → retard dès 07:31) ;
--   * hors connexion : nom et classe affichés, « À confirmer » (étape 5b).
--
-- Six résultats : présent, retard, déjà enregistré, carte expirée,
-- carte inconnue, carte révoquée. Chaque tentative est notée dans scan_events.
-- Le premier passage du jour compte ; les suivants donnent « déjà enregistré ».
-- =====================================================================

create function private.can_scan(p_school uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(private.my_role(p_school) in ('proprietaire', 'administrateur', 'secretariat', 'agent_scan'), false)
$$;

-- Cœur commun au scan en ligne et à l'envoi des scans hors connexion.
-- p_at : heure du scan (déjà vérifiée par l'appelant).
create function private.record_scan(p_school uuid, p_token text, p_at timestamptz, p_device text, p_offline boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_card public.cards; v_res public.scan_result; v_tz text; v_late time; v_day date; v_status public.attendance_status;
  v_enr record; v_att public.attendance; v_first timestamptz;
begin
  select timezone, late_time into v_tz, v_late from public.schools where id = p_school;

  if p_token ~ '^[A-Za-z0-9_-]{43}$' then
    select * into v_card from public.cards where token_hash = private.hash_token(p_token);
  end if;
  -- carte d'une autre école : traitée comme inconnue (on ne dit rien de plus)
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

  if v_card.revoked_at is not null and v_card.revoked_at <= p_at then
    v_res := 'carte_revoquee';
  elsif v_card.expires_at <= p_at or v_enr.year_status <> 'active' then
    v_res := 'carte_expiree';
  else
    v_day := (p_at at time zone v_tz)::date;
    -- 07:30:59 → présent ; 07:31:00 → retard
    v_status := case when date_trunc('minute', p_at at time zone v_tz)::time > v_late then 'retard' else 'present' end;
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
        -- marqué absent puis arrivé, ou scan hors connexion plus ancien : le premier passage compte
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

-- Scan en ligne : l'heure est celle du serveur
create function public.scan_card(p_school uuid, p_token text, p_device text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not private.can_scan(p_school) then
    raise exception 'Réservé à l''agent de scan, au secrétariat et à la direction';
  end if;
  if p_device is not null and p_device !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'Appareil inconnu'; end if;
  -- 120 scans par minute et par personne au plus (2 par seconde)
  if (select count(*) from public.scan_events
      where scanned_by = auth.uid() and received_at > now() - interval '1 minute') >= 120 then
    raise exception 'Trop de scans en une minute : attendez un instant';
  end if;
  return private.record_scan(p_school, coalesce(p_token, ''), now(), p_device, false);
end $$;

-- Compteur du jour pour l'écran de scan
create function public.scan_today(p_school uuid)
returns table (present int, retard int, total int)
language plpgsql stable security definer set search_path = '' as $$
declare v_tz text;
begin
  if not private.can_scan(p_school) then
    raise exception 'Réservé à l''agent de scan, au secrétariat et à la direction';
  end if;
  select timezone into v_tz from public.schools where id = p_school;
  return query
  select count(*) filter (where a.status = 'present')::int, count(*) filter (where a.status = 'retard')::int,
         (select count(*)::int from public.enrollments e join public.students s on s.id = e.student_id
          join public.school_years y on y.id = e.year_id and y.status = 'active'
          where e.school_id = p_school and s.status = 'actif')
  from public.attendance a
  join public.school_years y on y.id = a.year_id and y.status = 'active'
  where a.school_id = p_school and a.day = (now() at time zone v_tz)::date;
end $$;

revoke execute on function public.scan_card(uuid, text, text), public.scan_today(uuid) from public, anon;
grant execute on function public.scan_card(uuid, text, text), public.scan_today(uuid) to authenticated;

-- Le cœur accepte n'importe quelle heure : seules les fonctions ci-dessus l'appellent
revoke execute on function private.record_scan(uuid, text, timestamptz, text, boolean) from public, anon, authenticated;
