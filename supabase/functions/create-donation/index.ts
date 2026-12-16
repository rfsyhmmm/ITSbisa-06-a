import { corsHeaders, json, midtransFinishUrl, midtransServerKey, snapBaseUrl } from "../_shared/env.ts";
import { adminClient, authenticate, isUuid, reconcile } from "../_shared/payments.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Metode tidak didukung" }, 405);
  let auth;
  try { auth = await authenticate(req); }
  catch { return json({ error: "Silakan masuk kembali" }, 401); }
  try {
    const body = await req.json();
    if (!isUuid(body.campaign_id) || !isUuid(body.request_id) ||
      !Number.isInteger(body.amount) || body.amount < 5000 || body.amount > 100000000 ||
      typeof body.is_anonymous !== "boolean" ||
      (body.message != null && (typeof body.message !== "string" || body.message.length > 255)) ||
      (body.finish_url != null && (typeof body.finish_url !== "string" || body.finish_url.length > 500))) {
      return json({ error: "Data donasi tidak valid (Rp5.000–Rp100.000.000)" }, 400);
    }
    const key = midtransServerKey();
    const admin = adminClient();
    const { data: rows, error } = await auth.client.rpc("create_money_donation", {
      p_campaign_id: body.campaign_id, p_amount: body.amount,
      p_is_anonymous: body.is_anonymous, p_message: body.message ?? null, p_request_id: body.request_id,
    });
    if (error) return json({ error: error.message }, 400);
    const donation = rows?.[0];
    if (!donation) throw new Error("Donasi tidak ditemukan");
    const { data: pay, error: readError } = await admin.from("payment_transactions")
      .select("redirect_url,status").eq("order_id", donation.order_id).single();
    if (readError) throw readError;
    const checkout = { donation_id: donation.donation_id, order_id: donation.order_id };
    if (pay.redirect_url) return json({ ...checkout, redirect_url: pay.redirect_url });
    if (pay.status !== "pending") return json({ error: "Transaksi sudah berakhir. Periksa Riwayat." }, 409);
    const { data: claimed, error: claimError } = await admin.rpc("claim_money_checkout", { p_order_id: donation.order_id });
    if (claimError) throw claimError;
    if (!claimed) {
      await reconcile(donation.order_id);
      return json({ ...checkout, error: "Checkout sedang diperiksa. Periksa Riwayat; jangan membuat donasi pengganti." }, 409);
    }
    // One attempt per order: ambiguous timeouts never create replacement orders.
    const finishUrl = midtransFinishUrl(body.finish_url);
    const response = await fetch(`${snapBaseUrl()}/snap/v1/transactions`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Accept: "application/json", Authorization: `Basic ${btoa(`${key}:`)}` },
      signal: AbortSignal.timeout(20000),
      body: JSON.stringify({
        transaction_details: { order_id: donation.order_id, gross_amount: Number(donation.gross_amount) },
        customer_details: { email: auth.user.email }, expiry: { unit: "hours", duration: 24 },
        callbacks: { finish: finishUrl, error: finishUrl, unfinish: finishUrl },
      }),
    });
    const snap = await response.json();
    if (!response.ok || !snap.token || !snap.redirect_url) {
      if (response.status >= 400 && response.status < 500 && response.status !== 409 &&
        !JSON.stringify(snap).toLowerCase().includes("order_id")) {
        const { error: resetError } = await admin.from("payment_transactions")
          .update({ checkout_started_at: null }).eq("order_id", donation.order_id);
        if (resetError) throw resetError;
      }
      return json({ ...checkout, error: "Checkout belum tersedia. Coba lagi atau periksa Riwayat." }, 502);
    }
    const { error: saveError } = await admin.from("payment_transactions").update({
      snap_token: snap.token, redirect_url: snap.redirect_url, expiry_time: new Date(Date.now() + 86400000).toISOString(),
    }).eq("order_id", donation.order_id);
    if (saveError) throw saveError;
    return json({ ...checkout, redirect_url: snap.redirect_url });
  } catch (error) {
    console.error("create-donation", error instanceof Error ? error.message : "Database error");
    return json({ error: "Checkout belum terkonfirmasi. Coba lagi dengan permintaan yang sama atau periksa Riwayat." }, 502);
  }
});
