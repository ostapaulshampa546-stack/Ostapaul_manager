-- =====================================================================
-- SMART PRESENCE — Étape 5b : le scan sans internet
--
-- Choix validés par Paul : sans internet, le téléphone affiche le nom et la
-- classe, et le scan est « À confirmer » jusqu'à l'envoi. Le téléphone garde
-- la liste de l'école (nom, classe, EMPREINTE des cartes, jamais de photo),
-- effacée à la déconnexion. Les cartes annulées sont signalées à l'envoi.
--
-- Le téléphone envoie le CODE de la carte (pas seulement l'empreinte) :
-- un agent ne peut pas marquer présent un élève dont il n'a pas eu la carte en main.
-- L'heure du téléphone est corrigée : écart entre son horloge et celle du
-- serveur au moment de l'envoi.
-- =====================================================================

-- Liste de l'école pour le téléphone (cartes valides seulement)
create function public.scan_roster(p_school uuid)
returns table (card_hash text, last_name text, post_name text, first_name text, matricule text,
               cycle public.school_cycle, level int, section text, option_code text, expires_at timestamptz)
language plpgsql security definer set search_path = '' as $$
begin
  if not private.can_scan(p_school) then
    raise exception 'Réservé à l''agent de scan, au secrétariat et à la direction';
  end if;
  if (select count(*) from public.audit_log where actor_id = auth.uid() and action = 'scan.liste'
      and at > now() - interval '1 hour') >= 30 then
    raise exception 'Liste déjà téléchargée plusieurs fois : réessayez plus tard';
  end if;
  perform private.log(p_school, 'scan.liste', null, '{}'::jsonb);
  return query
  select encode(c.token_hash, 'hex'), s.last_name, s.post_name, s.first_name, e.matricule,
         k.cycle, k.level, k.section, o.code, c.expires_at
  from public.cards c
  join public.enrollments e on e.id = c.enrollment_id
  join public.students s on s.id = e.student_id and s.status = 'actif'
  join public.classes k on k.id = e.class_id
  left join public.humanities_options o on o.id = k.option_id
  join public.school_years y on y.id = e.year_id and y.status = 'active'
  where c.school_id = p_school and c.revoked_at is null and c.expires_at > now();
end $$;

-- Reçus : un scan renvoyé deux fois (connexion coupée pendant l'envoi) n'est compté qu'une fois
create table private.offline_scan_receipts (
  device_id  text not null,
  client_id  uuid not null,
  user_id    uuid not null,
  school_id  uuid not null references public.schools(id) on delete cascade,
  result     jsonb not null,
  created_at timestamptz not null default now(),
  primary key (device_id, client_id)
);

-- Envoi des scans faits sans internet
-- p_scans : [{ "id": uuid du téléphone, "token": code de la carte, "at": heure du téléphone }]
-- p_phone_now : heure du téléphone au moment de l'envoi (pour corriger son horloge)
create function public.sync_offline_scans(p_school uuid, p_device text, p_phone_now timestamptz, p_scans jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_skew interval := now() - p_phone_now; v_item jsonb; v_id uuid; v_at timestamptz; v_res jsonb;
  v_out jsonb := '[]'::jsonb; v_prev jsonb;
begin
  if not private.can_scan(p_school) then
    raise exception 'Réservé à l''agent de scan, au secrétariat et à la direction';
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
      v_res := private.record_scan(p_school, coalesce(v_item ->> 'token', ''), v_at, p_device, true) - 'photo_path';
    end if;
    insert into private.offline_scan_receipts (device_id, client_id, user_id, school_id, result)
    values (p_device, v_id, auth.uid(), p_school, v_res);
    v_out := v_out || (v_res || jsonb_build_object('id', v_id));
  end loop;
  return v_out;
end $$;

revoke execute on function public.scan_roster(uuid), public.sync_offline_scans(uuid, text, timestamptz, jsonb) from public, anon;
grant execute on function public.scan_roster(uuid), public.sync_offline_scans(uuid, text, timestamptz, jsonb) to authenticated;
