-- =====================================================================
-- SMART PRESENCE — Étape 5c (suite) : les classes où je peux faire l'appel
--
-- L'agent de scan ne lit pas la liste des classes (règle d'accès) : cette
-- fonction donne à chacun les classes qu'il peut appeler aujourd'hui
-- (l'enseignant : ses classes), avec l'avancement de l'appel.
-- =====================================================================

create function public.roll_call_classes(p_school uuid)
returns table (class_id uuid, cycle public.school_cycle, level int, section text, option_code text,
               students int, scanned int, closed_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare v_tz text; v_mode text; v_day date;
begin
  select timezone, scan_mode into v_tz, v_mode from public.schools where id = p_school;
  if v_tz is null or private.my_role(p_school) is null then raise exception 'École inconnue'; end if;
  if v_mode <> 'classe' then return; end if;
  v_day := (now() at time zone v_tz)::date;
  return query
  select c.id, c.cycle, c.level, c.section, o.code,
         (select count(*)::int from public.enrollments e join public.students s on s.id = e.student_id
          where e.class_id = c.id and e.year_id = c.year_id and s.status = 'actif'),
         (select count(*)::int from public.attendance a
          where a.class_id = c.id and a.day = v_day and a.status in ('present', 'retard')),
         r.closed_at
  from public.classes c
  join public.school_years y on y.id = c.year_id and y.status = 'active'
  left join public.humanities_options o on o.id = c.option_id
  left join public.roll_calls r on r.class_id = c.id and r.day = v_day
  where c.school_id = p_school and private.can_call(c.id)
  order by c.cycle, c.level, o.code nulls first, c.section;
end $$;

revoke execute on function public.roll_call_classes(uuid) from public, anon;
grant execute on function public.roll_call_classes(uuid) to authenticated;
