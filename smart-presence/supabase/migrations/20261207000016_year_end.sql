-- =====================================================================
-- SMART PRESENCE — Étape 7a : fin d'année
--
-- Cahier des charges : 1. archiver les présences (lecture seule) ; 2. faire expirer
-- toutes les cartes ; 3. créer la nouvelle année et faire passer les élèves ;
-- 4. recalculer puis figer les matricules. Réservé au propriétaire, mot de passe
-- et double authentification.
-- Choix de Paul (2026-12-07) :
--   * le secrétariat et la direction indiquent pour chaque élève : passe (par défaut),
--     redouble ou quitte l'école ;
--   * clôture possible à partir de la date de fin d'année (2 juillet) ;
--   * 8e EB → 1re humanités : l'élève passe, puis l'école le place dans une option
--     (liste « à placer ») après les inscriptions ;
--   * enseignants : l'école décide à la clôture s'ils gardent la classe du même nom.
-- =====================================================================

-- Fin des humanités : l'élève a terminé ses études dans l'école
alter table public.students drop constraint students_status_check;
alter table public.students add constraint students_status_check check (status in ('actif', 'parti', 'termine'));

-- Choix de fin d'année (pas de ligne = « passe »)
create table public.year_end_decisions (
  enrollment_id uuid primary key references public.enrollments(id) on delete cascade,
  school_id     uuid not null references public.schools(id) on delete cascade,
  decision      text not null check (decision in ('redouble', 'quitte')),
  decided_by    uuid references auth.users(id),
  decided_at    timestamptz not null default now()
);
alter table public.year_end_decisions enable row level security;
revoke all on public.year_end_decisions from anon, authenticated;

-- Élèves de 8e EB passés en 1re humanités, à placer dans une option
create table public.pending_placements (
  id           uuid primary key default gen_random_uuid(),
  school_id    uuid not null references public.schools(id) on delete cascade,
  year_id      uuid not null references public.school_years(id) on delete cascade,   -- nouvelle année
  student_id   uuid not null references public.students(id) on delete cascade,
  from_class   text not null,          -- ex. 8EA (année passée)
  created_at   timestamptz not null default now(),
  placed_at    timestamptz,
  unique (year_id, student_id)
);
alter table public.pending_placements enable row level security;
revoke all on public.pending_placements from anon, authenticated;

-- Classe suivante : 'P',6 → 'E',7 ; 'E',8 → à placer en humanités ; 'H',4 → fin des études
create function private.next_level(p_cycle public.school_cycle, p_level int, out cycle public.school_cycle, out level int, out outcome text)
language sql immutable set search_path = '' as $$
  select case when p_cycle = 'P' and p_level = 6 then 'E'::public.school_cycle
              when p_cycle in ('E', 'H') and p_level in (8, 4) then null
              else p_cycle end,
         case when p_cycle = 'P' and p_level = 6 then 7
              when p_cycle = 'E' and p_level = 8 then 1
              when p_cycle = 'H' and p_level = 4 then null
              else p_level + 1 end,
         case when p_cycle = 'E' and p_level = 8 then 'a_placer'
              when p_cycle = 'H' and p_level = 4 then 'termine'
              else 'classe' end
$$;

-- Clôture : mot de passe ET code de double authentification saisis il y a moins de 10 minutes
create function private.recent_strong_auth() returns boolean
language sql stable set search_path = '' as $$
  select coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2'
     and exists (select 1 from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) a
                 where a ->> 'method' = 'password' and to_timestamp((a ->> 'timestamp')::bigint) > now() - interval '10 minutes')
     and exists (select 1 from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) a
                 where a ->> 'method' = 'totp' and to_timestamp((a ->> 'timestamp')::bigint) > now() - interval '10 minutes')
$$;

-- ---------------------------------------------------------------------
-- Préparation (secrétariat, administrateurs, propriétaire)
-- ---------------------------------------------------------------------
create function public.set_year_end_decision(p_class uuid, p_student uuid, p_decision text) returns void
language plpgsql security definer set search_path = '' as $$
declare t record; v_old text;
begin
  select * into t from private.attendance_target(p_class, p_student);   -- année active seulement
  if t.enrollment_id is null or not private.has_role(t.school_id, '{proprietaire,administrateur,secretariat}') then
    raise exception 'Réservé à la direction et au secrétariat';
  end if;
  if p_decision not in ('passe', 'redouble', 'quitte') then raise exception 'Choix inconnu'; end if;
  select decision into v_old from public.year_end_decisions where enrollment_id = t.enrollment_id;
  if p_decision = 'passe' then
    delete from public.year_end_decisions where enrollment_id = t.enrollment_id;
  else
    insert into public.year_end_decisions (enrollment_id, school_id, decision, decided_by)
    values (t.enrollment_id, t.school_id, p_decision, auth.uid())
    on conflict (enrollment_id) do update set decision = excluded.decision, decided_by = auth.uid(), decided_at = now();
  end if;
  perform private.log(t.school_id, 'fin_annee.choix', p_student::text,
                      jsonb_build_object('avant', coalesce(v_old, 'passe'), 'apres', p_decision));
