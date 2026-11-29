-- Read-only readiness checks. Run in Dashboard SQL Editor AFTER migration 003.
-- Every ready value should be true. This does not test Edge Function deployment.
select name, to_regprocedure(signature) is not null as ready
from (values
 ('Daftar kampanye', 'public.get_money_campaigns(text,uuid,boolean,uuid,boolean,text[],integer,integer)'),
 ('Buat donasi', 'public.create_money_donation(uuid,numeric,boolean,text,uuid)'),
 ('Notifikasi pembayaran', 'public.apply_payment_notification(jsonb)'),
 ('Pengajuan pencairan', 'public.request_disbursement(uuid)'),
 ('Keputusan pencairan', 'public.process_disbursement(uuid,boolean,text,text)'),
 ('Laporan dana', 'public.submit_fund_report(uuid,text,numeric,text[])'),
 ('Penutupan', 'public.close_due_campaigns()')
) as expected(name,signature);

select required.column_name, exists (
 select 1 from information_schema.columns c where c.table_schema='public'
 and c.table_name=required.table_name and c.column_name=required.column_name
) as ready
from (values ('donations','request_id'),('payment_transactions','redirect_url'),
 ('payment_transactions','checkout_started_at'),('payment_transactions','needs_review'))
 as required(table_name,column_name);

select expected.id, b.id is not null and b.public=expected.is_public
 and b.file_size_limit=expected.max_bytes as ready
from (values ('campaign-covers',true,5242880),('campaign-documents',false,10485760),
 ('report-evidence',true,5242880),('transfer-proofs',false,5242880))
 as expected(id,is_public,max_bytes) left join storage.buckets b on b.id=expected.id;

select exists(select 1 from public.profiles p join auth.users u on u.id=p.id
 where lower(u.email)='akuadmindptsi@its.ac.id' and p.role='admin'
 and p.is_active and u.email_confirmed_at is not null) as admin_ready;

-- Counts are informational: zero active campaigns can be legitimate.
select status,count(*) from public.campaigns where campaign_type='money' group by status;
