-- ITSbisa | Penolakan otomatis tawaran donasi barang yang tersisa (Butir #26)
-- ketika kuota kebutuhan terpenuhi, target kampanye barang tercapai, atau
-- tenggat kampanye barang berakhir, beserta backfill satu kali yang idempoten.
--
-- Aman dijalankan berulang (idempoten).

begin;

-- ---------------------------------------------------------------------------
-- 1. Helper: tolak otomatis tawaran barang berstatus 'offered' + notifikasi
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.auto_reject_pending_goods_offers(
    p_campaign_id uuid,
    p_need_id uuid default null,
    p_reason text default 'Kuota kebutuhan barang telah terpenuhi.'
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_owner_id uuid;
    v_title text;
    v_reviewer uuid;
    v_reason text;
    v_rejected integer := 0;
begin
    select c.owner_id, c.title
    into v_owner_id, v_title
    from public.campaigns c
    where c.id = p_campaign_id;

    if not found then
        return 0;
    end if;

    v_reviewer := coalesce(auth.uid(), v_owner_id);
    v_reason := coalesce(nullif(btrim(p_reason), ''), 'Kuota kebutuhan barang telah terpenuhi.');

    with rejected as (
        update public.goods_donations g
        set status = 'rejected',
            rejection_reason = v_reason,
            reviewed_by = v_reviewer,
            reviewed_at = now()
        where g.campaign_id = p_campaign_id
          and g.status = 'offered'
          and (p_need_id is null or g.need_id = p_need_id)
        returning g.id, g.donor_id, g.campaign_id, g.need_id, g.item_name
    ), notices as (
        insert into public.notifications (user_id, type, title, message, reference_id)
        select
            r.donor_id,
            'goods_review',
            'Tawaran barang ditolak',
            'Tawaran "' || r.item_name || '" untuk kampanye "' || v_title || '" ditolak: ' || v_reason,
            r.id
        from rejected r
        where r.donor_id is not null
    )
    select count(*)::integer into v_rejected from rejected;

    return coalesce(v_rejected, 0);
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Trigger: selesaikan kampanye barang & tolak otomatis tawaran tersisa
--    saat penerimaan barang memenuhi kuota kebutuhan / target kampanye
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.complete_goods_if_target_met()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
    v_status text;
begin
    if NEW.status <> 'received' or OLD.status = 'received' then
        return NEW;
    end if;

    select c.status into v_status
    from public.campaigns c
    where c.id = NEW.campaign_id
    for update;

    if NEW.need_id is not null and exists (
        select 1
        from public.campaign_goods_needs n
        where n.id = NEW.need_id
          and n.campaign_id = NEW.campaign_id
          and coalesce((
              select sum(g.quantity)
              from public.goods_donations g
              where g.need_id = n.id
                and g.status = 'received'
          ), 0) >= n.target_quantity
    ) then
        perform itsbisa_private.auto_reject_pending_goods_offers(
            NEW.campaign_id,
            NEW.need_id,
            'Kuota kebutuhan barang ini telah terpenuhi.'
        );
    end if;

    if v_status = 'active' and exists (
        select 1
        from public.campaign_goods_needs n
        where n.campaign_id = NEW.campaign_id
    ) and not exists (
        select 1
        from public.campaign_goods_needs n
        where n.campaign_id = NEW.campaign_id
          and coalesce((
              select sum(g.quantity)
              from public.goods_donations g
              where g.need_id = n.id
                and g.status = 'received'
          ), 0) < n.target_quantity
    ) then
        update public.campaigns
        set status = 'completed'
        where id = NEW.campaign_id;

        perform itsbisa_private.auto_reject_pending_goods_offers(
            NEW.campaign_id,
            null,
            'Target kampanye barang telah terpenuhi.'
        );
    end if;

    return NEW;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Penutupan kampanye otomatis + tolak otomatis tawaran barang tersisa
--    + kedaluwarsa transaksi pending melewati batas waktu
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.close_due_campaigns_impl()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
    closed integer := 0;
    goods_closed integer := 0;
begin
    with done as (
        update public.campaigns set status = 'completed'
        where campaign_type = 'money' and status = 'active'
          and (deadline <= now() or collected_amount >= target_amount)
        returning id, owner_id, title
    ), notices as (
        insert into public.notifications (user_id, type, title, message, reference_id)
        select owner_id, 'campaign_completed', 'Kampanye selesai', title, id from done
    ) select count(*) into closed from done;

    -- Tutup kampanye barang yang melewati tenggat sekaligus tolak otomatis
    -- tawaran yang masih berstatus 'offered'.
    with done_goods as (
        update public.campaigns
        set status = 'completed'
        where campaign_type = 'goods'
          and status = 'active'
          and deadline <= now()
        returning id, owner_id, title
    ), rejected_offers as (
        update public.goods_donations g
        set status = 'rejected',
            rejection_reason = 'Tenggat kampanye telah berakhir.',
            reviewed_by = dg.owner_id,
            reviewed_at = now()
        from done_goods dg
        where g.campaign_id = dg.id
          and g.status = 'offered'
        returning g.id, g.donor_id, g.item_name, dg.title as campaign_title
    ), offer_notices as (
        insert into public.notifications (user_id, type, title, message, reference_id)
        select
            ro.donor_id,
            'goods_review',
            'Tawaran barang ditolak',
            'Tawaran "' || ro.item_name || '" untuk kampanye "' || ro.campaign_title || '" ditolak: Tenggat kampanye telah berakhir.',
            ro.id
        from rejected_offers ro
        where ro.donor_id is not null
    )
    select count(*)::integer into goods_closed from done_goods;

    -- Kedaluwarsakan otomatis transaksi pending yang melewati expiry_time.
    -- Kunci dengan urutan c -> d -> p (skip locked) agar selaras dengan apply_payment_notification.
    with due_payments as (
        select p.id as payment_id, d.id as donation_id, d.donor_id, c.id as campaign_id, c.title as campaign_title
        from public.campaigns c
        join public.donations d on d.campaign_id = c.id
        join public.payment_transactions p on p.donation_id = d.id
        where p.status = 'pending'
          and p.expiry_time is not null
          and p.expiry_time <= now()
        for update of c, d, p skip locked
    ), expired_tx as (
        update public.payment_transactions p
        set status = 'expire',
            raw_payload = coalesce(p.raw_payload, '{}'::jsonb) || jsonb_build_object(
                'transaction_status', 'expire',
                'reason', 'auto_expired_by_schedule',
                'received_at', now()
            )
        from due_payments dp
        where p.id = dp.payment_id and p.status = 'pending'
        returning dp.donation_id, dp.donor_id, dp.campaign_id, dp.campaign_title
    ), expired_don as (
        update public.donations d
        set status = 'expired'
        from expired_tx et
        where d.id = et.donation_id and d.status = 'pending'
        returning et.donor_id, et.campaign_id, et.campaign_title
    )
    insert into public.notifications (user_id, type, title, message, reference_id)
    select ed.donor_id, 'payment_failed', 'Pembayaran kedaluwarsa',
           'Batas waktu pembayaran donasi untuk "' || ed.campaign_title || '" telah berakhir.',
           ed.campaign_id
    from expired_don ed;

    return closed + goods_closed;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Backfill satu kali (idempoten) untuk tawaran 'offered' yang tertinggal
--    pada kampanye selesai/dilaporkan atau kebutuhan yang sudah penuh
-- ---------------------------------------------------------------------------
do $$
begin
    with stale_offers as (
        select
            g.id,
            c.owner_id,
            c.title as campaign_title,
            case
                when c.status in ('completed', 'reported') then 'Kampanye barang telah selesai.'
                else 'Kuota kebutuhan barang ini telah terpenuhi.'
            end as reason
        from public.goods_donations g
        join public.campaigns c on c.id = g.campaign_id
        left join public.campaign_goods_needs n on n.id = g.need_id
        where g.status = 'offered'
          and (
              c.status in ('completed', 'reported')
              or (
                  n.id is not null
                  and coalesce((
                      select sum(gr.quantity)
                      from public.goods_donations gr
                      where gr.need_id = n.id
                        and gr.status = 'received'
                  ), 0) >= n.target_quantity
              )
          )
    ), updated as (
        update public.goods_donations g
        set status = 'rejected',
            rejection_reason = s.reason,
            reviewed_by = s.owner_id,
            reviewed_at = now()
        from stale_offers s
        where g.id = s.id
          and g.status = 'offered'
        returning g.id, g.donor_id, g.item_name, s.campaign_title, s.reason
    )
    insert into public.notifications (user_id, type, title, message, reference_id)
    select
        u.donor_id,
        'goods_review',
        'Tawaran barang ditolak',
        'Tawaran "' || u.item_name || '" untuk kampanye "' || u.campaign_title || '" ditolak: ' || u.reason,
        u.id
    from updated u
    where u.donor_id is not null;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Hak akses fungsi eksplisit
-- ---------------------------------------------------------------------------
revoke all on function
    itsbisa_private.auto_reject_pending_goods_offers(uuid, uuid, text),
    itsbisa_private.complete_goods_if_target_met(),
    itsbisa_private.close_due_campaigns_impl()
from public, anon, authenticated;

notify pgrst, 'reload schema';

commit;