end $$;

-- Une classe : chaque élève, son choix et sa classe l'an prochain
create function public.year_end_class(p_class uuid)
returns table (student_id uuid, last_name text, post_name text, first_name text, matricule text,
               decision text, next_class text)
language plpgsql stable security definer set search_path = '' as $$
declare v_school uuid; c record; nx record;
begin
  select k.*, o.code as option_code into c from public.classes k
  join public.school_years y on y.id = k.year_id and y.status = 'active'
  left join public.humanities_options o on o.id = k.option_id where k.id = p_class;
  v_school := c.school_id;
  if v_school is null or not private.has_role(v_school, '{proprietaire,administrateur,secretariat}') then
    raise exception 'Réservé à la direction et au secrétariat';
  end if;
  select * into nx from private.next_level(c.cycle, c.level);
  return query
  select s.id, s.last_name, s.post_name, s.first_name, e.matricule, coalesce(d.decision, 'passe'),
         case coalesce(d.decision, 'passe')
           when 'quitte' then 'Quitte l''école'
           when 'redouble' then private.class_code(p_class)
           else case nx.outcome
                  when 'a_placer' then '1re humanités (à placer)'
                  when 'termine' then 'Fin des humanités'
                  else case when nx.cycle = 'H' then nx.level || 'H-' || c.option_code || '-' || c.section
                            else nx.level || nx.cycle::text || c.section end
                end
         end
  from public.enrollments e
  join public.students s on s.id = e.student_id and s.status = 'actif'
  left join public.year_end_decisions d on d.enrollment_id = e.id
  where e.class_id = p_class
  order by private.sort_key(s.last_name), private.sort_key(s.post_name), private.sort_key(s.first_name);
end $$;

