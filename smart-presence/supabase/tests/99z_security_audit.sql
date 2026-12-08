-- Étape 9 : contrôles d'ensemble (aucune donnée, seulement les droits)
do $$
declare v text;
begin
  select string_agg(n.nspname||'.'||p.proname, ', ') into v from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname in ('public','private') and has_function_privilege('anon', p.oid, 'execute');
  raise notice '% anon ne peut appeler aucune fonction %', case when v is null then 'PASS' else 'FAIL' end, coalesce(v,'');

  select string_agg(p.proname, ', ') into v from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'private' and has_function_privilege('authenticated', p.oid, 'execute')
     and p.proname not in ('has_role','my_role','teaches','password_pending');
  raise notice '% fonctions internes fermées sauf celles des règles d''accès %', case when v is null then 'PASS' else 'FAIL' end, coalesce(v,'');

  select string_agg(n.nspname||'.'||c.relname, ', ') into v from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where c.relkind = 'r' and n.nspname in ('public','private') and not c.relrowsecurity;
  raise notice '% règles d''accès sur toutes les tables %', case when v is null then 'PASS' else 'FAIL' end, coalesce(v,'');

  select string_agg(table_schema||'.'||table_name||':'||privilege_type, ', ') into v from information_schema.role_table_grants
   where table_schema in ('public','private') and grantee in ('anon','authenticated','PUBLIC') and privilege_type <> 'SELECT';
  raise notice '% aucune écriture directe depuis le navigateur %', case when v is null then 'PASS' else 'FAIL' end, coalesce(v,'');

  select string_agg(n.nspname||'.'||p.proname, ', ') into v from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname in ('public','private') and p.prosecdef
     and not exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%');
  raise notice '% chemin de recherche fixé sur les fonctions serveur %', case when v is null then 'PASS' else 'FAIL' end, coalesce(v,'');
end $$;
