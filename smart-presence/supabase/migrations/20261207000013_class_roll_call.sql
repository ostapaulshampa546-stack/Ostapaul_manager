-- =====================================================================
-- SMART PRESENCE — Étape 5c : l'appel en classe
--
-- Remarque de Paul : le contrôle peut se faire en classe, quand tous les
-- élèves sont là, par la personne chargée de l'appel. Choix validés (2026-12-07) :
--   * chaque école choisit : « à l'entrée » (l'heure du scan décide présent /
--     retard) ou « en classe » (appel par classe) ;
--   * en classe : scanné avant la fin de l'appel = présent ; non scanné à la
--     fin de l'appel = absent ; scanné après la fin de l'appel = retard ;
--   * font l'appel : l'enseignant (SES classes seulement), l'agent de scan,
--     le secrétariat et la direction.
-- Pendant l'appel d'une classe, seuls les élèves de cette classe sont acceptés.
-- =====================================================================

alter table public.schools add column scan_mode text not null default 'entree'
  check (scan_mode in ('entree', 'classe'));

create function public.set_scan_mode(p_school uuid, p_mode text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  if not private.has_role(p_school, '{proprietaire,administrateur}') then
    raise exception 'Réservé au propriétaire et aux administrateurs';
  end if;
  if p_mode not in ('entree', 'classe') then raise exception 'Mode inconnu'; end if;
  select scan_mode into v_old from public.schools where id = p_school;
  update public.schools set scan_mode = p_mode where id = p_school;
  perform private.log(p_school, 'ecole.mode_scan', p_school::text, jsonb_build_object('avant', v_old, 'apres', p_mode));
end $$;

-- Fin de l'appel d'une classe pour un jour
create table public.roll_calls (
  class_id  uuid not null references public.classes(id) on delete cascade,
  day       date not null,
  school_id uuid not null references public.schools(id) on delete cascade,
  closed_at timestamptz not null default now(),
  closed_by uuid references auth.users(id),
  primary key (class_id, day)
);
alter table public.roll_calls enable row level security;
revoke all on public.roll_calls from anon, authenticated;
grant select on public.roll_calls to authenticated;
create policy roll_calls_read on public.roll_calls for select to authenticated
  using (private.has_role(school_id, '{proprietaire,administrateur,secretariat,agent_scan}')
         or (private.has_role(school_id, '{enseignant}') and private.teaches(class_id)));

-- Qui fait l'appel d'une classe
create function private.can_call(p_class uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(private.has_role(c.school_id, '{proprietaire,administrateur,secretariat,agent_scan}')
                  or (private.has_role(c.school_id, '{enseignant}') and private.teaches(c.id)), false)
  from public.classes c where c.id = p_class
$$;

-- Statut d'un élève non scanné (même règle partout : tableau, motif)
create function private.default_status(p_class uuid, p_day date) returns text
language sql stable security definer set search_path = '' as $$
  select case
    when p_day < (now() at time zone s.timezone)::date then 'absent'
    when s.scan_mode = 'classe' then
      case when exists (select 1 from public.roll_calls r where r.class_id = p_class and r.day = p_day)
           then 'absent' else 'pas_encore' end
    when (now() at time zone s.timezone) >= p_day + s.late_time + interval '2 hours' then 'absent'
    else 'pas_encore' end
  from public.classes c join public.schools s on s.id = c.school_id where c.id = p_class
$$;

-- ---------------------------------------------------------------------
-- Le cœur du scan, avec le mode « en classe » et la classe de l'appel
-- ---------------------------------------------------------------------
drop function private.record_scan(uuid, text, timestamptz, text, boolean);

create function private.record_scan(p_school uuid, p_token text, p_at timestamptz, p_device text, p_offline boolean,
                                    p_call_class uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_card public.cards; v_res public.scan_result; v_tz text; v_late time; v_mode text; v_day date;
  v_status public.attendance_status; v_enr record; v_att public.attendance; v_first timestamptz; v_closed timestamptz;
begin
  select timezone, late_time, scan_mode into v_tz, v_late, v_mode from public.schools where id = p_school;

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
    if v_mode = 'classe' then
      -- en classe : présent avant la fin de l'appel, retard après
      select closed_at into v_closed from public.roll_calls where class_id = v_enr.class_id and day = v_day;
      v_status := case when v_closed is not null and p_at > v_closed then 'retard' else 'present' end;
    else
      -- à l'entrée : 07:30:59 → présent ; 07:31:00 → retard
      v_status := case when date_trunc('minute', p_at at time zone v_tz)::time > v_late then 'retard' else 'present' end;
    end if;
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

-- Droit de scanner : pour toute l'école (agent, secrétariat, direction),
-- ou pour l'appel d'une classe (aussi l'enseignant de cette classe)
create function private.scan_allowed(p_school uuid, p_class uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select case when p_class is null then private.can_scan(p_school)
              else coalesce((select c.school_id = p_school from public.classes c where c.id = p_class), false)
                   and private.can_call(p_class) end
$$;

drop function public.scan_card(uuid, text, text);
create function public.scan_card(p_school uuid, p_token text, p_device text default null, p_class uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not private.scan_allowed(p_school, p_class) then
    raise exception 'Réservé à l''agent de scan, au secrétariat, à la direction et aux enseignants de la classe';
  end if;
  if p_device is not null and p_device !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'Appareil inconnu'; end if;
  if (select count(*) from public.scan_events
      where scanned_by = auth.uid() and received_at > now() - interval '1 minute') >= 120 then
    raise exception 'Trop de scans en une minute : attendez un instant';
  end if;
  return private.record_scan(p_school, coalesce(p_token, ''), now(), p_device, false, p_class);
end $$;

drop function public.sync_offline_scans(uuid, text, timestamptz, jsonb);
create function public.sync_offline_scans(p_school uuid, p_device text, p_phone_now timestamptz, p_scans jsonb,
                                          p_class uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_skew interval := now() - p_phone_now; v_item jsonb; v_id uuid; v_at timestamptz; v_res jsonb;
  v_out jsonb := '[]'::jsonb; v_prev jsonb;
begin
  if not private.scan_allowed(p_school, p_class) then
    raise exception 'Réservé à l''agent de scan, au secrétariat, à la direction et aux enseignants de la classe';
  end if;
  if p_device is null or p_device !~ '^[A-Za-z0-9_-]{8,64}$' then raise exception 'Appareil inconnu'; end if;
  if p_phone_now is null or jsonb_typeof(p_scans) <> 'array' then raise exception 'Envoi invalide'; end if;
  if jsonb_array_length(p_scans) > 200 then raise exception 'Envoi trop gros : 200 scans au plus à la fois'; end if;
  if (select count(*) from public.scan_events where scanned_by = auth.uid() and offline
      and received_at > now() - interval '1 hour') + jsonb_array_length(p_scans) > 3000 then
    raise exception 'Trop de scans envoyés en une heure : réessayez plus tard';
  end if;

  for v_item in select * from jsonb_array_elements(p_scans) loop
    begin
      v_id := (v_item ->> 'id')::uuid;
      v_at := (v_item ->> 'at')::timestamptz + v_skew;
    exception when others then
      v_out := v_out || jsonb_build_object('id', v_item ->> 'id', 'refus', 'Scan illisible');
      continue;
    end;
    select result into v_prev from private.offline_scan_receipts where device_id = p_device and client_id = v_id;
    if v_prev is not null then
      v_out := v_out || (v_prev || jsonb_build_object('id', v_id));
      continue;
    end if;
    if v_at > now() + interval '2 minutes' or v_at < now() - interval '72 hours' then
      v_res := jsonb_build_object('refus', 'Scan trop ancien (plus de 3 jours) ou heure du téléphone impossible');
    else
      begin
        v_res := private.record_scan(p_school, coalesce(v_item ->> 'token', ''), v_at, p_device, true, p_class) - 'photo_path';
      exception when raise_exception then
        v_res := jsonb_build_object('refus', sqlerrm);
      end;
    end if;
    insert into private.offline_scan_receipts (device_id, client_id, user_id, school_id, result)
    values (p_device, v_id, auth.uid(), p_school, v_res);
    v_out := v_out || (v_res || jsonb_build_object('id', v_id));
  end loop;
  return v_out;
end $$;

-- Liste pour le téléphone : toute l'école, ou une classe (appel, aussi pour l'enseignant)
drop function public.scan_roster(uuid);
create function public.scan_roster(p_school uuid, p_class uuid default null)
returns table (card_hash text, last_name text, post_name text, first_name text, matricule text,
               cycle public.school_cycle, level int, section text, option_code text, expires_at timestamptz)
language plpgsql security definer set search_path = '' as $$
begin
  if not private.scan_allowed(p_school, p_class) then
    raise exception 'Réservé à l''agent de scan, au secrétariat, à la direction et aux enseignants de la classe';
  end if;
  if (select count(*) from public.audit_log where actor_id = auth.uid() and action = 'scan.liste'
      and at > now() - interval '1 hour') >= 30 then
    raise exception 'Liste déjà téléchargée plusieurs fois : réessayez plus tard';
  end if;
  perform private.log(p_school, 'scan.liste', p_class::text, '{}'::jsonb);
  return query
  select encode(c.token_hash, 'hex'), s.last_name, s.post_name, s.first_name, e.matricule,
         k.cycle, k.level, k.section, o.code, c.expires_at
  from public.cards c
  join public.enrollments e on e.id = c.enrollment_id
  join public.students s on s.id = e.student_id and s.status = 'actif'
  join public.classes k on k.id = e.class_id
  left join public.humanities_options o on o.id = k.option_id
  join public.school_years y on y.id = e.year_id and y.status = 'active'
  where c.school_id = p_school and c.revoked_at is null and c.expires_at > now()
    and (p_class is null or e.class_id = p_class);
end $$;

-- Fin de l'appel (aujourd'hui) : les non-scannés deviennent absents, les suivants seront en retard
create function public.close_roll_call(p_class uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_tz text; v_mode text; v_day date; v_missing int;
begin
  select c.school_id, s.timezone, s.scan_mode into v_school, v_tz, v_mode
  from public.classes c join public.schools s on s.id = c.school_id where c.id = p_class;
  if v_school is null or not private.can_call(p_class) then
    raise exception 'Réservé à l''agent de scan, au secrétariat, à la direction et aux enseignants de la classe';
  end if;
  if v_mode <> 'classe' then raise exception 'L''école contrôle à l''entrée : pas d''appel en classe'; end if;
  v_day := (now() at time zone v_tz)::date;
  insert into public.roll_calls (class_id, day, school_id, closed_by) values (p_class, v_day, v_school, auth.uid())
  on conflict (class_id, day) do nothing;
  if not found then raise exception 'L''appel de cette classe est déjà terminé aujourd''hui'; end if;
  select count(*) into v_missing from public.class_day_table(p_class, v_day) t where t.status = 'absent';
  perform private.log(v_school, 'appel.fin', p_class::text, jsonb_build_object('jour', v_day, 'absents', v_missing));
  return v_missing;
end $$;

-- ---------------------------------------------------------------------
-- Tableau et motif : même règle pour les non-scannés (selon le mode)
-- ---------------------------------------------------------------------
create or replace function public.class_day_table(p_class uuid, p_day date)
returns table (n int, student_id uuid, last_name text, post_name text, first_name text, matricule text,
               scanned_at timestamptz, status text, reason text, source text)
language plpgsql stable security definer set search_path = '' as $$
declare v_school uuid; v_year uuid; v_tz text; v_default text;
begin
  select c.school_id, c.year_id, s.timezone into v_school, v_year, v_tz
  from public.classes c join public.schools s on s.id = c.school_id where c.id = p_class;
  if v_school is null or not (private.has_role(v_school, '{proprietaire,administrateur,secretariat}')
                              or (private.has_role(v_school, '{enseignant}') and private.teaches(p_class))
                              or (private.has_role(v_school, '{agent_scan}')
                                  and (select scan_mode from public.schools where id = v_school) = 'classe')) then
    raise exception 'Réservé à la direction, au secrétariat et aux enseignants de la classe';
  end if;
  v_default := private.default_status(p_class, p_day);
  return query
  select (row_number() over (order by e.rank, private.sort_key(s.last_name), private.sort_key(s.first_name)))::int,
         s.id, s.last_name, s.post_name, s.first_name, e.matricule,
         a.scanned_at, coalesce(a.status::text, v_default), a.reason, a.source
  from public.enrollments e
  join public.students s on s.id = e.student_id
  left join public.attendance a on a.enrollment_id = e.id and a.day = p_day
  where e.class_id = p_class and e.year_id = v_year
    and (e.created_at at time zone v_tz)::date <= p_day
    and (s.status = 'actif' or (s.left_at at time zone v_tz)::date > p_day)
  order by 1;
end $$;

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
      raise exception 'L''élève n''est pas encore compté absent (attendez la fin de l''appel ou l''heure de retard + 2 h)';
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

revoke execute on function public.set_scan_mode(uuid, text), public.scan_card(uuid, text, text, uuid),
  public.sync_offline_scans(uuid, text, timestamptz, jsonb, uuid), public.scan_roster(uuid, uuid),
  public.close_roll_call(uuid) from public, anon;
grant execute on function public.set_scan_mode(uuid, text), public.scan_card(uuid, text, text, uuid),
  public.sync_offline_scans(uuid, text, timestamptz, jsonb, uuid), public.scan_roster(uuid, uuid),
  public.close_roll_call(uuid) to authenticated;