-- Vue d'ensemble : élèves par classe de l'an prochain (et effectif maximum), date possible
create function public.year_end_overview(p_school uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_year public.school_years; v_tz text; v_max int; v_out jsonb;
begin
  if not private.has_role(p_school, '{proprietaire,administrateur,secretariat}') then
    raise exception 'Réservé à la direction et au secrétariat';
  end if;
  select * into v_year from public.school_years where school_id = p_school and status = 'active';
  select timezone, max_class_size into v_tz, v_max from public.schools where id = p_school;
  with plan as (
    select e.id, c.id as class_id, c.cycle, c.level, c.option_id, c.section, c.capacity,
           coalesce(d.decision, 'passe') as decision, nx.cycle as n_cycle, nx.level as n_level, nx.outcome
    from public.enrollments e
    join public.students s on s.id = e.student_id and s.status = 'actif'
    join public.classes c on c.id = e.class_id
    left join public.year_end_decisions d on d.enrollment_id = e.id
    cross join lateral private.next_level(c.cycle, c.level) nx
    where e.year_id = v_year.id
  ), target as (
    select case when decision = 'redouble' then cycle else n_cycle end as t_cycle,
           case when decision = 'redouble' then level else n_level end as t_level,
           option_id, section
    from plan where decision = 'redouble' or (decision = 'passe' and outcome = 'classe')
  ), counted as (
    select t.t_cycle, t.t_level, t.option_id, t.section, count(*)::int as n,
           (select coalesce(k.capacity, v_max) from public.classes k
            where k.year_id = v_year.id and k.cycle = t.t_cycle and k.level = t.t_level
              and k.option_id is not distinct from t.option_id and k.section = t.section) as cap
    from target t group by 1, 2, 3, 4
  )
  select jsonb_build_object(
    'year', v_year.label, 'next_year', (v_year.start_year + 1) || '-' || (v_year.start_year + 2),
    'possible_from', v_year.ends_on, 'today', (now() at time zone v_tz)::date,
    'possible', (now() at time zone v_tz)::date >= v_year.ends_on,
    'students', (select count(*) from plan),
    'passe', (select count(*) from plan where decision = 'passe' and outcome = 'classe'),
    'redouble', (select count(*) from plan where decision = 'redouble'),
    'quitte', (select count(*) from plan where decision = 'quitte'),
    'a_placer', (select count(*) from plan where decision = 'passe' and outcome = 'a_placer'),
    'termine', (select count(*) from plan where decision = 'passe' and outcome = 'termine'),
    'classes', coalesce((select jsonb_agg(jsonb_build_object(
        'code', case when t_cycle = 'H' then t_level || 'H-' || o.code || '-' || section else t_level || t_cycle::text || section end,
        'students', n, 'capacity', coalesce(cap, v_max), 'over', n > coalesce(cap, v_max))
        order by t_cycle, t_level, o.code, section)
      from counted left join public.humanities_options o on o.id = counted.option_id), '[]'::jsonb))
  into v_out;
  return v_out;
end $$;

-- ---------------------------------------------------------------------
-- La clôture (propriétaire)
-- ---------------------------------------------------------------------
create function public.close_school_year(p_school uuid, p_keep_teachers boolean) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_old public.school_years; v_new uuid; v_tz text; v_over jsonb; v_cards int; r record; nx record;
  v_class uuid; v_moved int := 0; v_left int := 0; v_done int := 0; v_pending int := 0;
begin
  if not private.has_role(p_school, '{proprietaire}') then raise exception 'Réservé au propriétaire'; end if;
  if not private.recent_strong_auth() then
    raise exception 'Confirmez avec votre mot de passe et votre code de double authentification (moins de 10 minutes)';
  end if;
  if p_keep_teachers is null then raise exception 'Indiquez si les enseignants gardent leur classe'; end if;
  select * into v_old from public.school_years where school_id = p_school and status = 'active' for update;
  select timezone into v_tz from public.schools where id = p_school;
  if v_old.id is null then raise exception 'Aucune année en cours'; end if;
  if (now() at time zone v_tz)::date < v_old.ends_on then
    raise exception 'Clôture possible à partir du % (fin de l''année scolaire)', to_char(v_old.ends_on, 'DD/MM/YYYY');
  end if;
  select jsonb_agg(c) into v_over from jsonb_array_elements(public.year_end_overview(p_school) -> 'classes') c
  where (c ->> 'over')::boolean;
  if v_over is not null then
    raise exception 'Classe trop pleine l''an prochain : % (% élèves, maximum %). Ajoutez une section ou augmentez l''effectif.',
      v_over -> 0 ->> 'code', v_over -> 0 ->> 'students', v_over -> 0 ->> 'capacity';
  end if;

  -- 1. Archiver l'année (présences en lecture seule)
  update public.school_years set status = 'archivee', archived_at = now() where id = v_old.id;
  -- 2. Faire expirer toutes les cartes de l'année
  update public.cards c set expires_at = now()
  from public.enrollments e where e.id = c.enrollment_id and e.year_id = v_old.id and c.expires_at > now();
  get diagnostics v_cards = row_count;
  -- 3. Nouvelle année et ses classes (même organisation que l'année passée)
  insert into public.school_years (school_id, start_year, starts_on, ends_on)
  values (p_school, v_old.start_year + 1, make_date(v_old.start_year + 1, 9, 1), make_date(v_old.start_year + 2, 7, 2))
  returning id into v_new;
  insert into public.classes (school_id, year_id, cycle, level, option_id, section, capacity)
  select school_id, v_new, cycle, level, option_id, section, capacity from public.classes where year_id = v_old.id;
  if p_keep_teachers then
    insert into public.class_teachers (class_id, user_id)
    select n.id, t.user_id from public.class_teachers t
    join public.classes o on o.id = t.class_id and o.year_id = v_old.id
    join public.classes n on n.year_id = v_new and n.cycle = o.cycle and n.level = o.level
                         and n.option_id is not distinct from o.option_id and n.section = o.section
    on conflict do nothing;
  end if;

  --    Passage des élèves (ordre alphabétique : les numéros provisoires suivent l'ordre)
  for r in
    select e.id, e.student_id, c.cycle, c.level, c.option_id, c.section, c.capacity,
           coalesce(d.decision, 'passe') as decision, private.class_code(c.id) as code
    from public.enrollments e
    join public.students s on s.id = e.student_id and s.status = 'actif'
    join public.classes c on c.id = e.class_id
    left join public.year_end_decisions d on d.enrollment_id = e.id
    where e.year_id = v_old.id
    order by private.sort_key(s.last_name), private.sort_key(s.post_name), private.sort_key(s.first_name), s.id
  loop
    select * into nx from private.next_level(r.cycle, r.level);
    if r.decision = 'quitte' then
      update public.students set status = 'parti', left_at = now() where id = r.student_id;
      v_left := v_left + 1;
      continue;
    end if;
    if r.decision = 'passe' and nx.outcome = 'termine' then
      update public.students set status = 'termine', left_at = now() where id = r.student_id;
      v_done := v_done + 1;
      continue;
    end if;
    if r.decision = 'passe' and nx.outcome = 'a_placer' then
      insert into public.pending_placements (school_id, year_id, student_id, from_class)
      values (p_school, v_new, r.student_id, r.code);
      v_pending := v_pending + 1;
      continue;
    end if;
    if r.decision = 'passe' then r.cycle := nx.cycle; r.level := nx.level; end if;
    select id into v_class from public.classes
    where year_id = v_new and cycle = r.cycle and level = r.level
      and option_id is not distinct from r.option_id and section = r.section;
    if v_class is null then
      insert into public.classes (school_id, year_id, cycle, level, option_id, section, capacity)
      values (p_school, v_new, r.cycle, r.level, r.option_id, r.section, r.capacity) returning id into v_class;
    end if;
    insert into public.enrollments (school_id, year_id, class_id, student_id) values (p_school, v_new, v_class, r.student_id);
    v_moved := v_moved + 1;
  end loop;

  -- 4. Recalculer puis figer les matricules de la nouvelle année
  perform private.recalculate_matricules(v_new);
  perform private.freeze_matricules(v_new);

  perform private.log(p_school, 'annee.cloture', v_old.id::text, jsonb_build_object(
    'annee', v_old.label, 'nouvelle_annee', v_new, 'cartes_expirees', v_cards, 'eleves_passes', v_moved,
    'departs', v_left, 'fin_etudes', v_done, 'a_placer', v_pending, 'enseignants_gardes', p_keep_teachers));
  insert into public.notifications (user_id, school_id, message)
  select m.user_id, p_school, 'L''année ' || v_old.label || ' est clôturée. Nouvelle année : '
         || (v_old.start_year + 1) || '-' || (v_old.start_year + 2) || '. Imprimez les nouvelles cartes.'
  from public.school_members m where m.school_id = p_school and m.active and m.role in ('proprietaire', 'administrateur', 'secretariat');
  return v_new;
end $$;

-- ---------------------------------------------------------------------
-- Après la clôture : placer les élèves de 1re humanités dans une option
-- ---------------------------------------------------------------------
create function public.list_pending_placements(p_school uuid)
returns table (pending_id uuid, student_id uuid, last_name text, post_name text, first_name text, from_class text)
language sql stable security definer set search_path = '' as $$
  select p.id, s.id, s.last_name, s.post_name, s.first_name, p.from_class
  from public.pending_placements p
  join public.students s on s.id = p.student_id and s.status = 'actif'
  join public.school_years y on y.id = p.year_id and y.status = 'active'
  where p.school_id = p_school and p.placed_at is null
    and private.has_role(p_school, '{proprietaire,administrateur,secretariat}')
  order by private.sort_key(s.last_name), private.sort_key(s.post_name), private.sort_key(s.first_name)
$$;

create function public.place_pending_student(p_pending uuid, p_class uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare p public.pending_placements; c public.classes; v_mat text;
begin
  select * into p from public.pending_placements where id = p_pending and placed_at is null for update;
  if p.id is null or not private.has_role(p.school_id, '{proprietaire,administrateur,secretariat}') then
    raise exception 'Élève inconnu ou déjà placé';
  end if;
  select * into c from public.classes where id = p_class;
  if c.id is null or c.year_id <> p.year_id or c.cycle <> 'H' or c.level <> 1 then
    raise exception 'Choisissez une classe de 1re humanités de cette année';
  end if;
  insert into public.enrollments (school_id, year_id, class_id, student_id)
  values (p.school_id, p.year_id, p_class, p.student_id) returning matricule into v_mat;
  update public.pending_placements set placed_at = now() where id = p_pending;
  perform private.log(p.school_id, 'eleve.placement', p.student_id::text, jsonb_build_object('classe', p_class, 'matricule', v_mat));
  return v_mat;
end $$;

revoke execute on function private.next_level(public.school_cycle, int), private.recent_strong_auth() from public, anon;
revoke execute on function public.set_year_end_decision(uuid, uuid, text), public.year_end_class(uuid),
  public.year_end_overview(uuid), public.close_school_year(uuid, boolean),
  public.list_pending_placements(uuid), public.place_pending_student(uuid, uuid) from public, anon;
grant execute on function public.set_year_end_decision(uuid, uuid, text), public.year_end_class(uuid),
  public.year_end_overview(uuid), public.close_school_year(uuid, boolean),
  public.list_pending_placements(uuid), public.place_pending_student(uuid, uuid) to authenticated;
