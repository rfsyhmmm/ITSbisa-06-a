-- ITSbisa | Integritas donasi barang: batas kuota target kebutuhan (Butir #15)
-- dan penjagaan status kampanye pada review, jadwal serah terima, dan konfirmasi
-- penerimaan barang (Butir #16).
--
-- Aman dijalankan berulang (idempoten).

begin;

-- ---------------------------------------------------------------------------
-- 1. Tinjauan tawaran barang (terima / tolak) dengan batas target & guard status
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.review_goods_donation_impl(
    p_goods_donation_id uuid,
    p_approve boolean,
    p_reason text default null::text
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

        if v_goods.need_id is not null then
            v_committed := coalesce((
                select sum(g.quantity)
                from public.goods_donations g
                where g.need_id = v_goods.need_id
                  and g.status in ('accepted', 'received')
                  and g.id <> v_goods.id
            ), 0);

            if v_committed + v_goods.quantity > v_need.target_quantity then
                raise exception 'Jumlah tawaran melebihi sisa target kebutuhan (% % tersisa)',
                    greatest(0, v_need.target_quantity - v_committed),
                    v_need.unit;
            end if;
        end if;
    else
        if v_reason is null then
            raise exception 'Penolakan wajib disertai alasan';
        end if;
    end if;

    update public.goods_donations
    set status = case when p_approve then 'accepted' else 'rejected' end,
        rejection_reason = case when p_approve then null else v_reason end,
        reviewed_by = auth.uid(),
        reviewed_at = now()
    where id = p_goods_donation_id;

    if v_goods.donor_id is not null then
        insert into public.notifications (user_id, type, title, message, reference_id)
        values (
            v_goods.donor_id,
            'goods_review',
            case when p_approve then 'Tawaran barang disetujui' else 'Tawaran barang ditolak' end,
            case
                when p_approve then 'Tawaran "' || v_goods.item_name || '" untuk kampanye "' || v_campaign.title || '" telah disetujui.'
                else 'Tawaran "' || v_goods.item_name || '" untuk kampanye "' || v_campaign.title || '" ditolak: ' || v_reason
            end,
            v_goods.id
        );
    end if;

    return p_goods_donation_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Penjadwalan serah terima barang dengan guard status kampanye
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.schedule_goods_handover_impl(
    p_goods_donation_id uuid,
    p_location text,
    p_scheduled_at timestamptz,
    p_notes text default null::text
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $$
declare
    v_campaign_id uuid;
    v_campaign public.campaigns%rowtype;
    v_goods public.goods_donations%rowtype;
    v_location text := nullif(btrim(p_location), '');
    v_notes text := nullif(btrim(p_notes), '');
    v_id uuid;
begin
    select g.campaign_id
    into v_campaign_id
    from public.goods_donations g
    where g.id = p_goods_donation_id;

    if not found then
        raise exception 'Tawaran barang tidak ditemukan';
    end if;

    -- Kunci berurutan: campaigns -> goods_donations.
    select c.* into v_campaign
    from public.campaigns c
    where c.id = v_campaign_id
    for update;

    if not found then
        raise exception 'Kampanye tidak ditemukan';
    end if;

    select g.* into v_goods
    from public.goods_donations g
    where g.id = p_goods_donation_id
    for update;

    if not found then
        raise exception 'Tawaran barang tidak ditemukan';
    end if;

    if not itsbisa_private.is_campaign_owner(v_goods.campaign_id) then
        raise exception 'Hanya pemilik kampanye yang dapat menjadwalkan serah terima';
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
        raise exception 'Jadwal serah terima tidak dapat diatur pada status kampanye saat ini';
    end if;

    if v_goods.status <> 'accepted' then
        raise exception 'Hanya tawaran yang disetujui yang dapat dijadwalkan';
    end if;

    if v_location is null then
        raise exception 'Lokasi serah terima wajib diisi';
    end if;

    if p_scheduled_at is null or p_scheduled_at <= now() then
        raise exception 'Waktu serah terima harus di masa mendatang';
    end if;

    insert into public.goods_handovers (goods_donation_id, location, scheduled_at, notes)
    values (p_goods_donation_id, v_location, p_scheduled_at, v_notes)
    on conflict (goods_donation_id) do update
    set location = excluded.location,
        scheduled_at = excluded.scheduled_at,
        notes = excluded.notes
    where public.goods_handovers.received_at is null
    returning id into v_id;

    if v_id is null then
        raise exception 'Serah terima barang sudah dikonfirmasi';
    end if;

    if v_goods.donor_id is not null then
        insert into public.notifications (user_id, type, title, message, reference_id)
        values (
            v_goods.donor_id,
            'goods_handover',
            'Jadwal serah terima barang',
            'Serah terima "' || v_goods.item_name || '" dijadwalkan di ' || v_location || '.',
            v_goods.id
        );
    end if;

    return v_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Konfirmasi penerimaan barang dengan batas target & guard status kampanye
-- ---------------------------------------------------------------------------
create or replace function itsbisa_private.confirm_goods_receipt_impl(
    p_goods_donation_id uuid,
    p_receipt_photo_path text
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
    v_received bigint;
    v_receipt_photo_path text := nullif(btrim(p_receipt_photo_path), '');
    v_handover uuid;
begin
    select g.campaign_id, g.need_id
    into v_campaign_id, v_need_id
    from public.goods_donations g
    where g.id = p_goods_donation_id;

    if not found then
        raise exception 'Tawaran barang tidak ditemukan';
    end if;

    -- Kunci berurutan: campaigns -> campaign_goods_needs -> goods_donations.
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
        raise exception 'Hanya pemilik kampanye yang dapat mengonfirmasi penerimaan';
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
        raise exception 'Penerimaan barang tidak dapat dikonfirmasi pada status kampanye saat ini';
    end if;

    if v_goods.status <> 'accepted' then
        raise exception 'Hanya tawaran yang disetujui yang dapat dikonfirmasi penerimaannya';
    end if;

    if v_receipt_photo_path is null then
        raise exception 'Bukti foto penerimaan wajib diunggah';
    end if;

    if v_goods.need_id is not null then
        v_received := coalesce((
            select sum(g.quantity)
            from public.goods_donations g
            where g.need_id = v_goods.need_id
              and g.status = 'received'
              and g.id <> v_goods.id
        ), 0);

        if v_received + v_goods.quantity > v_need.target_quantity then
            raise exception 'Penerimaan melebihi sisa target kebutuhan (% % tersisa)',
                greatest(0, v_need.target_quantity - v_received),
                v_need.unit;
        end if;
    end if;

    update public.goods_handovers
    set handed_over_at = now(),
        received_at = now(),
        confirmed_by = auth.uid(),
        receipt_photo_path = v_receipt_photo_path
    where goods_donation_id = p_goods_donation_id
      and received_at is null
    returning id into v_handover;

    if v_handover is null then
        raise exception 'Jadwal serah terima belum dibuat';
    end if;

    update public.goods_donations
    set status = 'received'
    where id = p_goods_donation_id;

    if v_goods.donor_id is not null then
        insert into public.notifications (user_id, type, title, message, reference_id)
        values (
            v_goods.donor_id,
            'goods_received',
            'Barang telah diterima',
            'Donasi barang "' || v_goods.item_name || '" untuk kampanye "' || v_campaign.title || '" telah dikonfirmasi diterima.',
            v_goods.id
        );
    end if;

    return v_handover;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Helper RPC: kuota diterima & disetujui per kebutuhan barang kampanye
-- ---------------------------------------------------------------------------
create or replace function public.get_goods_need_quotas(p_campaign_id uuid)
returns table (
    need_id uuid,
    received_quantity integer,
    accepted_quantity integer
)
language sql
stable
security definer
set search_path = ''
as $$
    select
        n.id as need_id,
        coalesce(sum(g.quantity) filter (where g.status = 'received'), 0)::integer as received_quantity,
        coalesce(sum(g.quantity) filter (where g.status = 'accepted'), 0)::integer as accepted_quantity
    from public.campaign_goods_needs n
    join public.campaigns c on c.id = n.campaign_id
    left join public.goods_donations g
        on g.need_id = n.id
       and g.status in ('received', 'accepted')
    where n.campaign_id = p_campaign_id
      and auth.uid() is not null
      and (
          c.status in ('active', 'completed', 'disbursed', 'reported')
          or c.owner_id = auth.uid()
          or itsbisa_private.is_admin()
      )
    group by n.id, n.created_at
    order by n.created_at asc, n.id asc;
$$;

revoke all on function public.get_goods_need_quotas(uuid) from public, anon, authenticated;
grant execute on function public.get_goods_need_quotas(uuid) to authenticated;

notify pgrst, 'reload schema';

commit;
