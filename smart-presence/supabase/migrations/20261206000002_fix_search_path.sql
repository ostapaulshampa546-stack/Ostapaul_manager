-- Correctif signalé par le contrôle de sécurité Supabase : chemin de recherche fixé.
alter function private.audit_log_immutable() set search_path = '';
-- scan_events n'a volontairement aucune règle de lecture : rien n'est lisible depuis le navigateur.
comment on table public.scan_events is 'Tentatives de scan. Aucune lecture depuis le navigateur (voulu).';
