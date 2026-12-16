import { corsHeaders, json } from "../_shared/env.ts";
import { adminClient, authenticate, isUuid, reconcile } from "../_shared/payments.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Metode tidak didukung" }, 405);
  let auth;
  try { auth = await authenticate(req); }
  catch { return json({ error: "Silakan masuk kembali" }, 401); }
  try {
    const body = await req.json();
    let query = auth.client.from("donations").select("id,payment_transactions(order_id,expiry_time)");
    if (isUuid(body.donation_id)) query = query.eq("id", body.donation_id);
    else if (isUuid(body.campaign_id)) {
      const { data: campaign, error } = await auth.client.from("campaigns")
        .select("owner_id").eq("id", body.campaign_id).single();
      if (error) return json({ error: "Kampanye tidak dapat diakses" }, 403);
      const { data: profile } = await auth.client.from("profiles").select("role").eq("id", auth.user.id).single();
      if (campaign.owner_id !== auth.user.id && profile?.role !== "admin") return json({ error: "Akses ditolak" }, 403);
      query = adminClient().from("donations").select("id,payment_transactions(order_id,expiry_time)")
        .eq("campaign_id", body.campaign_id).eq("status", "pending");
    } else return json({ error: "ID tidak valid" }, 400);
    const { data: donations, error } = await query;
    if (error) throw error;
    if (body.donation_id && !donations?.length) return json({ error: "Donasi tidak ditemukan" }, 404);
    for (const donation of donations ?? []) {
      const payments = Array.isArray(donation.payment_transactions) ? donation.payment_transactions : [donation.payment_transactions];
      for (const payment of payments) if (payment?.order_id) {
        const result = await reconcile(payment.order_id);
        if (result === "pending" && payment.expiry_time) {
          const expiryMs = Date.parse(payment.expiry_time);
          if (!Number.isNaN(expiryMs) && expiryMs <= Date.now()) {
            const { error: expireError } = await adminClient().rpc("cancel_pending_donation_local", {
              p_order_id: payment.order_id,
              p_reason: "expired_before_midtrans",
            });
            if (expireError) throw expireError;
          }
        }
        if (result === "manual_review") return json({ error: "Transaksi memerlukan pemeriksaan admin" }, 409);
      }
    }
    return json({ result: "synced" });
  } catch {
    return json({ error: "Status belum dapat direkonsiliasi. Coba lagi sebelum pencairan." }, 502);
  }
});
