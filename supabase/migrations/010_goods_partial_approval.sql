-- ITSbisa | Persetujuan parsial tawaran barang ("Terima Sebagian / Sesuaikan ke Sisa Kuota").
-- Menambahkan parameter opsional p_approved_quantity pada review_goods_donation
-- dengan penjagaan kuota target, validasi jumlah, dan notifikasi penyesuaian kuota.
--
-- Aman dijalankan berulang (idempoten).

begin;

-- Hapus overload 3-argumen lama agar tidak menimbulkan ambiguitas pemanggilan di Postgres/PostgREST.
drop function if exists public.review_goods_donation(uuid, boolean, text);
drop function if exists itsbisa_private.review_goods_donation_impl(uuid, boolean, text);

-- ---------------------------------------------------------------------------
-- 1. Implementasi tinjauan tawaran barang dengan dukungan persetujuan parsial
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.review_goods_donation_impl(
    p_goods_donation_id uuid,
    p_approve boolean,
    p_reason text default null::text,
    p_approved_quantity integer default null::integer
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
    v_campaign_id uuid;
    v_need_id uuid;
    v_campaign public.campaigns%rowtype;
    v_need public.campaign_goods_needs%rowtype;
    v_goods public.goods_donations%rowtype;
    v_committed bigint;
    v_original_qty integer;
    v_effective_qty integer;
    v_reason text := nullif(btrim(p_reason), '');
begin
    if p_approve is null then
        raise exception 'Keputusan peninjauan wajib diisi';
    end if;

    select g.campaign_id, g.need_id
    into v_campaign_id, v_need_id
    from public.goods_donations g
    where g.id = p_goods_donation_id;

    if not found then
        raise exception 'Tawaran barang tidak ditemukan';
    end if;

    -- Kunci berurutan (campaigns -> campaign_goods_needs -> goods_donations)
    -- untuk mencegah deadlock dan race condition kuota target.
    select c.* into v_campaign
    from public.campaigns c
    where c.id = v_campaign_id
    for update;

    if not found then
        raise exception 'Kampanye tidak ditemukan';
    end if;

    if v_need_id is not null then
        select n.* into v_need
        from public.campaign_goods_needs n
        where n.id = v_need_id
        for update;

        if not found then
            raise exception 'Kebutuhan barang tidak ditemukan';
        end if;
    end if;

    select g.* into v_goods
    from public.goods_donations g
    where g.id = p_goods_donation_id
    for update;

    if not found then
        raise exception 'Tawaran barang tidak ditemukan';
    end if;

    if not itsbisa_private.is_campaign_owner(v_goods.campaign_id) then
        raise exception 'Hanya pemilik kampanye yang dapat menilai tawaran';
    end if;

    if v_goods.status <> 'offered' then
        raise exception 'Tawaran sudah diproses';
    end if;

    if v_campaign.campaign_type <> 'goods' then
        raise exception 'Kampanye bukan kampanye barang';
    end if;

    if v_campaign.status not in ('active', 'completed')
       or exists (
           select 1
           from public.goods_delivery_reports r
           where r.campaign_id = v_goods.campaign_id
             and r.published_at is not null
       ) then
        raise exception 'Tawaran tidak dapat diproses pada status kampanye saat ini';
    end if;

    if p_approve then
        if v_campaign.status <> 'active' or v_campaign.deadline <= now() then
            raise exception 'Kampanye sudah selesai atau melewati tenggat; tawaran baru tidak dapat disetujui';
        end if;

        if not exists (
            select 1
            from public.goods_donation_photos p
            where p.goods_donation_id = v_goods.id
        ) then
            raise exception 'Tawaran wajib memiliki minimal satu foto';
        end if;

        v_original_qty := v_goods.quantity;
        v_effective_qty := coalesce(p_approved_quantity, v_goods.quantity);

        if v_effective_qty is null or v_effective_qty <= 0 then
            raise exception 'Jumlah yang disetujui harus lebih dari 0';
        end if;

        if v_effective_qty > v_original_qty then
            raise exception 'Jumlah yang disetujui tidak boleh melebihi jumlah tawaran (% %)',
                v_original_qty,
                v_goods.unit;
        end if;

        if v_goods.need_id is not null then
            v_committed := coalesce((
                select sum(g.quantity)
                from public.goods_donations g
                where g.need_id = v_goods.need_id
                  and g.status in ('accepted', 'received')
                  and g.id <> v_goods.id
            ), 0);

            if v_committed + v_effective_qty > v_need.target_quantity then
                raise exception 'Jumlah tawaran melebihi sisa target kebutuhan (% % tersisa)',
                    greatest(0, v_need.target_quantity - v_committed),
                    v_need.unit;
            end if;
        end if;

        update public.goods_donations
        set status = 'accepted',
            quantity = v_effective_qty,
            rejection_reason = null,
            reviewed_by = auth.uid(),
            reviewed_at = now()
        where id = p_goods_donation_id;

        if v_goods.donor_id is not null then
            insert into public.notifications (user_id, type, title, message, reference_id)
            values (
                v_goods.donor_id,
                'goods_review',
                'Tawaran barang disetujui',
                case
                    when v_effective_qty < v_original_qty then
                        'Tawaran "' || v_goods.item_name || '" untuk kampanye "' || v_campaign.title || '" disetujui sebanyak ' || v_effective_qty || ' ' || v_goods.unit || ' (menyesuaikan sisa kuota dari ' || v_original_qty || ' ' || v_goods.unit || ').'
                    else
                        'Tawaran "' || v_goods.item_name || '" untuk kampanye "' || v_campaign.title || '" telah disetujui.'
                end,
                v_goods.id
            );
        end if;
    else
        if v_reason is null then
            raise exception 'Penolakan wajib disertai alasan';
        end if;

        update public.goods_donations
        set status = 'rejected',
            rejection_reason = v_reason,
            reviewed_by = auth.uid(),
            reviewed_at = now()
        where id = p_goods_donation_id;

        if v_goods.donor_id is not null then
            insert into public.notifications (user_id, type, title, message, reference_id)
            values (
                v_goods.donor_id,
                'goods_review',
                'Tawaran barang ditolak',
                'Tawaran "' || v_goods.item_name || '" untuk kampanye "' || v_campaign.title || '" ditolak: ' || v_reason,
                v_goods.id
            );
        end if;
    end if;

    return p_goods_donation_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Wrapper RPC publik dengan parameter opsional p_approved_quantity
-- ---------------------------------------------------------------------------
create or replace function public.review_goods_donation(
    p_goods_donation_id uuid,
    p_approve boolean,
    p_reason text default null::text,
    p_approved_quantity integer default null::integer
)
returns uuid
language sql
set search_path to ''
as $$
    select itsbisa_private.review_goods_donation_impl(
        p_goods_donation_id,
        p_approve,
        p_reason,
        p_approved_quantity
    );
$$;

revoke all on function itsbisa_private.review_goods_donation_impl(uuid, boolean, text, integer) from public, anon;
grant execute on function itsbisa_private.review_goods_donation_impl(uuid, boolean, text, integer) to authenticated;

revoke all on function public.review_goods_donation(uuid, boolean, text, integer) from public, anon, authenticated;
grant execute on function public.review_goods_donation(uuid, boolean, text, integer) to authenticated;

notify pgrst, 'reload schema';

commit;
