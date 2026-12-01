-- Run after the v2 money backend is ready. Safe to run repeatedly.
-- Existing RLS and SELECT grants continue to control delivery to each user.
begin;
do $$
declare
  table_name text;
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime' and puballtables) then
    return;
  end if;
  foreach table_name in array array[
    'campaigns', 'donations', 'profiles', 'disbursements',
    'campaign_updates', 'fund_usage_reports', 'campaign_reviews',
    'campaign_beneficiaries', 'campaign_documents'
  ] loop
    if not exists (
      select 1 from pg_publication_tables p
      where p.pubname = 'supabase_realtime'
        and p.schemaname = 'public' and p.tablename = table_name
    ) then
      execute format('alter publication supabase_realtime add table public.%I', table_name);
    end if;
  end loop;
end $$;
commit;
