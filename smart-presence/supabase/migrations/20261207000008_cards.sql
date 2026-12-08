-- =====================================================================
-- SMART PRESENCE — Étape 4d : impression des cartes
--
-- Une carte = un jeton aléatoire de 256 bits, montré UNE SEULE FOIS (pour
-- l'imprimer) ; la base ne garde que son empreinte. Réimprimer une carte
-- révoque l'ancienne aussitôt. Les cartes expirent à la fin de l'année.
-- Cartes seulement après le gel des matricules (le matricule est imprimé).
-- Qui : propriétaire, administrateurs, secrétariat.
-- =====================================================================

create function public.issue_cards(p_class uuid, p_students uuid[] default null,
                                   p_only_missing boolean default true, p_reason text default 'emission')
returns table (student_id uuid, token text)
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; v_year uuid; v_frozen timestamptz; r record; v_count int;
begin
  select c.school_id, c.year_id, y.matricules_frozen_at into v_school, v_year, v_frozen
  from public.classes c join public.school_years y on y.id = c.year_id and y.status = 'active'
  where c.id = p_class;
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  if v_frozen is null then
    raise exception 'Figez d''abord les matricules : ils sont imprimés sur les cartes';
  end if;
  if p_reason not in ('emission', 'perdue', 'abimee', 'volee', 'reimpression') then
    raise exception 'Motif inconnu';
  end if;
  select count(*) into v_count from public.cards
  where school_id = v_school and issued_at > now() - interval '1 hour';
  if v_count >= 2000 then raise exception 'Trop de cartes imprimées en une heure : réessayez plus tard'; end if;

  for r in
    select e.id as enrollment_id, e.student_id as sid
    from public.enrollments e join public.students s on s.id = e.student_id
    where e.class_id = p_class and e.year_id = v_year and s.status = 'actif'
      and (p_students is null or e.student_id = any (p_students))
      and (not p_only_missing or not exists (
             select 1 from public.cards c where c.enrollment_id = e.id and c.revoked_at is null and c.expires_at > now()))
    order by e.rank
    limit 200
  loop
    student_id := r.sid;
    token := private.issue_card(r.enrollment_id, p_reason);
    return next;
  end loop;
end $$;

-- Carte perdue, volée ou abîmée : elle ne marche plus (sans en imprimer une nouvelle)
create function public.revoke_student_card(p_student uuid, p_reason text) returns int
language plpgsql security definer set search_path = '' as $$
declare v_school uuid; r record; v_n int := 0;
begin
  select school_id into v_school from public.students where id = p_student;
  if v_school is null or not private.can_manage_students(v_school) then
    raise exception 'Réservé au propriétaire, aux administrateurs et au secrétariat';
  end if;
  if p_reason not in ('perdue', 'volee', 'abimee') then raise exception 'Motif inconnu'; end if;
  for r in select c.id from public.cards c join public.enrollments e on e.id = c.enrollment_id
           where e.student_id = p_student and c.revoked_at is null loop
    perform private.revoke_card(r.id, p_reason);
    v_n := v_n + 1;
  end loop;
  if v_n = 0 then raise exception 'Cet élève n''a pas de carte valide'; end if;
  return v_n;
end $$;

-- Liste des élèves : date de la carte valide (vide si aucune)
create or replace view public.student_overview with (security_invoker = true) as
select s.id as student_id, s.school_id, e.id as enrollment_id, e.year_id, e.class_id,
       s.last_name, s.post_name, s.first_name, e.rank, e.matricule, s.status,
       (s.photo_path is not null) as has_photo, s.photo_consent_at, s.photo_consent_by, s.created_at,
       (select max(c.issued_at) from public.cards c
        where c.enrollment_id = e.id and c.revoked_at is null and c.expires_at > now()) as card_issued_at
from public.students s
join public.enrollments e on e.student_id = s.id
join public.school_years y on y.id = e.year_id and y.status = 'active';
revoke all on public.student_overview from anon, authenticated;
grant select on public.student_overview to authenticated;

revoke execute on function public.issue_cards(uuid, uuid[], boolean, text),
  public.revoke_student_card(uuid, text) from public, anon;
grant execute on function public.issue_cards(uuid, uuid[], boolean, text),
  public.revoke_student_card(uuid, text) to authenticated;
